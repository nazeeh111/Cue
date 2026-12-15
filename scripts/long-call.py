#!/usr/bin/env python3
"""Local two-channel endurance run. No real call or network input."""
import argparse
import array
import json
from pathlib import Path
from statistics import median
import subprocess
import wave
from listen import BASE, distance, words

# Each window contains the same known exchange once. Alternate the recording
# condition and vary start time. Score complete lanes, not pre-cut turns.
DURATION=30
RATE=16000
def generate(minutes):
    root=BASE/"endurance"
    root.mkdir(exist_ok=True)
    refs=json.loads((BASE/"reference.json").read_text())
    expected=[words(" ".join(t["reference"] for t in refs if t["lane"]==lane)) for lane in range(2)]
    clips={}
    for label in ("synthetic","noise"):
        with wave.open(str(BASE/(label+".wav"))) as source:
            assert (source.getframerate(),source.getsampwidth(),source.getnchannels())==(RATE,2,2)
            clips[label]=array.array("h",source.readframes(source.getnframes()))
    windows=[]
    with wave.open(str(root/"long-call.wav"),"wb") as out:
        out.setparams((2,2,RATE,0,"NONE","NONE"))
        for i in range(minutes*2):
            variant="noise" if i%2 else "synthetic"
            start=RATE*(1+i%6)
            block=array.array("h",[0])*(DURATION*RATE*2)
            audio=clips[variant]
            assert start*2+len(audio)<len(block)
            block[start*2:start*2+len(audio)]=audio
            out.writeframesraw(block.tobytes())
            for lane in range(2):
                target=root/f"{i:04d}-{lane}.pcm"
                target.write_bytes(block[lane::2].tobytes())
                windows.append((str(target.relative_to(BASE)),variant,lane))
    with wave.open(str(root/"long-call.wav")) as f:
        assert f.getnframes()==minutes*60*RATE
        print("audio seconds",f.getnframes()/RATE,"channels",f.getnchannels(),"turns",len(refs)*minutes*2,flush=True)
    return root,windows,expected

def decode(root,windows,expected,mode):
    saved=root/(mode+".tsv")
    with saved.open("w") as log:
        subprocess.run([str(BASE/"decode"),mode,*[item[0] for item in windows]],stdout=log,cwd=BASE,check=True)
    data=saved.read_text().splitlines()
    if len(data)!=len(windows)+1: raise RuntimeError("Incomplete recognition")
    results=[]
    for row,(name,kind,lane) in zip(data[1:],windows):
        actual,ms,first,updates,transcript=row.split("\t",4)
        if name!=actual: raise RuntimeError("Mismatched lane")
        hyp=words(transcript)
        results.append(dict(condition=kind,lane=lane,ms=float(ms),updates=int(updates),
                            empty=not hyp,edits=distance(expected[lane],hyp),words=len(expected[lane]),
                            correction=lane==1 and "correction" in hyp))
    (root/(mode+".json")).write_text(json.dumps(results,indent=2)+"\n")
    for variant in ("synthetic","noise"):
        part=[entry for entry in results if entry["condition"]==variant]
        edits=sum(r["edits"] for r in part)
        refs=sum(r["words"] for r in part)
        times=sorted(r["ms"] for r in part)
        print(mode,variant,len(part),"lane windows",edits,"edits",refs,"words",
              round(100*edits/refs,2),"% WER","empty",sum(r["empty"] for r in part),
              "correction markers",sum(r["correction"] for r in part),"/",len(part)//2,
              "median ms",round(median(times),2),"p95 ms",round(times[int((len(times)-1)*.95)],2),flush=True)

if __name__=="__main__":
    parser=argparse.ArgumentParser()
    parser.add_argument("--minutes",type=int,default=30,choices=range(1,121),metavar="1..120")
    parser.add_argument("--engine",choices=("streaming","batch","both","none"),default="both")
    args=parser.parse_args()
    root,windows,expected=generate(args.minutes)
    for engine in ("streaming","batch"):
        if args.engine in (engine,"both"): decode(root,windows,expected,engine)
