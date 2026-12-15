#!/usr/bin/env python3
"""One-shot compatibility fixture. Accept only the hardcoded, synthetic probes.

A Swift test starts this helper on a kernel-selected port on 127.0.0.1. The
helper exits with its parent, retains nothing and makes no outgoing requests.
"""
import base64
import hashlib
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import json
import struct
import sys
import threading
import time


def segment(text, start, speaker, final=True, boundary=False):
    return dict(type="Results", start=start, duration=0.5, is_final=final, speech_final=boundary,
                channel=dict(alternatives=[dict(transcript=text, words=[
                    dict(speaker=speaker, word=text, punctuated_word=text, start=start, end=start+0.5)
                ])]))


class Fixture(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def log_message(self, *args):
        pass

    def do_POST(self):
        count = int(self.headers.get("Content-Length", 0))
        if self.path != "/v1/chat/completions" or self.headers.get("Authorization") or not 0 < count < 2048:
            return self.send_error(400)
        request = json.loads(self.rfile.read(count))
        case = request["model"]
        if not request["stream"] or "Who designed checkout?" not in request["messages"][0]["content"]:
            return self.send_error(400)
        if case in ["401", "402", "429", "503", "504"]:
            return self.send_error(int(case))
        if case not in ["valid", "partial", "cancel", "invalid"]:
            return self.send_error(400)
        self.send_response(200)
        self.send_header("Content-Type", "text/event-stream")
        self.send_header("Transfer-Encoding", "chunked")
        self.end_headers()

        def chunk(data):
            self.wfile.write(b"%x\r\n" % len(data) + data + b"\r\n")
            self.wfile.flush()

        try:
            # Split field names and delimiters across real HTTP chunks.
            chunk(b'da')
            chunk(b'ta: {"choices":[{"delta":')
            text = b"8" if case == "invalid" else b"2"
            chunk(b'{"content":"' + text + b'"}}]}\n\n')
            if case == "cancel":
                time.sleep(8)
            if case != "partial":
                time.sleep(0.05)
                chunk(b"data: [DO")
                chunk(b"NE]\n\n")
            chunk(b"")
        except (BrokenPipeError, ConnectionResetError):
            pass

    def do_GET(self):
        if self.path != "/speech" or self.headers.get("Upgrade", "").lower() != "websocket" or self.headers.get("Authorization"):
            return self.send_error(400)
        self.connection.settimeout(12)
        key = self.headers["Sec-WebSocket-Key"]
        accept = hashlib.sha1((key+"258EAFA5-E914-47DA-95CA-C5AB0DC85B11").encode("ascii")).digest()
        self.send_response(101)
        self.send_header("Connection", "Upgrade")
        self.send_header("Upgrade", "websocket")
        self.send_header("Sec-WebSocket-Accept", base64.b64encode(accept).decode("ascii"))
        self.end_headers()
        self.close_connection = True
        # One masked binary message of exactly 1,600 generated Int16 samples.
        if self.rfile.read(4) != b"\x82\xfe\x0c\x80":
            return
        mask = self.rfile.read(4)
        body = self.rfile.read(3200)
        if len(mask) != 4 or bytes(value ^ mask[i % 4] for i, value in enumerate(body)) != struct.pack("<hh", 7, -7)*800:
            return
        for update in [segment("What did you", 2, 0, final=False),
                       segment("What did you build for search", 2, 0),
                       segment("and what did the team ship?", 2.6, 0, boundary=True),
                       segment("The team shipped search yesterday.", 5, 1, boundary=True),
                       dict(type="Error", err_code="INSUFFICIENT_CREDITS", description="expired quota")]:
            payload = json.dumps(update).encode()
            header = bytes([0x81, len(payload)]) if len(payload) < 126 else b"\x81\x7e"+struct.pack(">H",len(payload))
            self.wfile.write(header+payload)
            self.wfile.flush()
        self.rfile.read(2)


if __name__ == "__main__":
    try:
        listener = ThreadingHTTPServer(("127.0.0.1", 0), Fixture)
    except PermissionError:
        print("loopback-bind-denied", flush=True)
        raise SystemExit(0)
    with listener as server:
        threading.Thread(target=server.serve_forever, daemon=True).start()
        print(server.server_port, flush=True)
        sys.stdin.buffer.read(1)
        server.shutdown()
