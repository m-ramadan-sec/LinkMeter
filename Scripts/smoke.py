"""Exercise the shipped executable with loopback data and synthetic URL markers."""
import json
from pathlib import Path
import subprocess
import sys

cli = Path(sys.argv[1]).resolve()
fixture = Path(__file__).with_name("fixture.py")


def run(lines, expected):
    command = [str(cli), "quick", "30"]
    process = subprocess.run(command, input=lines, capture_output=True, text=True, timeout=20)
    assert process.returncode == expected, process.returncode
    assert "fixture_only" not in process.stdout + process.stderr
    return json.loads(process.stdout) if expected != 2 else None


with subprocess.Popen([sys.executable, str(fixture)], stdout=subprocess.PIPE, text=True) as server:
    try:
        host = f"http://127.0.0.1:{int(server.stdout.readline())}"
        rows = run(f"{host}/redirect?key=fixture_only\n{host}/ignore\n", 0)
        by_id = {r["ordinal"]: r for r in rows}
        assert by_id[1]["bytes"] == 4_000_000 and by_id[1]["range"] == "confirmed"
        assert 4_000_000 <= by_id[2]["bytes"] < 5_000_000 and by_id[2]["range"] == "ignored"
        assert rows[0]["mbps"] >= rows[1]["mbps"] > 0
        assert rows[0]["size"] == 1_500_000_000
        assert run(f"{host}/429\n", 1)[0]["problem"] == "limited"
        run("file:///fixture_only\n", 2)
        print("CLI OK. Body bytes with Range and without:", by_id[1]["bytes"], by_id[2]["bytes"])
    finally:
        server.terminate()
