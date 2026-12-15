#!/usr/bin/env python3
"""Metrics for the foreground, audio-file Apple comparison."""
import json
import statistics
from listen import BASE, distance, words

lab = BASE.parent/"native-lab"
reference=json.loads((BASE/"reference.json").read_text())
for variant in ("synthetic","noise"):
    rows=json.loads((lab/f"native-{variant}.json").read_text())
    if len(rows)!=7 or len(rows)!=len(reference): raise ValueError("Speech run incomplete")
    n=score=0
    for ref, row in zip(reference,rows):
        if any(ref[k]!=row[k] for k in ("start","end","lane")): raise ValueError("Timing mismatch")
        expected=words(ref["reference"])
        n+=len(expected)
        score+=distance(expected,words(row["text"]))
    print(variant,score,"edits",n,"words",round(100*score/n,2),"% WER")
    print("median first update (ms)",round(statistics.median(r["firstMS"] for r in rows),2),
          "median finish (ms)",round(statistics.median(r["ms"] for r in rows),2),
          "max (ms)",round(max(r["ms"] for r in rows),2),"updates",sum(r["updates"] for r in rows))
answers=json.loads((lab/"native-answers.json").read_text())
if len(answers)!=8: raise ValueError("Language run incomplete")
for row in answers:
    print(row["scenario"],"%.3f s first, %.3f s complete"%(row["firstMS"]/1000,row["completeMS"]/1000),
          row["updates"],"updates",row["text"])
print("First token median (s)",round(statistics.median(r["firstMS"] for r in answers)/1000,3))
print("Completion median (s)",round(statistics.median(r["completeMS"] for r in answers)/1000,3))
