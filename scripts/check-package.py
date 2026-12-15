"""Verify the ZIP a person receives, including its executable, icon and SHA-256."""
import hashlib
import os
from pathlib import Path
import plistlib
import stat
import subprocess
import sys
import tempfile
from zipfile import ZipFile
from icns import check

def require(condition,why):
    if not condition: raise ValueError(why)

archive=Path(sys.argv[1]).resolve()
digest=hashlib.sha256(archive.read_bytes()).hexdigest()
manifest=Path(str(archive)+".sha256").read_text().split()
require(manifest==[digest,archive.name],"Checksum mismatch")
base="Cue.app/Contents/"
expected={base+name for name in ["Info.plist","MacOS/Cue","Resources/Cue.icns","Resources/LICENSE","_CodeSignature/CodeResources"]}
with ZipFile(archive) as z:
    files=[entry for entry in z.infolist() if not entry.is_dir()]
    require(len(files)==len(expected) and {e.filename for e in files}==expected,"Unexpected package contents")
    require(not any(stat.S_ISLNK(e.external_attr>>16) for e in z.infolist()),"Unexpected symbolic link")
    require((z.getinfo(base+"MacOS/Cue").external_attr>>16)&0o111,"Executable bit missing")
    payload=z.read(base+"MacOS/Cue")
    home=os.fsencode(str(Path.home())+"/")
    require(home not in payload and b"/Users/runner/work/" not in payload,"Private build path in executable")
    check(z.read(base+"Resources/Cue.icns"))
    info=plistlib.loads(z.read(base+"Info.plist"))
    require(info["CFBundleIdentifier"]=="io.github.nazeeh111.Cue" and info["CFBundleExecutable"]=="Cue","Wrong app")
    require(f'Cue-{info["CFBundleShortVersionString"]}-' in archive.name,"Version mismatch")
    for key in ("NSMicrophoneUsageDescription","NSAudioCaptureUsageDescription","NSScreenCaptureUsageDescription"):
        require(info.get(key),"Missing permission explanation")
with tempfile.TemporaryDirectory(prefix="Cue-check-") as temp:
    subprocess.run(["ditto","-x","-k",str(archive),temp],check=True)
    app=Path(temp)/"Cue.app"
    subprocess.run(["codesign","--verify","--strict",str(app)],check=True)
    require(os.access(app/"Contents/MacOS/Cue",os.X_OK),"Cannot execute after extraction")
print("PASS · digest, five files, ten icon sizes, executable, usage strings and signature after extraction")
