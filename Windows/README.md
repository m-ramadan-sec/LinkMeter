# LinkMeter for Windows

Extract the full ZIP to a writable folder and launch LinkMeter.exe. Keep its supporting files together. The portable x64 package includes the .NET 10 desktop runtime. No installer or administrator privileges are required. This build has no publisher signature. Windows may warn about unknown software. Use a trusted copy and verify its published hash.

Paste direct HTTP(S) URLs you are allowed to use, one per line. Compare mirrors of the same file. Options lets you set trial counts and override the file size in GB or MB. Copy link places the entire winning URL on your clipboard, including its signature if present. No file download is started by that button.

First launch shows the dashboard. Subsequent launches default to the notification area. Left-click the icon to measure a link, or right-click for Settings and Quit. Check hidden icons if needed. To remove the icon choose Settings → On launch → Window only. Opening LinkMeter again while it is running restores the dashboard. No login task is installed.

Ctrl+Enter starts or stops a test. Ctrl+. stops, Ctrl+K clears, Ctrl+1 to Ctrl+5 navigate and Ctrl+Shift+M toggles the quick panel when the tray icon is enabled. In Settings, choose English or Arabic and one of six accent colors. The default is amber. The dashboard and tray panel have black backgrounds. With Windows High Contrast active at launch, they use the system window colors.

Local preferences and the latest 300 domain-level results live in %LOCALAPPDATA%/LinkMeter/settings.json. Private skips new history and favorites. Clear old history separately. On the first test choose automatic speed or manual input. Auto downloads a separate sample from OVHcloud in Roubaix, France. The target is 10 MB or 15 seconds, plus overhead. Automatic samples refuse redirects. It only runs before a test, on first use in a session, after network address changes or after 15 minutes. OVHcloud sees your IP and request metadata. Your links and results stay separate. Settings lets you switch to manual speed or measure a custom file once. Only the choice is saved. Timing and network overhead vary. A sample can finish a small file. Please read the full security notes before testing private URLs.

For console use, pipe one URL per line into linkmeter-cli.exe quick 30. Output is JSON. Keep sensitive URLs out of shell history.

Build from the repository root on Windows using the .NET 10 SDK and Python 3 on PATH. Run dotnet run --project Windows/Tests and dotnet run --project Windows/UiTests. Run Windows/Package.ps1 in PowerShell 7 from a clean checkout on an isolated test account for the packaging and first-launch checks.

Source and security guidance are available at https://github.com/m-ramadan-sec/LinkMeter
