#!/usr/bin/env python3
"""Build an isolated test app from local synthetic input. Do not redistribute it."""
import argparse, json, os, plistlib, subprocess, tempfile, wave
from context_prompts import cases
from pathlib import Path
root = Path(__file__).resolve().parents[1]
parser=argparse.ArgumentParser()
parser.add_argument("--context",action="store_true",help="Compare fresh prompts from the distinct synthetic call states")
context=parser.parse_args().context
speech = root/".work"/"speech"
lab = root/".work"/("context-lab" if context else "native-lab")
lab.mkdir(parents=True,exist_ok=True)
times = [] if context else json.loads((speech/"reference.json").read_text())
if not context and len(times)!=7: raise ValueError("Generate the seven-turn example first")
build = tempfile.TemporaryDirectory(prefix="Cue-native-")
app = Path(build.name)/("Cue Context Lab.app" if context else "Cue Native Lab.app")
resources=app/"Contents"/"Resources"
executable=app/"Contents"/"MacOS"/"CueLab"
resources.mkdir(parents=True)
executable.parent.mkdir()
for variant in ["synthetic","noise"]:
    for i,turn in enumerate(times):
        data=(speech/f"{variant}-{i}.pcm").read_bytes()
        assert 0<len(data)<16000*2*15
        with wave.open(str(resources/f"{variant}-{i}.wav"),"wb") as f:
            f.setparams((1,2,16000,0,"NONE","NONE"))
            f.writeframes(data)
(resources/"times.json").write_text(json.dumps([{k:t[k] for k in ("start","end","lane")} for t in times]))
metadata={"CFBundleExecutable":"CueLab","CFBundleIdentifier":"io.github.nazeeh111.Cue.NativeLab","CFBundleName":"Cue Native Lab",
          "CFBundlePackageType":"APPL","CFBundleVersion":"1","LSMinimumSystemVersion":"26.0","NSHighResolutionCapable":True}
if context:
    metadata["CFBundleIdentifier"]="io.github.nazeeh111.Cue.ContextLab"
    metadata["CFBundleName"]=app.stem
    (resources/"contexts.json").write_text(json.dumps(cases(root/"Examples"/"Continuous.tsv")))
(app/"Contents/Info.plist").write_bytes(plistlib.dumps(metadata))
env=dict(os.environ,CLANG_MODULE_CACHE_PATH=str(root/".build"/"cache"))
subprocess.run(["xcrun","swiftc","-parse-as-library","-swift-version","5","-target","arm64-apple-macos26.0",str(root/"scripts"/"native-lab.swift"),"-o",str(executable)],check=True,env=env)
subprocess.run(["codesign","--sign","-","--force","--timestamp=none",str(app)],check=True)
dest=lab/app.name
subprocess.run(["ditto","--norsrc","--noextattr",str(app),str(dest)],check=True)
print(dest)
build.cleanup()
