#!/usr/bin/env python3
"""Build a local diagnostic with the same on-device audio pipelines as Cue."""
import os, plistlib, shutil, subprocess, tempfile, wave
from pathlib import Path

root = Path(__file__).resolve().parents[1]
sample = root/".work"/"speech"/"endurance"/"long-call.wav"
out = root/".work"/"native-stream"
out.mkdir(parents=True,exist_ok=True)
with wave.open(str(sample)) as sound:
    assert sound.getnchannels()==2 and sound.getframerate()==16000
    assert sound.getsampwidth()==2 and sound.getnframes()%(60*16000)==0
with tempfile.TemporaryDirectory(prefix="Cue-stream-") as path:
    app = Path(path)/"Cue Stream Lab.app"
    resources = app/"Contents"/"Resources"
    binary = app/"Contents"/"MacOS"/"CueStreamLab"
    resources.mkdir(parents=True)
    binary.parent.mkdir()
    shutil.copyfile(sample,resources/sample.name)
    metadata={"CFBundleExecutable":binary.name,"CFBundleIdentifier":"io.github.nazeeh111.Cue.StreamLab",
              "CFBundleName":app.stem,"CFBundlePackageType":"APPL","CFBundleVersion":"1",
              "LSMinimumSystemVersion":"26.0","NSHighResolutionCapable":True}
    (app/"Contents"/"Info.plist").write_bytes(plistlib.dumps(metadata))
    env=dict(os.environ,CLANG_MODULE_CACHE_PATH=str(root/".build"/"cache"))
    sources=sorted((root/"Sources"/"CueCore").glob("*.swift"))
    subprocess.run(["xcrun","swiftc","-parse-as-library","-swift-version","5","-target","arm64-apple-macos26.0",
                    "-D","CUE_SPEECH_TRIAL","-whole-module-optimization","-Onone",*sources,
                    root/"scripts"/"stream-lab.swift","-o",binary],check=True,env=env)
    subprocess.run(["codesign","--sign","-","--force","--timestamp=none",app],check=True)
    subprocess.run(["ditto","--norsrc","--noextattr",app,out/app.name],check=True)
    print(out/app.name)
