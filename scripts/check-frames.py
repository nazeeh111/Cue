#!/usr/bin/env python3
"""Validate the sampled GUI frames, decision and trace from the local synthetic lab."""
import argparse
from pathlib import Path
import json

parser=argparse.ArgumentParser()
parser.add_argument("directory",type=Path,help="The views directory beside Cue Window Lab.app")
root=parser.parse_args().directory
if (root/"result.txt").read_text()!="Completed":
    raise SystemExit("The window experiment did not complete")
for variant in ("synthetic","noise"):
    r=json.loads((root/f"{variant}-timing.json").read_text())
    print(r["input"],variant,r["finals"],"finals",r["partials"],"partials",r["overlaps"],"overlaps",r["visible"],"frame matches")
    for field in ["questionToFinalMS","finalToFrameMS","questionToFrameMS","updateToFrameMS"]:
        print(field,round(r[field],2) if field in r else "missing")
    if not (r.get("finals")==7 and r.get("questionToFrameMS",0)>0 and r.get("updateToFrameMS",0)>0 and r["quotedLine"]==3
            and r["previousRevision"] and r["nextRevision"] and r["previousRevision"]!=r["nextRevision"]
            and r["caughtConflict"] and r["recovered"] and r["lastQuestion"] and r["visible"]==[True]*5):
        raise SystemExit("Check failed for "+variant)
    print("PASS · L3",r["previousRevision"][:8],"→",r["nextRevision"][:8])
