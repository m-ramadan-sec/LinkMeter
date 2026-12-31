# Changelog

## 1.6.0 — 2026-12-31

- Compare size and SHA-256 evidence before recommending a mirror.
- Start new desktop preferences with three Quick trials and show between-trial stability. Support 1, 3 or 5 trials in the CLI.
- Publish a reproducible [download-time benchmark](benchmarks/README.md) and link to the Microsoft Store listing.

## [1.5.1](https://github.com/m-ramadan-sec/LinkMeter/releases/tag/v1.5.1) — 2026-12-30

- Generate the Windows and macOS downloads on GitHub-hosted runners. Attest the packages and checksum list together after tests pass.
- Add a project-maintained Homebrew cask and bilingual privacy information.

## [1.5.0](https://github.com/m-ramadan-sec/LinkMeter/releases/tag/v1.5.0) — 2026-12-30

- Use a black background with an amber link icon. Choose one of six accent colors in Settings for both the dashboard and quick panel.
- Omit debug maps from Mac distribution builds and check the packaged executables for local build paths.
- On macOS, toggle on mouse-down and avoid reopening on the same dismissal event. Reuse the hidden panel for three seconds, then release it. Add a desktop regression check for repeated toggles and cleanup.

## [1.4.1](https://github.com/m-ramadan-sec/LinkMeter/releases/tag/v1.4.1) — 2026-12-29

- Use a shared link and speedometer icon for the Mac app, quick panel, Windows app and tray. The macOS menu bar uses a monochrome variant.

## [1.4.0](https://github.com/m-ramadan-sec/LinkMeter/releases/tag/v1.4.0) — 2026-12-29

- Create the macOS quick panel when opened and release it when closed. Keep the current test in the session.
- Reuse parsed lines and write history once per batch. Skip unchanged Windows launch settings.
- Reject desktop batches over 32 links or 128 KiB of text. Reject individual URLs over 16 KiB, including redirects, in both apps and CLIs.

## [1.3.0](https://github.com/m-ramadan-sec/LinkMeter/releases/tag/v1.3.0) — 2026-12-29

- Set a compact 900 × 660 dashboard on macOS and Windows and reduce quick panel padding.
- Start with the link editor, collapse it after success and offer Edit links and New test alongside the result.
- Keep fractional seconds on the macOS chart. Check compact settings and editing on Windows.

## [1.2.0](https://github.com/m-ramadan-sec/LinkMeter/releases/tag/v1.2.0) — 2026-12-29

- Offer automatic connection estimates before the first test on macOS and Windows. Remember the user’s choice and refresh stale estimates on demand.
- Use an independent 10 MB sample from OVHcloud and refuse redirects for this request. Keep custom and manual sources available.
- Add an optional FAST.com browser comparison with a data-use warning.
- Test reuse, cancellation, detected network changes, failed calibration and manual override against local fixtures on both platforms.

## [1.1.0](https://github.com/m-ramadan-sec/LinkMeter/releases/tag/v1.1.0) — 2026-12-29

- Add a portable Windows x64 desktop app and CLI, with bilingual UI and a notification area panel.
- Default to the menu bar or tray after the first launch. Offer window-only and combined modes.
- Simplify the dashboard, move tuning controls under Options and introduce a custom LM icon.
- Estimate durations in GB or MB and copy the fastest original link from the current batch.
- Exercise Windows UI, packaging and the extracted binaries in CI.

## [1.0.0](https://github.com/m-ramadan-sec/LinkMeter/releases/tag/v1.0.0) — 2026-12-29

First public release for macOS 13 and later.

- Sample one or more direct HTTP(S) downloads in sequence with byte and time limits.
- Compare medians, inspect the live speed trace, and estimate full download times.
- Choose a manual reference or approve a separate, session-only measurement to a trusted file.
- Start, stop and review a test from the menu bar or SwiftUI dashboard in English or Arabic.
- Save domain-level history and favorites locally, skip new entries in Private mode, and export CSV or JSON.
- Run standalone tests from standard input with the universal macOS CLI.

The app and CLI are ad-hoc signed. This release is not notarized.
