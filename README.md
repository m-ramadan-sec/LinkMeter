<p align="center"><img src="docs/icon.png" width="104" alt=""></p>
<h1 align="center">LinkMeter</h1>
<p align="center">Compare direct download links on Windows and macOS before downloading a large file.</p>
<p align="center">
  <a href="https://github.com/m-ramadan-sec/LinkMeter/actions/workflows/ci.yml"><img alt="macOS builds and tests" src="https://github.com/m-ramadan-sec/LinkMeter/actions/workflows/ci.yml/badge.svg?branch=main"></a>
  <a href="https://github.com/m-ramadan-sec/LinkMeter/actions/workflows/windows.yml"><img alt="Windows tests and packaging" src="https://github.com/m-ramadan-sec/LinkMeter/actions/workflows/windows.yml/badge.svg?branch=main"></a>
  <a href="https://github.com/m-ramadan-sec/LinkMeter/releases/latest"><img alt="Latest release" src="https://img.shields.io/github/v/release/m-ramadan-sec/LinkMeter?color=ffb753"></a>
  <img alt="macOS 13 and newer" src="https://img.shields.io/badge/macOS-13%2B-252525">
  <a href="LICENSE"><img alt="MIT license" src="https://img.shields.io/badge/license-MIT-ffb753"></a>
</p>
<p align="center"><a href="https://linkmeter.moramadan.com/">Website</a> · <a href="https://github.com/m-ramadan-sec/LinkMeter/releases/tag/v1.6.0">Download</a> · <a href="#local-demo">Local demo</a> · <a href="https://linkmeter.moramadan.com/ar/">بالعربي</a></p>

**Which mirror will finish first?** A game patch, Linux ISO, video archive or installer might be available from several servers. Paste the direct links and LinkMeter samples each one in sequence. See the estimated time and copy the fastest successful link. No account or proxy service is involved.

[Download for Windows x64](https://github.com/m-ramadan-sec/LinkMeter/releases/download/v1.6.0/LinkMeter-1.6.0-Windows-x64.zip) · [Download for Mac](https://github.com/m-ramadan-sec/LinkMeter/releases/download/v1.6.0/LinkMeter-1.6.0-macOS.dmg) · [Checksums](https://github.com/m-ramadan-sec/LinkMeter/releases/download/v1.6.0/SHA256SUMS)

![LinkMeter comparing three local mirrors and estimating the time for a 12 GB file on macOS](docs/results.png)

*The test above uses a local HTTP fixture with three paced responses and a 12 GB size override. At 20.90 Mbps the estimate is about 1 h 16 min. These controlled measurements describe this fixture only.*

<a href="https://apps.microsoft.com/detail/9NQDPTPWBGDK?referrer=appbadge&amp;mode=full" target="_blank" rel="noopener noreferrer"><img src="https://get.microsoft.com/images/en-us%20dark.svg" width="200" alt="Get LinkMeter from Microsoft Store"></a>

## Do the mirrors match?

Version 1.6 starts new desktop users with three Quick trials per link (about 12 MB maximum target, plus any optional reference sample). Existing preferences are respected. When two or more trials succeed, **Across trials** uses 100 × max(0, 1 − population standard deviation / mean) of the successful trial speeds. It measures consistency, not prediction accuracy.

The batch verdict uses only successful responses. The manual ETA size has no effect. A conflict within a single mirror also blocks a recommendation.

| JSON `fileMatch` | Evidence |
|---|---|
| `verified` | Every successful sample covered a complete, known-length file. Locally computed SHA-256 values agree. |
| `reported` | SHA-256 values agree, relying on at least one server's simple `Repr-Digest: sha-256=:…:` field. |
| `sizeOnly` | Known lengths agree. At least one file lacks a usable digest. |
| `unknown` | Insufficient length and digest evidence. |
| `mismatch` | Sizes or SHA-256 values conflict. The recommended link cannot be copied. |

Unrecognized digests and partial response body digests are ignored. No extra full download is started. A matching fingerprint cannot establish publisher authenticity. Digests are kept out of history and reports.

**[Download-time benchmark](benchmarks/README.md)** · On nine controlled loopback transfers, mean absolute percentage error was 0.35% at steady speed and 30.41% across all profiles. A rate change after the sample can dominate the error.

## Install

### Windows x64

Install [LinkMeter from Microsoft Store](https://apps.microsoft.com/detail/9NQDPTPWBGDK) for Windows x64. Store updates roll out separately after certification. For the portable version, extract the **entire** [portable ZIP](https://github.com/m-ramadan-sec/LinkMeter/releases/download/v1.6.0/LinkMeter-1.6.0-Windows-x64.zip), then run `LinkMeter.exe`. Keep the adjacent files together. Includes the .NET 10 desktop runtime and `linkmeter-cli.exe`. No installer, elevation or login startup task. This package is unsigned and Windows may warn. Compare `Get-FileHash .\LinkMeter-1.6.0-Windows-x64.zip` in PowerShell with SHA256SUMS before opening. [Windows guide](Windows/README.md).

![Windows dashboard rendered during the automated Windows test](docs/windows.png)

### macOS 13+

The app and optional CLI are universal arm64 and x86_64 binaries.

1. Download the [DMG](https://github.com/m-ramadan-sec/LinkMeter/releases/download/v1.6.0/LinkMeter-1.6.0-macOS.dmg) or [app ZIP](https://github.com/m-ramadan-sec/LinkMeter/releases/download/v1.6.0/LinkMeter-1.6.0-macOS.zip) and the [SHA256SUMS](https://github.com/m-ramadan-sec/LinkMeter/releases/download/v1.6.0/SHA256SUMS) file.
2. Run `shasum -a 256 LinkMeter-1.6.0-macOS.dmg` in the download folder and compare the matching line. Substitute the ZIP filename if applicable.
3. Open the image and drag LinkMeter to Applications, or extract the ZIP and move the app there.

**Signing status** · These builds are ad-hoc signed, without a Developer ID or Apple notarization. Gatekeeper may prevent a downloaded copy from opening. If the checksum differs, stop. Review [Apple’s guidance](https://support.apple.com/en-us/102445) before trusting an unverified build. You can [build from source](#build-from-source) with Xcode. Checksums verify file integrity against the published list.

### Homebrew on Mac

Review the [project cask](https://github.com/m-ramadan-sec/homebrew-tap/blob/main/Casks/linkmeter.rb) before trusting it. Quit and move any existing copy out of Applications to avoid a conflict. The cask installs the same app as the ZIP. Normal macOS security checks still apply.

```sh
brew install --cask m-ramadan-sec/tap/linkmeter
```

### Verify a download

[Code signing policy](SECURITY.md#code-signing-policy)

All four packages and SHA256SUMS for 1.6.0 have [GitHub build attestations](https://github.com/m-ramadan-sec/LinkMeter/actions/runs/53020618278). In the download directory, use a recent GitHub CLI with the appropriate filename.

```sh
gh attestation verify LinkMeter-1.6.0-macOS.dmg --repo m-ramadan-sec/LinkMeter --signer-workflow m-ramadan-sec/LinkMeter/.github/workflows/release.yml --source-digest 082a5eeeb1ad7ac6554fa5ed9521c16154aa6e40
```

Stop if verification fails. This checks the build workflow and source revision. It cannot guarantee safety or provide an Apple or Microsoft publisher signature.

[Latest Mac and Windows checks](https://github.com/m-ramadan-sec/LinkMeter/actions) · [Privacy policy](https://linkmeter.moramadan.com/privacy.html)

## Choose how it opens

The first launch shows the dashboard and icon. Subsequent launches default to the menu bar on macOS or notification area on Windows. In **Settings → On launch**, choose the icon alone, both the window and icon, or **Window only** to remove the icon. The icon needs a running process, but the dashboard is created on demand. Use **Quit** for a full exit. Windows may put the icon under hidden icons. Running LinkMeter again restores access. There is no automatic login launch.

## First test

- Click the menu bar link icon or Windows tray icon, or open the dashboard. Choose **Paste** to extract URLs from the clipboard on demand, type one per line, or drop links into the editor. Use direct HTTP(S) files you have permission to test. Prefer HTTPS.
- Choose **automatic speed** at the first test for a separate connection estimate. LinkMeter supplies the source. Choose manual to avoid any additional transfer. You can switch at any time in Settings between tests.
- Compare mirrors of the *same file*. Choose the mode, check the estimated sample size and start. Stop at any time. Under **Options**, choose **1, 3 or 5 trials** per URL and a manual file size in decimal GB or MB for all rows. Store pages and game launchers with sign-in or DRM usually do not expose a suitable direct link.
- Select a result to inspect timing, file information and the rating. A number after a host identifies the original input line, even when two mirrors share a domain. **Copy link** copies the complete winning URL, including any signed query. Copied results and the CSV/JSON exports omit paths and queries. **Compare** ranks saved measurements across sessions.
- Switch between English and Arabic in Settings. Choose an accent color there for the dashboard and quick panel. Amber is the default. The menu and main window share the same session. Only one batch can run at a time.

| Mode | Body target per trial | Time limit |
|---|---:|---:|
| Quick | 4 MB | 5 s |
| Normal, default | 15 MB | 15 s |
| Accurate | 40 MB | 30 s |

The first limit ends the sample. A small file can finish. For example, three Normal trials on two mirrors target at most about 90 MB in total, plus 10 MB if a new automatic connection sample is due. A final buffer can cross the target, especially if the server ignores Range. Received bytes count body chunks processed by the probe, including cancelled trials in the session total. They exclude headers, TLS, retransmissions and any additional traffic in flight. **The estimate is not a hard data cap.**

### GitHub Actions

[LinkMeter Download Report](https://github.com/m-ramadan-sec/linkmeter-action) checks an exported comparison offline. [View it on GitHub Marketplace](https://github.com/marketplace/actions/linkmeter-download-report). Use it to enforce a minimum speed for the fastest mirror in a test batch. The runner reads saved measurements and makes no requests to the links.

## Connection reference

### Automatic

Approve the first-run prompt or select **Settings → Automatic speed**. On the next valid batch, LinkMeter samples the [OVHcloud bandwidth test file in Roubaix, France](https://lil1-rbx.speedtest.network.ovh.net/files/) before contacting the mirrors. It requests 10 MB, stops at 15 seconds if earlier and refuses automatic redirects. Normal protocol overhead and a final buffer can add traffic. OVHcloud sees the request and your IP. No download link, file name or measurement is sent to the provider.

The choice persists. The sample stays in memory for up to 15 minutes and is reused for the entire batch. A detected network path change on macOS or address change on Windows clears the estimate and can interrupt an in-progress comparison. Detection can miss a network switch. The next test takes a fresh sample. Re-enable Automatic to force a refresh. No downloads occur while idle. A failed automatic sample stops the batch so that a manual value never silently replaces it.

### Other ways to set the reference

- **Manual** starts at 30 Mbps. Enter a positive rate and choose **Use manual** to disable automatic samples. The CLI uses a manual rate and never initiates an automatic transfer.
- **Custom** accepts a direct file you trust in Settings. Approve a separate Normal sample from that source and its redirects. A successful custom sample switches off automatic mode and applies for this session. Samples need at least 500,000 bytes and 0.2 seconds, except that a complete 10 MB automatic sample can finish sooner.
- **Compare on FAST.com** opens [Netflix’s speed test](https://fast.com/) after confirmation. The browser test starts immediately, makes its own network requests and can consume substantial data. Wait for it to finish. Enter the result manually if desired. LinkMeter neither imports its result nor sends it any mirror data.

Utilization equals the test rate divided by the selected reference, multiplied by 100. A 24 Mbps transfer compared with 30 Mbps gives 80%. The reference itself can be limited by the remote host, Wi-Fi, VPN, route or competing traffic. It estimates throughput to one endpoint at one time. **It cannot establish the maximum capacity of your line.** A faster mirror can exceed 100%. Measure again after changing networks.

## Reading the numbers

| Metric | Interpretation |
|---|---|
| Rate | Decimal Mbps from body bytes × 8 ÷ elapsed seconds ÷ 1,000,000, including setup and redirects. Divide by 8 for MB/s and multiply by 125 for KB/s. |
| Median | Middle successful trial rate, or mean of the middle two. An error ends retries for that URL. Check successful and attempted counts. Failures alone get no grade. |
| Graph | Roughly 200 ms intervals, including idle intervals. Hover to inspect. For repeated tests, the trace, stability and timings use the middle successful trial, upper middle for an even count. Peak uses the highest interval or overall average across successful trials. |
| Stability | 100 × max(0, 1 − standard deviation / mean) for at least four intervals with a positive mean. A steady low rate can still score well. |
| Timings | DNS, pre-TLS connection, TLS and request-to-first-response-byte times in ms for the final transaction, when available. Windows uses connection callbacks and first response reads. Proxy negotiation can be included. A dash means unavailable. |
| Full download | Estimated file bits divided by the sampled rate. The manual size overrides the detected total. Conditions can change during a long download. |
| Rating | Excellent ≥90%, Good ≥70%, Average ≥40%, Slow ≥15%, Very slow below 15% of the chosen reference. |
| Possible cap | A hint for a measured reference, at least 4 seconds, under 55% utilization and at least 90% stability. Congestion or routing can produce the same pattern. |

<details>
<summary>Arabic comparison view and keyboard shortcuts</summary>

![Arabic right-to-left view comparing three local measurements](docs/compare-ar.png)

| Shortcut while LinkMeter is active | Action |
|---|---|
| ⌘⇧M | Toggle the menu bar panel |
| ⌘Enter | Start or stop in the test view |
| ⌘. | Stop |
| ⌘K | Clear current test and input |
| ⌘1…5 | Speed test, Compare, History, Settings, About |
| ⌘, | Settings |

</details>

## Privacy and limits

The desktop apps accept up to 32 links and 128 KiB of text per batch. Each URL, including a redirect target, is limited to 16 KiB in the apps and CLIs. Split larger comparisons into smaller batches.

Menu bar or tray mode keeps a process running. No periodic speed tests run in the background. On Mac, the quick panel is built on demand. Reopening within three seconds reuses the editor. Otherwise the app releases the hidden panel. Closing a panel does not cancel a running test. Use **Stop** to end a transfer or **Quit** to exit completely. History is saved at the end of a batch, including cancellation. A forced exit can lose the current batch.

No account, backend or application telemetry. Automatic speed and the external browser test are optional. The app streams samples in memory. The requested hosts and redirects see normal network requests. History stores up to 300 measurements with hostnames locally. Favorites are separate. Private mode prevents new history and favorite entries. Existing history can be cleared. Explicit exports include hosts, never paths, queries or filenames.

Signed URLs work when the server permits a ranged GET with no extra credentials. Tests can consume a single-use link. The app rejects embedded login credentials, HTTPS downgrades, unsupported schemes and redirects beyond eight hops. HTML detection includes MIME and a small prefix check. A 403 can mean denial or expiry. Compressed responses, malformed ranges, login challenges and some dynamic download pages are unsuitable. Review [security and privacy](SECURITY.md) before using sensitive links.

## Local demo

Choose **Use manual** for a fully offline demo. From a checkout with Python 3, run `python3 Scripts/fixture.py 18471`. The fixture listens on IPv4 loopback only. Paste these lines into the app and try Quick mode.

```text
http://127.0.0.1:18471/fast/archive.bin
http://localhost:18471/medium/archive.bin
http://127.0.0.1:18471/slow/archive.bin
```

For a separate local reference, use `http://127.0.0.1:18471/line/reference.bin` in Settings. Try `/ignore`, `/redirect`, `/429` or `/html` on the same fixture to explore failure handling. Stop the server with Control-C. The fixture is independent of the app and excluded from the packages.

### CLI

On Windows use the bundled `linkmeter-cli.exe`. For macOS download the [CLI ZIP](https://github.com/m-ramadan-sec/LinkMeter/releases/download/v1.6.0/LinkMeter-1.6.0-macOS-CLI.zip), or build with Swift. With the fixture still running, run the following in the extracted CLI folder.

```sh
printf '%s\n' http://127.0.0.1:18471/redirect http://127.0.0.1:18471/ignore | ./linkmeter quick 30
```

The CLI reads URLs from standard input and outputs ranked JSON. The optional third argument selects 1, 3 or 5 trials after mode and manual Mbps, e.g. `linkmeter quick 30 3`. The CLI defaults to one trial. Exit codes are 0 for success, 1 on conflicting file evidence or if any test failed and 2 for invalid arguments or input. Keep private links out of shell history. Use a protected input stream for sensitive URLs.

## Build from source

For Windows, use the .NET 10 SDK and Python 3. Run `dotnet build Windows/App` and `dotnet run --project Windows/Tests` from the root. Run the WPF lifecycle suite on Windows with `dotnet run --project Windows/UiTests`. The [package script](Windows/Package.ps1) also launches an extracted build on a clean Windows runner.

For macOS, use a recent Xcode and Python 3 for integration tests. The Mac app uses Apple frameworks without third-party runtime packages.

```sh
git clone --branch v1.6.0 --depth 1 https://github.com/m-ramadan-sec/LinkMeter.git
cd LinkMeter
swift test
# Optional, in a logged-in Mac desktop session
bash Scripts/check-menu.sh
bash Scripts/package.sh
python3 Scripts/smoke.py dist/linkmeter
open dist/LinkMeter.app
```

Alternatively, open `LinkMeter.xcodeproj` and run the LinkMeter scheme. Swift Package Manager builds the core, tests and CLI. Xcode also builds the graphical app.

| Component | Responsibility |
|---|---|
| [Windows](Windows) | WPF dashboard and tray, .NET streaming core, CLI and Windows integration checks |
| [Probe](Sources/LinkMeterCore/Probe.swift) | A serial delegate queue, streaming URLSession callbacks, monotonic timer, authentication policy and cancellation per trial |
| [Measurement](Sources/LinkMeterCore/Measurement.swift) | URL validation, rate calculations, grading, ranking and export records |
| [Model](Sources/LinkMeter/Model.swift) | Main-actor view model, sequential trials, reference state, local history and favorites |
| [Mac app](Sources/LinkMeter) | SwiftUI views, Swift Charts and AppKit status item sharing one model |
| [CLI](Sources/LinkMeterCLI) | Standard input and JSON using the same engine |

Maintained by [Mohamed Ramadan](https://www.moramadan.com/) ([m-ramadan-sec](https://github.com/m-ramadan-sec)) · [MIT](LICENSE) · [Contributing](CONTRIBUTING.md) · [Changelog](CHANGELOG.md) · [Report a security issue](SECURITY.md)
