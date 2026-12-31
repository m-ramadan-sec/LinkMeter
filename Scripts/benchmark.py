"""Time real full transfers against estimates on a controlled loopback server."""
import csv
from http.client import HTTPConnection
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import json
from pathlib import Path
import statistics
import subprocess
import sys
from threading import Thread
from time import monotonic, sleep

TOTAL = 12_000_000
FIRST = 4_000_000
# Decimal bytes/s before and after byte 4,000,000.
PROFILES = {"steady": (6e6, 6e6), "slower-tail": (6e6, 3e6), "faster-tail": (3e6, 6e6)}


class Fixture(BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def do_GET(self):
        initial, tail = PROFILES[self.path[1:]]
        part = self.headers.get("Range") == "bytes=0-3999999"
        length = FIRST if part else TOTAL
        self.send_response(206 if part else 200)
        if part:
            self.send_header("Content-Range", f"bytes 0-{FIRST-1}/{TOTAL}")
        self.send_header("Content-Length", str(length))
        self.send_header("Content-Type", "application/octet-stream")
        self.end_headers()
        start = monotonic()
        block = bytes(25_000)
        for n in range(len(block), length + 1, len(block)):
            due = min(n, FIRST) / initial + max(n - FIRST, 0) / tail
            sleep(max(0, start + due - monotonic()))
            self.wfile.write(block)


def run(binary, port, profile):
    link = f"http://127.0.0.1:{port}/{profile}"
    proc = subprocess.run([binary, "quick", "50", "3"], text=True, input=link + "\n",
                          capture_output=True, check=True, timeout=25)
    row, = json.loads(proc.stdout)
    assert row["successes"] == 3 and row["bytes"] == 3 * FIRST and row["size"] == TOTAL
    client = HTTPConnection("127.0.0.1", port, timeout=12)
    start = monotonic()
    client.request("GET", "/" + profile)
    response = client.getresponse()
    count = 0
    while data := response.read(65536):
        count += len(data)
    actual = monotonic() - start
    client.close()
    assert response.status == 200 and count == TOTAL
    eta = row["etaSeconds"]
    return eta, actual, abs(eta - actual) / actual * 100


if __name__ == "__main__":
    server = ThreadingHTTPServer(("127.0.0.1", 0), Fixture)
    Thread(target=server.serve_forever, daemon=True).start()
    writer = csv.writer(sys.stdout, lineterminator="\n")
    writer.writerow(["profile", "round", "estimate_s", "actual_s", "absolute_error_pct"])
    errors = []
    try:
        for i in range(3):
            for profile in PROFILES:
                values = run(str(Path(sys.argv[1]).resolve()), server.server_port, profile)
                errors.append(values[-1])
                writer.writerow([profile, i + 1, *(f"{v:.6f}" for v in values)])
                sys.stdout.flush()
    finally:
        server.shutdown()
        server.server_close()
    print(f"Mean absolute percentage error: {statistics.mean(errors):.2f}%", file=sys.stderr)
