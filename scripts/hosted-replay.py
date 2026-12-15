#!/usr/bin/env python3
"""An optional GitHub-hosted macOS test. Creates the audio on the runner.
No external speech provider, personal data, or uploaded audio artifact.
"""
import json
import os
from pathlib import Path
import re
import subprocess
import sys
from voices import make

root=Path(__file__).resolve().parents[1]
speech=root/".work"/"system-voices"

def synthesize(lane,text,filename):
    aiff=filename.with_suffix(".aiff")
    subprocess.run(["/usr/bin/say","-v",voices[lane],"-r","157","-o",aiff,text],check=True,timeout=25)
    subprocess.run(["/usr/bin/afconvert","-f","WAVE","-d","LEI16@16000","-c","1",aiff,filename],check=True,timeout=20)

def available():
    listing=subprocess.check_output(["/usr/bin/say","-v","?"],text=True,timeout=20)
    names=[m.group(1).strip() for line in listing.splitlines()
           if (m:=re.match(r"^(.+?)\s+en[_-][A-Z]{2}\s+",line))]
    normal=["Samantha","Alex","Daniel","Karen","Moira","Tessa","Rishi","Fiona"]
    return [voice for voice in normal if voice in names][:2]

def notice(message):
    print("::notice::"+message,flush=True)

if __name__=="__main__":
    if os.environ.get("GITHUB_ACTIONS")!="true" or os.environ.get("RUNNER_ENVIRONMENT")!="github-hosted":
        raise SystemExit("Run this check on a GitHub-hosted Mac. Use window-lab.py for local testing.")
    timed=sys.argv[1:]==["--trace"]
    if not timed:
        voices=available()
        if len(voices)<2: raise SystemExit("This runner lacks two standard English voices.")
        notice("Apple synthetic voices · "+" and ".join(voices))
    try:
        if not timed: make(folder=speech,render=synthesize)
        bundle=Path(subprocess.check_output([sys.executable,"scripts/window-lab.py","--trace" if timed else "--apple-voices"],text=True,cwd=root).strip())
        test=bundle/"Contents"/"MacOS"/"CueViews"
        results=bundle.parent/"views"
        status=subprocess.run([test],cwd=root,timeout=335,env=dict(os.environ,CUE_TEST_ENGLISH_ASSET="0" if timed else "1"))
        if status.returncode:
            if (results/"result.txt").is_file(): notice((results/"result.txt").read_text()[:200])
            raise SystemExit("Apple speech or rendered frames unavailable.")
        for voice in ("synthetic","noise"):
            row=json.loads((results/(voice+"-timing.json")).read_text())
            if (row.get("input")=="Timed final events") != timed: raise RuntimeError("Wrong test mode")
            notice(voice+" measured on this runner · "+json.dumps(row,separators=(",",":")))
        subprocess.run([sys.executable,"scripts/check-frames.py",results],check=True)
    except (AssertionError,subprocess.SubprocessError) as failure:
        notice("Synthetic replay unavailable at "+type(failure).__name__)
        raise
