#!/usr/bin/env python3
"""Decode only the two fixed synthetic WAVs. Script times segment the audio.
No reference text is used during recognition. Writes local, ignored results.
"""
from pathlib import Path
import argparse
import array
import json
import re
import subprocess
import wave

BASE = Path(__file__).resolve().parents[1]/".work"/"speech"
LIB = BASE/"sherpa-onnx-v1.13.8-osx-arm64-shared"

def distance(ref,hyp):
    prev=list(range(len(hyp)+1))
    for i,a in enumerate(ref,1):
        cur=[i]
        for j,b in enumerate(hyp,1):
            cur.append(min(prev[j]+1,cur[j-1]+1,prev[j-1]+(a!=b)))
        prev=cur
    return prev[-1]

def words(text):
    return re.findall(r"[a-z0-9']+",text.lower())

def build():
    script=Path(__file__).resolve().with_name("decode.cpp")
    subprocess.run(["xcrun","clang++","-std=c++17","-O2","-I"+str(LIB/"include"),str(script),
                    "-L"+str(LIB/"lib"),"-lsherpa-onnx-c-api","-Wl,-rpath,"+str(LIB/"lib"),"-o",str(BASE/"decode")],check=True)

def run():
    ref=json.loads((BASE/"reference.json").read_text())
    files=[]
    for variant in ["synthetic","noise"]:
        with wave.open(str(BASE/(variant+".wav"))) as f:
            assert (f.getframerate(),f.getsampwidth(),f.getnchannels())==(16000,2,2)
            samples=array.array("h",f.readframes(f.getnframes()))
        for i,event in enumerate(ref):
            filename=f"{variant}-{i}.pcm"
            start=round(event["start"]*16000)*2 + event["lane"]
            end=round(event["end"]*16000)*2 + event["lane"]
            (BASE/filename).write_bytes(samples[start:end:2].tobytes())
            files.append(filename)
    for mode in ["streaming","batch"]:
        with (BASE/(mode+".tsv")).open("w") as log:
            subprocess.run([str(BASE/"decode"),mode,*files],cwd=BASE,stdout=log,check=True)
        lines = (BASE/(mode+".tsv")).read_text().splitlines()
        print(mode,lines[0],flush=True)
        result={}
        for line in lines[1:]:
            file,duration,first,updates,text=line.split("\t",4)
            result[file]=dict(text=text.strip(),ms=float(duration),firstMS=float(first),updates=int(updates))
        for variant in ["synthetic","noise"]:
            series=[]
            edits=0
            count=0
            for i,event in enumerate(ref):
                guess=result[f"{variant}-{i}.pcm"]
                expected=words(event["reference"])
                count+=len(expected)
                edits+=distance(expected,words(guess["text"]))
                series.append(dict(start=event["start"],end=event["end"],lane=event["lane"],**guess))
            out=BASE/f"{mode}-{variant}.json"
            out.write_text(json.dumps(series,indent=2)+"\n")
            print(mode,variant,len(series),"turns",edits,"edits",count,"reference words",round(100*edits/count,1),"% WER",flush=True)
            for event in series: print(" ",event["text"],flush=True)

if __name__=="__main__":
    parser=argparse.ArgumentParser()
    parser.add_argument("--build-only",action="store_true")
    build()
    if not parser.parse_args().build_only: run()
