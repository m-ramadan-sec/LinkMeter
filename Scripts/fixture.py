"""Loopback only. Serve deterministic payloads without logging request URLs."""
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import urlsplit
import sys
from base64 import b64encode
from hashlib import sha256
import time


class Handler(BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def do_GET(self):
        route = urlsplit(self.path).path.split("/")[1]
        if self.headers.get("Cookie") or self.headers.get("Authorization"):
            self.send_error(403)
            return
        if route == "cookie":
            self.send_response(302)
            self.send_header("Location", "/fast/file.bin")
            self.send_header("Set-Cookie", "fixture=only; Path=/")
            self.end_headers()
            return
        if route in ("redirect", "loop", "unsafe"):
            self.send_response(302)
            self.send_header("Location", {"redirect": "/fast/file.bin", "loop": "/loop",
                                          "unsafe": "ftp://127.0.0.1/test"}[route])
            self.end_headers()
            return
        if route == "challenge":
            self.send_response(401)
            self.send_header("WWW-Authenticate", 'Basic realm="test"')
            self.end_headers()
            return
        if route.isdigit():
            self.send_error(int(route))
            return
        if route == "wait":
            time.sleep(45)
            return
        if route == "broken":
            self.connection.sendall(b"bad\r\n\r\n")
            return
        if route in ("html", "sniff"):
            self.send_response(200)
            self.send_header("Content-Type", "text/html" if route == "html" else "application/octet-stream")
            self.end_headers()
            self.wfile.write(b"<!doctype html><html>login</html>")
            return
        total = 1_500_000_000 if route not in {"small", "different", "wrong"} else 10000
        partial = route != "ignore" and self.headers.get("Range", "").startswith("bytes=0-")
        length = min(total, int(self.headers["Range"][8:]) + 1) if partial else total
        self.send_response(206 if partial else 200)
        if partial:
            value = f"bytes 0-{length-1}/{total}"
            self.send_header("Content-Range", "bytes 2-4/1" if route == "bad-range" else value)
        if route in {"digest", "wrong", "other-digest", "malformed", "part-only"}:
            marker = b"other" if route == "other-digest" else b"fixture"
            value = b64encode(sha256(marker).digest()).decode()
            field = "Content-Digest" if route == "part-only" else "Repr-Digest"
            self.send_header(field, "sha-256=:bad:" if route == "malformed" else f"sha-256=:{value}:")
        self.send_header("Content-Length", str(length))
        self.send_header("Content-Type", "application/octet-stream")
        self.send_header("Content-Disposition", 'attachment; filename="archive.bin"')
        self.end_headers()
        block = b"x" * 32768 if route == "different" else bytes(32768)
        speed = {"slow": 5, "medium": 13, "fast": 26, "line": 32, "trickle": 1}.get(route, 56)
        sent = 0
        try:
            while sent < length:
                chunk = block[:length-sent]
                self.wfile.write(chunk)
                sent += len(chunk)
                if route == "truncate":
                    return
                if route == "stall":
                    time.sleep(30)
                    return
                time.sleep(len(chunk)*8/1e6/speed)
        except (ConnectionError, OSError):
            pass


if __name__ == "__main__":
    server = ThreadingHTTPServer(("127.0.0.1", int(sys.argv[1]) if len(sys.argv)>1 else 0), Handler)
    print(server.server_port, flush=True)
    server.serve_forever()
