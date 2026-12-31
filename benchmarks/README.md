# How far off was the download estimate?

On December 31, 2026 we ran the release-mode LinkMeter 1.6.0 CLI on an Apple Silicon Mac. We compared its estimate with a separately timed full download from a paced loopback server. These nine observations measure three controlled conditions, with equal weight for each condition.

| Rate over first 4 MB → remaining 8 MB | Runs | Mean estimate | Mean actual | Mean absolute percentage error |
|---|---:|---:|---:|---:|
| 6 → 6 MB/s | 3 | 2.017 s | 2.010 s | 0.35% |
| 6 → 3 MB/s | 3 | 2.016 s | 3.338 s | 39.62% |
| 3 → 6 MB/s | 3 | 4.047 s | 2.675 s | 51.28% |
| All profiles | 9 | | | **30.41%** |

[Raw observations](macos-1.6.0.csv) · [Benchmark script](../Scripts/benchmark.py)

## Reproduce on macOS

Run from the repository root with Swift and Python 3.10 or later. No third-party service is involved.

```sh
swift build -c release
python3 Scripts/benchmark.py .build/release/linkmeter > my-run.csv
```

Each estimate uses the median rate of three Quick requests for the same first 4,000,000 bytes of a 12,000,000-byte file. The script then times a new full HTTP GET from before connection setup through the last body read. The body stays in memory and is discarded in chunks. The CLI reference of 50 Mbps has no effect on the estimate. Each row reports 100 × |estimate − actual| / actual. The final number is the unweighted mean of those nine errors.

The two changing profiles deliberately hide a rate change beyond the sampled range. Even three consistent samples can miss it. Real networks add latency, congestion and server policies. There is no TLS, disk write, CDN, browser or public network in this test. Treat the result as a reproducible limitation of prefix sampling, not a general accuracy claim.
