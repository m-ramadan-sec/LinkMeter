"""Exercise the shipped executable with loopback data and synthetic URL markers."""
import json
from pathlib import Path
import subprocess
import sys

cli = Path(sys.argv[1]).resolve()
fixture = Path(__file__).with_name("fixture.py")


def run(lines, expected, trials=None):
    command = [str(cli), "quick", "30"]
    if trials is not None:
        command.append(str(trials))
    process = subprocess.run(command, input=lines, capture_output=True, text=True, timeout=20)
    assert process.returncode == expected, process.returncode
    assert "fixture_only" not in process.stdout + process.stderr
    return json.loads(process.stdout) if expected != 2 else None


def check_quick(row, range_state):
    # Quick mode ends at the first limit. Busy runners can hit the deadline
    # even on loopback. Keep a separate bound for buffered non-Range data.
    received, elapsed = row["bytes"], row["elapsed"]
    assert row["range"] == range_state, (row["range"], range_state)
    assert row["size"] == 1_500_000_000 and row["mbps"] > 0
    ceiling = 4_000_000 if range_state == "confirmed" else 4_999_999
    assert 0 < received <= ceiling and 0 < elapsed < 7, (received, elapsed)
    assert received >= 4_000_000 or elapsed >= 4.9, (received, elapsed)


with subprocess.Popen([sys.executable, str(fixture)], stdout=subprocess.PIPE, text=True) as server:
    try:
        host = f"http://127.0.0.1:{int(server.stdout.readline())}"
        rows = run(f"{host}/redirect?key=fixture_only\n{host}/ignore\n", 0)
        by_id = {r["ordinal"]: r for r in rows}
        check_quick(by_id[1], "confirmed")
        check_quick(by_id[2], "ignored")
        assert rows[0]["mbps"] >= rows[1]["mbps"]
        repeated = run(f"{host}/small\n{host}/small\n", 0, 3)
        assert all(r["fileMatch"] == "verified" and r["attempts"] == 3 and
                   0 <= r["trialStability"] <= 100 for r in repeated)
        conflict = run(f"{host}/small\n{host}/different\n", 1)
        assert all(r["fileMatch"] == "mismatch" for r in conflict)
        run(f"{host}/small\n", 2, 2)
        slow = run(f"{host}/trickle\n", 0)[0]
        check_quick(slow, "confirmed")
        assert slow["bytes"] < 4_000_000 and slow["elapsed"] >= 4.9
        assert run(f"{host}/429\n", 1)[0]["problem"] == "limited"
        run("file:///fixture_only\n", 2)
        print("Deadline stopped slow stream after", slow["elapsed"], "seconds")
        print("CLI OK. Body bytes with Range and without:", by_id[1]["bytes"], by_id[2]["bytes"])
    finally:
        server.terminate()
