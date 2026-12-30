$ErrorActionPreference = "Stop"
$destination = Join-Path $PWD "dist/LinkMeter"
if (Test-Path $destination) { throw "Use a clean dist/LinkMeter output directory." }
$env:NUGET_PACKAGES = Join-Path $PWD ".work/pack-cache"
foreach ($project in @("Windows/App","Windows/Cli")) {
    dotnet publish $project -c Release -r win-x64 --self-contained true -o $destination
    if ($LASTEXITCODE) { throw "Publish failed" }
}
$cache = $env:NUGET_PACKAGES
Copy-Item "$cache/microsoft.windowsdesktop.app.runtime.win-x64/*/LICENSE" "$destination/WindowsDesktop-LICENSE.txt"
Copy-Item "$cache/microsoft.netcore.app.runtime.win-x64/*/LICENSE.TXT" "$destination/DotNet-LICENSE.txt"
Copy-Item "$cache/microsoft.netcore.app.runtime.win-x64/*/THIRD-PARTY-NOTICES.TXT" $destination
Copy-Item LICENSE "$destination/LinkMeter-LICENSE.txt"
Copy-Item Windows/README.md "$destination/README.txt"
$version = ([xml](Get-Content Windows/Directory.Build.props -Raw)).Project.PropertyGroup.Version
$zip = "dist/LinkMeter-$version-Windows-x64.zip"
[System.IO.Compression.ZipFile]::CreateFromDirectory($destination, $zip, [IO.Compression.CompressionLevel]::Optimal, $true)
$check = Join-Path $PWD "dist/check"
Expand-Archive $zip -DestinationPath $check
python Scripts/smoke.py "$check/LinkMeter/linkmeter-cli.exe"
if ($LASTEXITCODE) { throw "CLI smoke test failed" }
$process = Start-Process "$check/LinkMeter/LinkMeter.exe" -PassThru
try {
    $ready = $process.WaitForInputIdle(15000)
    Start-Sleep -Seconds 2
    $process.Refresh()
    if (!$ready -or $process.HasExited -or !$process.MainWindowHandle) { throw "Dashboard did not open on first launch" }
    Write-Host "Packaged desktop entry point reached its first window."
} finally {
    if (!$process.HasExited) { $process.Kill() }
}
$hash = (Get-FileHash $zip -Algorithm SHA256).Hash.ToLowerInvariant()
"$hash  $(Split-Path $zip -Leaf)`n" | Set-Content dist/windows.sha256 -Encoding ascii -NoNewline
