#!/usr/bin/env python3
"""Generate a synthetic duplex call. No microphone, real meeting or external input."""
import array
import hashlib
import json
from pathlib import Path
import random
import subprocess
import wave

BASE = Path(__file__).resolve().parents[1] / ".work" / "speech"
BIN = BASE / "sherpa-onnx-v1.13.8-osx-arm64-shared" / "bin"
RATE = 16000
SCRIPT = [
    ("amy", 0, "I built the search index.", 0.40),
    ("ryan", 1, "What did you build for search and what did the team ship?", -0.48),
    ("amy", 0, "Let me check the release note.", 0.75),
    ("ryan", 1, "The team shipped search yesterday.", 2.00),
    ("ryan", 1, "Correction, the team plans to ship search on Monday.", 1.20),
    ("amy", 0, "I designed the export panel.", -0.60),
    ("ryan", 1, "Who designed the export panel?", -0.35),
]

def pcm(path):
    with wave.open(str(path)) as f:
        assert (f.getframerate(),f.getsampwidth(),f.getnchannels()) == (RATE,2,1)
        values = array.array("h",f.readframes(f.getnframes()))
        assert len(values) > 2000 and max(values) > 100
        return values

def emit(path, values, channels=1):
    with wave.open(str(path),"wb") as f:
        f.setparams((channels,2,RATE,0,"NONE","NONE"))
        f.writeframes(values.tobytes())

def make(folder=BASE, render=None):
    folder.mkdir(exist_ok=True,parents=True)
    tracks = [array.array("h"),array.array("h")]
    truth = []
    until = 0
    for i,(voice,lane,text,gap) in enumerate(SCRIPT):
        voice_dir = BASE / f"vits-piper-en_US-{voice}-low-int8"
        output = folder / f"voice-{i}.wav"
        stamp = output.with_suffix(".sha256")
        digest = hashlib.sha256((voice+" "+text).encode()).hexdigest()
        if render is not None:
            render(lane,text,output)
        elif not output.exists() or not stamp.exists() or stamp.read_text() != digest:
            subprocess.run([BIN / "sherpa-onnx-offline-tts",f"--vits-model={voice_dir}/en_US-{voice}-low.onnx",
                        f"--vits-tokens={voice_dir}/tokens.txt",f"--vits-data-dir={voice_dir}/espeak-ng-data",
                        f"--output-filename={output}",text],check=True,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL,timeout=1200)
            pcm(output)
            stamp.write_text(digest)
        values = pcm(output)
        start = until + round(gap*RATE)
        assert start >= len(tracks[lane])
        tracks[lane].extend([0]*(start-len(tracks[lane])))
        tracks[lane].extend(values)
        until = start + len(values)
        truth.append(dict(start=start/RATE,end=until/RATE,lane=lane,reference=text))
        print(f"{start / RATE:6.2f}s lane {lane} {text}",flush=True)
    for i in range(2):
        tracks[i].extend([0]*(until + RATE - len(tracks[i])))
    stereo = array.array("h",[0])*(2*len(tracks[0]))
    stereo[::2],stereo[1::2] = tracks
    emit(folder/"synthetic.wav",stereo,2)
    rng = random.Random(314159)
    noisy = array.array("h",(max(-32768,min(32767,v+rng.randint(-500,500))) for v in stereo))
    emit(folder/"noise.wav",noisy,2)
    (folder/"reference.json").write_text(json.dumps(truth,indent=2)+"\n")

if __name__ == "__main__":
    make()
