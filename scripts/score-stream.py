#!/usr/bin/env python3
"""Score a completed synthetic Apple stream without inserting reference words."""
import argparse
import hashlib
import json
import re
import statistics
from pathlib import Path
from listen import BASE, distance, words

root = BASE.parent/"native-stream"

def digest(path):
    with path.open("rb") as f:
        value=hashlib.sha256()
        for chunk in iter(lambda:f.read(1<<20),b""):
            value.update(chunk)
        return value.hexdigest()

def percentile(data, p):
    values=sorted(data)
    return round(values[int((len(values)-1)*p)],3) if values else None

def score(log):
    status=log.with_suffix(".txt").read_text()
    match=re.fullmatch(r"Completed ([0-9.]+) s in ([0-9.]+) s including ([0-9.]+) s startup",status)
    if not match: raise ValueError("The run did not complete")
    seconds,elapsed,warm=map(float,match.groups())
    if seconds%60 or not 60<=seconds<=7200: raise ValueError("Unexpected duration")
    print(status)
    print("Audio SHA-256",digest(root/"Cue Stream Lab.app"/"Contents"/"Resources"/"long-call.wav"))
    reference=json.loads((BASE/"reference.json").read_text())
    if len(reference)!=7: raise ValueError("Unexpected fixture")
    truth=[words(" ".join(t["reference"] for t in reference if t["lane"]==i)) for i in range(2)]
    rows=[json.loads(line) for line in log.read_text().splitlines()]
    if not rows: raise ValueError("No decoded speech")
    count=int(seconds//30)
    segments=[{"noise":i%2==1,"offset":30*i+1+i%6,"questionEnd":30*i+1+i%6+reference[1]["end"],"heard":[]} for i in range(count)]
    for row in rows:
        if not (row["lane"] in (0,1) and 0<=row["start"]<row["end"]<=seconds+1):
            raise ValueError("Invalid recognition timestamp")
        segment=int(row["start"]//30)
        segments[segment]["heard"].append(row)
    report=log.with_suffix(".cycles.json")
    report.write_text(json.dumps(segments,indent=2)+"\n")
    print("Final turns",len(rows),"/",count*len(reference),"partial updates",sum(t["partials"] for t in rows))
    for noise in [False,True]:
        group=[segment for segment in segments if segment["noise"]==noise]
        scores=[]
        for segment in group:
            for lane in range(2):
                relevant=[r["text"] for r in segment["heard"] if r["lane"]==lane]
                received=words(" ".join(relevant))
                scores.append((distance(truth[lane],received),len(truth[lane]),not received,lane==1 and "correction" in received))
        edits,n,empty,correction=map(sum,zip(*scores))
        print("Noise" if noise else "Clean",len(scores),"lane windows",edits,"edits",n,"words",round(edits/n*100,2),
              "% WER","empty",empty,"correction markers",correction,"/",len(group))
    print("Final detection lag relative to ASR-estimated end (s), in audio time")
    lags=[r["submitted"]-r["end"] for r in rows]
    print("p50",round(statistics.median(lags),3),"p95",percentile(lags,.95),"max",round(max(lags),3))
    print("Wall-clock stretch %.3fx. Excludes initial startup."%((elapsed-warm)/seconds))
    print("For the answer replay use",report.name)

if __name__ == "__main__":
    parser=argparse.ArgumentParser()
    parser.add_argument("run_id",nargs="?",help="Optional ID of a completed synthetic run")
    args=parser.parse_args()
    choices=sorted([p for p in root.glob("*.jsonl") if p.with_suffix(".txt").exists()
                    and p.with_suffix(".txt").read_text().startswith("Completed ")],key=lambda p:p.stat().st_mtime)
    if args.run_id: choices=[p for p in choices if p.stem==args.run_id]
    if not choices: raise SystemExit("No completed synthetic stream")
    score(choices[-1])
