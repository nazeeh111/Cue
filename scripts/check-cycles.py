#!/usr/bin/env python3
"""Check the strict scorer on measured synthetic finals and a missing question."""
from pathlib import Path
import copy
import json
import subprocess
import tempfile

root = Path(__file__).resolve().parents[1]
trace = json.loads((root/"Examples/Replay.json").read_text())
cycles = []
for name in ("synthetic", "noise"):
    cycles.append(dict(offset=0, noise=name=="noise", questionEnd=trace["stamps"][1]["end"], heard=trace[name]))


def check(records, path):
    path.write_text(json.dumps(records))
    return subprocess.run([root/".build"/"debug"/"cue-check", "--continuous", path],
                          text=True, capture_output=True, timeout=90)


with tempfile.TemporaryDirectory(prefix="Cue-cycles-") as temp:
    file = Path(temp)/"cycles.json"
    good = check(cycles, file)
    if good.returncode != 0 or good.stdout.count("superseded Friday 0") != 4:
        raise SystemExit(good.stdout+"Expected clean and noisy checks with a known caller and mixed voices")
    # Keep an intact exchange in each condition. A partial pass cannot mask
    # the single missing question on the other copy of the clean exchange.
    broken = copy.deepcopy(cycles)+copy.deepcopy(cycles)
    del broken[0]["heard"][1]
    bad = check(broken, file)
    if bad.returncode == 0 or "mismatch" not in bad.stderr:
        raise SystemExit("A dropped question did not trigger a scoring failure")
    print("All four replay conditions passed. The missing-question control failed as expected.")
