#!/usr/bin/env python3
"""Repeat only the clean streaming arm with an additional 1.5 s of silence."""
from pathlib import Path
import json
import subprocess

base = Path(__file__).resolve().parents[1] / ".work" / "speech"
timing = json.loads((base/"reference.json").read_text())
files = []
for i in range(7):
    name = f"padded-{i}.pcm"
    (base/name).write_bytes(bytes(48000)+(base/f"synthetic-{i}.pcm").read_bytes())
    files.append(name)
result = subprocess.run([str(base/"decode"),"streaming",*files],cwd=base,check=True,capture_output=True,text=True)
(base/"padded.tsv").write_text(result.stdout)
series=[]
for line,event in zip(result.stdout.splitlines()[1:],timing):
    name,ms,first,updates,text=line.split("\t",4)
    assert name == files[len(series)]
    series.append(dict(start=event["start"],end=event["end"],lane=event["lane"],ms=float(ms),
                       firstMS=float(first),updates=int(updates),text=text.strip()))
assert len(series)==7
(base/"padded-synthetic.json").write_text(json.dumps(series,indent=2)+"\n")
print(result.stdout)
