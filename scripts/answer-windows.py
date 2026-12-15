#!/usr/bin/env python3
"""Can the punctuated long-window transcripts support the five decisions?

Known channel order and timestamps are part of the fixture. Use the recognizer's
own words, in order, including errors. Never invent boundaries for a model that
returns a transcript without punctuation. This yields no latency measurement.
"""
import argparse
from collections import Counter
from pathlib import Path
import json
import re
import subprocess
import tempfile

base = Path(__file__).resolve().parents[1]
speech = base/".work"/"speech"
engine = base/".build"/"debug"/"cue-check"


def interleave(mic, call, times):
    utterances = [re.split(r"(?<=[.?!])\s+", channel.strip()) for channel in (mic, call)]
    if [len(lines) for lines in utterances] != [3, 4]:
        return None
    return tuple(utterances[t["lane"]].pop(0) for t in times)


def run(mode, times):
    path = speech/"endurance"/(mode+".tsv")
    rows = path.read_text().splitlines()
    if rows[0].split("\t")[0] != "load" or len(rows) < 5 or (len(rows)-1)%4:
        raise ValueError("Incomplete decoder run")
    pairs = []
    for i in range((len(rows)-1)//2):
        tracks = []
        for lane in [0, 1]:
            key, _, _, _, transcript = rows[1+2*i+lane].split("\t",4)
            if key != f"endurance/{i:04d}-{lane}.pcm":
                raise ValueError("Wrong channel order")
            tracks.append(transcript)
        pairs.append(interleave(*tracks, times))
    results = {}
    complete = True
    with tempfile.TemporaryDirectory(prefix="Cue-phrases-") as temp:
        trace = Path(temp)/"turns.json"
        for variant, group in [("clean", pairs[::2]), ("noise", pairs[1::2])]:
            passes = 0
            by_words = Counter(group)
            missing = by_words.pop(None, 0)
            for turns, count in by_words.items():
                if turns not in results:
                    trace.write_text(json.dumps([dict(t, text=words) for t,words in zip(times,turns)]))
                    trial = subprocess.run([engine, "--decoded", trace], capture_output=True, text=True, timeout=120)
                    if trial.returncode and "badReplay" not in trial.stderr:
                        raise RuntimeError("The decision harness did not complete")
                    results[turns] = trial.returncode == 0
                if results[turns]:
                    passes += count
            complete = complete and passes == len(group)
            print(mode, variant, "· exchanges",len(group),"· distinct segmented",len(by_words),
                  "· complete decisions", passes, "· failed",len(group)-missing-passes,
                  "· boundaries unavailable",missing, flush=True)
    return complete


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--require-batch",action="store_true",help="Fail on any incomplete batch decision")
    args = parser.parse_args()
    times = [{key:turn[key] for key in ("start","end","lane")}
             for turn in json.loads((speech/"reference.json").read_text())]
    if [t["lane"] for t in times] != [0,1,0,1,1,0,1]:
        raise ValueError("Use the seven-turn synthetic audio")
    batch = run("batch", times)
    run("streaming", times)
    if args.require_batch and not batch:
        raise SystemExit("Missing or failed batch exchange")
