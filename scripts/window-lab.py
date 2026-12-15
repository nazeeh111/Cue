#!/usr/bin/env python3
"""Assemble a debug-only visual test bundle. Launch it from Finder.

The lab bypasses real profiles, accounts and device permissions. It uses
only the sample windows, with optional synthetic speech or timed events.
"""
import argparse
import json
import plistlib
import wave
import shutil
import subprocess
import tempfile
from pathlib import Path

parser = argparse.ArgumentParser()
voices=parser.add_mutually_exclusive_group()
voices.add_argument("--audio",action="store_true",help="Add the generated synthetic fixtures to the local lab only")
voices.add_argument("--apple-voices",action="store_true",help="Use the separately generated macOS test voices")
voices.add_argument("--trace",action="store_true",help="Render timed synthetic finals without recognition")
args = parser.parse_args()
root = Path(__file__).resolve().parents[1]
source = root/".build"/"debug"/"Cue"
identifier="io.github.nazeeh111.Cue.WindowLab"
if identifier.encode() not in source.read_bytes():
    raise SystemExit("Build the debug Cue executable first")
(root/".work").mkdir(exist_ok=True)
out=Path(tempfile.mkdtemp(prefix="window-lab-",dir=root/".work"))
with tempfile.TemporaryDirectory(prefix="Cue-view-") as work:
    app=Path(work)/"Cue Window Lab.app"
    binary=app/"Contents"/"MacOS"/"CueViews"
    binary.parent.mkdir(parents=True)
    shutil.copyfile(source,binary)
    binary.chmod(0o755)
    info={"CFBundleIdentifier":identifier,"CFBundleExecutable":binary.name,
          "CFBundlePackageType":"APPL","CFBundleVersion":"1","CFBundleName":app.stem,
          "LSMinimumSystemVersion":"26.0","NSHighResolutionCapable":True}
    if args.trace:
        resources=app/"Contents"/"Resources"
        resources.mkdir()
        trace=json.loads((root/"Examples"/"Replay.json").read_text())
        (resources/"turns.json").write_text(json.dumps(trace["stamps"]))
        for name in ("synthetic","noise"):
            (resources/(name+".json")).write_text(json.dumps(trace[name]))
    if args.audio or args.apple_voices:
        from voices import SCRIPT
        source_dir = root/".work"/("system-voices" if args.apple_voices else "speech")
        timings = json.loads((source_dir/"reference.json").read_text())
        if [t["reference"] for t in timings] != [t[2] for t in SCRIPT]:
            raise ValueError("Use only the original generated seven-turn sample")
        resources=app/"Contents"/"Resources"
        resources.mkdir()
        (resources/"turns.json").write_text(json.dumps([{k:t[k] for k in ("start","end","lane")} for t in timings]))
        for name in ("synthetic.wav","noise.wav"):
            sample=source_dir/name
            with wave.open(str(sample)) as sound:
                if sound.getframerate()!=16000 or sound.getnchannels()!=2 or sound.getnframes()>=16000*60:
                    raise ValueError("Incorrect sample format")
            shutil.copyfile(sample,resources/name)
    (app/"Contents"/"Info.plist").write_bytes(plistlib.dumps(info))
    subprocess.run(["codesign","--force","--sign","-","--timestamp=none",app],check=True)
    subprocess.run(["codesign","--verify","--strict",app],check=True)
    subprocess.run(["ditto","--norsrc","--noextattr",app,out/app.name],check=True)
    print(out/app.name)
