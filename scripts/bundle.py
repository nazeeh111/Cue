"""Sign in a short-lived staging directory, outside file-provider metadata.
Only copy the complete archive, checksum and extracted app into the project.
"""
from pathlib import Path
import hashlib
import os
import platform
import plistlib
import shutil
import subprocess
import sys
import tempfile
from icns import write

binary, out = (Path(p).resolve() for p in sys.argv[1:3])
release = sys.argv[3]=="release"
info = plistlib.loads(Path("Resources/Info.plist").read_bytes())
archive = f'Cue-{info["CFBundleShortVersionString"]}-{platform.machine()}.zip'

def run(*args):
    subprocess.run(list(args),check=True)

# iCloud Drive may attach FinderInfo to an app while it is being assembled.
# No quarantine or extended attributes are removed from a user's installation.
with tempfile.TemporaryDirectory(prefix="Cue-build-") as temp:
    app = Path(temp)/"Cue.app"
    contents = app/"Contents"
    mac = contents/"MacOS"
    res = contents/"Resources"
    mac.mkdir(parents=True)
    res.mkdir()
    shutil.copyfile(binary,mac/"Cue")
    (mac/"Cue").chmod(0o755)
    if release: run("xcrun","strip","-S",mac/"Cue")
    shutil.copyfile("Resources/Info.plist",contents/"Info.plist")
    shutil.copyfile("LICENSE",res/"LICENSE")
    write(out/"Cue.iconset",res/"Cue.icns")
    run("plutil","-lint",contents/"Info.plist")
    identity = os.environ.get("CUE_SIGN_IDENTITY") or "-"
    timestamp = "--timestamp=none" if identity=="-" else "--timestamp"
    run("codesign","--force","--options","runtime",timestamp,"--entitlements","Resources/Cue.entitlements","--sign",identity,app)
    run("codesign","--verify","--strict","--verbose=2",app)
    run("ditto","-c","-k","--keepParent","--norsrc","--noextattr",app,out/archive)
    checksum = hashlib.sha256((out/archive).read_bytes()).hexdigest()
    (out/(archive+".sha256")).write_text(f"{checksum}  {archive}\n")
    run("ditto","-x","-k",out/archive,out)
    print(out/archive)
    print(checksum)
