#!/usr/bin/env python3
"""Launch the real app with only synthetic inputs, then inspect the receiver."""
from pathlib import Path
import os, subprocess, sys
base = Path(__file__).resolve().parents[1]
app = Path(os.environ.get("CUE_APP", str(base/".build/debug/Cue")))
check = base/".build/debug/cue-check"
output = base/".work/ui"
share = "--share-probe" in sys.argv
def run(args):
    try:
        subprocess.run(args,check=True,cwd=base,timeout=150)
    except subprocess.TimeoutExpired:
        raise SystemExit("Window test timed out. A logged-in macOS desktop is required.")
run([app,"--self-check"] + (["--share-probe"] if share else []))
for name in ("answer","setup","correction","conflict","evidence","rehearsal"):
    assert (output/(name+".png")).stat().st_size > 500
if share:
    run([check,"--receiver",output/"correction.png",output/"received.png",output/"received.mov"])
