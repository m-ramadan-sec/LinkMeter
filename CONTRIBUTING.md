# Contributing to LinkMeter

Reproduce a bug with the loopback fixture if possible. Include the operating system version, architecture, mode, number of trials, HTTP status, Range behavior and expected result. Redact hostnames and filenames too. Never include a signed URL or a screen recording of real downloads. See [SECURITY.md](SECURITY.md) for confidential reports.

## Windows changes

Use the [.NET and Windows test instructions](Windows/README.md). Check the dashboard and tray in both languages. Exercise the packaged entry point only on an isolated test account. Keep the fixture tests independent of public services.

## macOS changes

1. Open `LinkMeter.xcodeproj` with a recent Xcode. The app targets macOS 13. The Swift package builds the core and CLI separately. Install Python 3 for local fixtures.
2. Use a focused branch. Add a test for the behavior. If you add a core file, include it in the app, command and test targets in Xcode.
3. Keep network state on the probe's serial queue. Include units and missing-value behavior for any new metric. Add both English and Arabic strings to the UI.
4. Run the checks below on macOS. Report the hardware, results and anything you could not test.

```sh
swift test
mkdir -p .work
swiftc -swift-version 5 -target "$(uname -m)-apple-macos13.0" -parse-as-library Sources/LinkMeterCore/*.swift Sources/LinkMeter/Model.swift Sources/LinkMeter/Meter.swift Scripts/Calibration.swift -o .work/LinkMeterCalibrationChecks
.work/LinkMeterCalibrationChecks
xcrun swift-format lint --strict -r Sources Tests Scripts/Icon.swift Scripts/Calibration.swift Package.swift
xcodebuild -project LinkMeter.xcodeproj -scheme LinkMeter -destination 'platform=macOS' test
bash Scripts/package.sh
python3 Scripts/smoke.py dist/linkmeter
```

For UI changes, exercise both the status item and main window. Try cancellation, private mode, a failed URL and a narrow window. Use controlled links and check the estimated data before a run. Do not put network downloads from third parties in tests.

## Packaging

The icon artwork is drawn by `swift Scripts/Icon.swift`. Run `iconutil -c icns Assets/LinkMeter.iconset` to refresh the bundled icon. For releases, start with a clean checkout. Check the sandbox entitlements, verify the DMG, open the extracted app, run the CLI smoke test, then verify SHA-256 against a fresh download. Packaging uses local ad-hoc signing.

Keep new code compatible with the [MIT license](LICENSE). Explain any proposed dependency and include its license and attribution requirements in the pull request.
