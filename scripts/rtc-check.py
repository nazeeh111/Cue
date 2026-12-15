#!/usr/bin/env python3
"""Send only synthetic Cue fixtures between two browser peers on a disposable Mac."""
import base64
import json
import os
from pathlib import Path
import secrets
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import subprocess
import sys
import tempfile
import threading

root = Path(__file__).resolve().parents[1]
frames = root/".work"/"ui"
chrome = Path("/Applications/Google Chrome.app/Contents/MacOS/Google Chrome")
judge = root/".build"/"debug"/"cue-check"


def browser_frames(directory):
    prefix = "/"+secrets.token_hex(24)+"/"
    visits = []
    start = b"""
    window.addEventListener('load', () => {
      import('./rtc.mjs').catch(error =>
        fetch('complete', {method:'POST', body:JSON.stringify({error:'Module: '+error.name})}))
    })
    """
    content = {
        "": ("text/html", b'<!doctype html><body><script src="start.js"></script>'),
        "start.js": ("text/javascript", start),
        "rtc.mjs": ("text/javascript", (root/"scripts"/"rtc.mjs").read_bytes()),
        "card": ("image/png", (frames/"positive.png").read_bytes()),
        "window": ("image/png", (frames/"received.png").read_bytes()),
        "presentation": ("image/png", (frames/"relay"/"received.png").read_bytes()),
    }
    data = {}
    done = threading.Event()

    class SyntheticOnly(BaseHTTPRequestHandler):
        def log_message(self, *args):
            pass

        def do_GET(self):
            key = self.path.removeprefix(prefix)
            if not self.path.startswith(prefix) or key not in content:
                return self.send_error(404)
            visits.append(key or "html")
            mime, body = content[key]
            self.send_response(200)
            self.send_header("Content-Type", mime)
            self.send_header("Content-Length", str(len(body)))
            self.send_header("Cache-Control", "no-store")
            self.send_header("Content-Security-Policy", "default-src 'none'; script-src 'self'; "
                             "img-src 'self'; media-src blob:; connect-src 'self'")
            self.end_headers()
            self.wfile.write(body)

        def do_POST(self):
            size = int(self.headers.get("Content-Length", 0))
            if self.path != prefix+"complete" or not 0 < size <= 12_000_000 or done.is_set():
                return self.send_error(400)
            result = json.loads(self.rfile.read(size))
            data.update(result)
            self.send_response(204)
            self.end_headers()
            done.set()

    with ThreadingHTTPServer(("127.0.0.1", 0), SyntheticOnly) as server:
        threading.Thread(target=server.serve_forever, daemon=True).start()
        url = "http://127.0.0.1:"+str(server.server_port)+prefix
        command = [chrome, "--headless", "--disable-background-networking", "--no-first-run", "--window-size=1280,900",
                   "--user-data-dir="+str(directory/"browser"), url]
        with subprocess.Popen(command, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL) as browser:
            try:
                if not done.wait(60):
                    raise RuntimeError("No browser receipt. Loaded "+",".join(visits)+" · exit "+str(browser.poll()))
            finally:
                browser.terminate()
                server.shutdown()
                try:
                    browser.wait(timeout=8)
                except subprocess.TimeoutExpired:
                    browser.kill()
    return data


def inspect(directory, data):
    if "error" in data:
        raise RuntimeError(data["error"])
    phases = []
    for i, group in enumerate(data["results"]):
        if len(group) != 4:
            raise ValueError("Missing live frame or recording sample")
        images = []
        for j, item in enumerate(group):
            image = directory/f"phase-{i}-{j}.png"
            png = base64.b64decode(item, validate=True)
            if not png.startswith(b"\x89PNG\r\n\x1a\n"):
                raise ValueError("Unreadable sample")
            image.write_bytes(png)
            images.append(image)
        phases.append(images)
    controls, direct, relay = phases
    # Each pass includes a real positive, a remote video frame and three
    # distinct decoded frames of a recording made on the receiving side.
    for mode, captured in [("Window", direct), ("Presentation", relay)]:
        for positive in controls[:2]:
            subprocess.run([judge, "--receiver", positive, *captured], timeout=50, check=True)
        print(f"::notice::{mode} · WebRTC · received live image and 3 recording samples clear."
              " Embedded control seen live and on playback.", flush=True)
    leak = subprocess.run([judge, "--receiver", controls[0], *direct[:3], controls[3]],
                          capture_output=True, text=True, timeout=50)
    if leak.returncode == 0 or "Sample 4 · slide true · cue true" not in leak.stdout:
        raise RuntimeError("Failed to reject a visible card in the recording")
    print(f"::notice::Receiving peer decoded {int(data['decoded'])} frames with {data.get('codec')}. "
          "Injected recording leak rejected.")


if __name__ == "__main__":
    if os.environ.get("GITHUB_ACTIONS") != "true" or os.environ.get("RUNNER_ENVIRONMENT") != "github-hosted":
        raise SystemExit("Use the compatibility workflow on an isolated GitHub-hosted Mac.")
    try:
        with tempfile.TemporaryDirectory(prefix="Cue-RTC-") as tmp:
            if sys.argv[1:] == ["--browser"]:
                print(subprocess.check_output([chrome, "--version"], text=True).strip())
                report = browser_frames(Path(tmp))
            elif not sys.argv[1:]:
                from rtc_call import peer_frames
                report = peer_frames(Path(tmp), frames)
            else:
                raise SystemExit("Use no arguments for native peers or --browser to test Chrome.")
            inspect(Path(tmp), report)
    except Exception as error:
        detail = str(error)[:190].replace("\n", " ")
        print(f"::error::WebRTC check · {type(error).__name__} · {detail}", flush=True)
        raise
