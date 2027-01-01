# Security and privacy

Please use [GitHub private vulnerability reporting](https://github.com/m-ramadan-sec/LinkMeter/security/advisories/new) for vulnerabilities affecting the latest release. Include minimal steps using a loopback server, the affected version and what you observed. Omit personal domains, signed URLs, credentials, request traces and private downloads. No response time is guaranteed.

## Code signing policy

[MoRamadan](https://github.com/m-ramadan-sec) maintains LinkMeter, reviews changes and authorizes releases. The [release workflow](.github/workflows/release.yml) builds from `main` after platform tests. Before publishing, check the version and verify the packages against the checksum manifest and GitHub build attestations. See [Verify a download](README.md#verify-a-download) and the [privacy policy](https://linkmeter.moramadan.com/privacy.html).

- **Windows** — The portable ZIP for v1.6.0 contains unsigned LinkMeter executables. Microsoft Store distributes a separately signed package.
- **macOS** — The v1.6.0 builds use ad hoc signatures and have no Apple Developer ID signature or notarization.

Only LinkMeter executables built from reviewed source are eligible for future publisher signing. Each signing request requires manual approval. Third-party binaries retain their original signatures. No SignPath signature is claimed for these downloads.

## Scope and boundaries

- A test makes real GET requests. Test only trusted resources you may access. A single-use link can be consumed by the first sample. A malicious server can redirect to other HTTP(S) hosts, including local network addresses. Do not automate untrusted input.
- The app accepts plain HTTP for compatibility, which requires an App Transport Security exception. HTTP exposes the request and response in transit. Prefer HTTPS. The app uses system certificate validation and rejects HTTPS-to-HTTP redirects. No browser login or authentication challenge handling is offered.
- Automatic speed requests a fixed HTTPS file from OVHcloud after opt-in. It refuses redirects and transmits no mirror list. The endpoint sees the public client IP and normal request metadata. The remembered choice also applies in Private mode. Choose manual speed to stop this traffic. Opening FAST.com separately shares normal browser data with that site, which may run a substantial test.
- Mirror and custom reference requests go to the selected source and its redirects. Normal DNS, VPN, proxy and operating system behavior still applies. Private mode does not anonymize traffic. The website has no URL form or measurement service.
- Samples are streamed in memory. The Mac code uses an ephemeral session without URL cache, stored credentials or cookies. It does not log raw requests or error text. Clipboard managers, screenshots, debugging tools and OS diagnostics are outside the app's control.
- The interface can show the full input and suggested name until cleared. History and exports include hosts, which may themselves be sensitive. Turn on Private before testing to suppress new history. Clear existing history separately and remove any favorites as needed. Explicit exports still work. Copy link copies the original URL including signed parameters and can expose them to clipboard managers.
- The macOS app is sandboxed with outgoing network access and user-selected file access for export. The separate CLI runs with normal terminal permissions. It reads URLs on standard input. Keep private data out of command arguments and shell history.
- macOS executables are ad-hoc signed and have no Apple notarization or verified publisher identity. SHA-256 detects changed bytes against the published checksums. It cannot establish publisher identity independently. Review and build from source if in doubt.
- The Windows build uses standard user permissions and a cookie-free HttpClient with automatic redirects disabled. It follows a bounded set of validated redirects manually. The portable build is unsigned. Check the complete ZIP against the published SHA-256 before extracting. Settings, favorites and local history are stored under `%LOCALAPPDATA%/LinkMeter`.
