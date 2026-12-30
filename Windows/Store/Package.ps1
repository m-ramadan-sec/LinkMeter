# Run under PowerShell 7 on Windows after Windows/Package.ps1.
[CmdletBinding(DefaultParameterSetName="Submission")]
param(
    [Parameter(Mandatory,ParameterSetName="Fixture")][switch]$TestOnly,
    [Parameter(Mandatory,ParameterSetName="Submission")][ValidatePattern('^[a-zA-Z0-9.-]{3,50}$')][string]$IdentityName,
    [Parameter(Mandatory,ParameterSetName="Submission")][ValidatePattern('^CN=.+')][string]$Publisher,
    [Parameter(Mandatory,ParameterSetName="Submission")][ValidateNotNullOrEmpty()][string]$PublisherDisplayName,
    [Parameter(ParameterSetName="Submission")][ValidateNotNullOrEmpty()][string]$DisplayName = "LinkMeter"
)
$ErrorActionPreference = "Stop"
Set-StrictMode -Version Latest
if (!$IsWindows) { throw "Use the Windows SDK on a Windows x64 machine." }
$root = (Resolve-Path "$PSScriptRoot/../..").Path
$source = "$root/dist/LinkMeter"
$tool = Get-ChildItem "${env:ProgramFiles(x86)}/Windows Kits/10/bin/*/x64/makeappx.exe" |
    Sort-Object { [version]$_.Directory.Parent.Name } -Descending | Select-Object -First 1
if (!$tool) { throw "Install the Windows SDK with MakeAppx." }
[xml]$manifest = Get-Content "$PSScriptRoot/AppxManifest.xml" -Raw
$package = $manifest.Package
$version = ([xml](Get-Content "$root/Windows/Directory.Build.props" -Raw)).Project.PropertyGroup.Version
$package.Identity.Version = "$version.0"
if (!$TestOnly) {
    if ($IdentityName -eq $package.Identity.Name -or $Publisher -eq $package.Identity.Publisher) {
        throw "Use the reserved Partner Center identity."
    }
    $package.Identity.Name = $IdentityName
    $package.Identity.Publisher = $Publisher
    $package.Properties.PublisherDisplayName = $PublisherDisplayName
    $package.Properties.DisplayName = $DisplayName
    $package.Applications.Application.VisualElements.DisplayName = $DisplayName
}
$kind = if ($TestOnly) { "TestOnly" } else { "Store" }
$file = "$root/dist/LinkMeter-$version-$kind-x64.msix"
if (Test-Path $file) { throw "Move the existing MSIX before rebuilding." }
$temp = New-Item -Type Directory -Path "$root/.work/store-$([guid]::NewGuid())"
try {
    $stage = New-Item -Type Directory -Path "$temp/stage"
    $assets = New-Item -Type Directory -Path "$stage/Assets"
    # The Store package exposes the GUI only. Keep runtime notices, omit the portable CLI.
    Copy-Item $source "$stage/App" -Recurse
    Remove-Item "$stage/App/linkmeter-cli.*", "$stage/App/README.txt"
    if (!(Test-Path "$stage/App/LinkMeter.exe")) { throw "Missing GUI" }
    $manifest.Save("$stage/AppxManifest.xml")
    Add-Type -AssemblyName System.Drawing
    $image = [System.Drawing.Image]::FromFile("$root/docs/icon.png")
    try {
        foreach ($entry in @{Small=44;Medium=150;StoreLogo=50}.GetEnumerator()) {
            $icon = [System.Drawing.Bitmap]::new($image, $entry.Value, $entry.Value)
            try { $icon.Save("$assets/$($entry.Key).png", [System.Drawing.Imaging.ImageFormat]::Png) }
            finally { $icon.Dispose() }
        }
    } finally { $image.Dispose() }

    & $tool.FullName pack /d $stage.FullName /p $file /o
    if ($LASTEXITCODE) { throw "MakeAppx pack failed" }
    & $tool.FullName unpack /p $file /d "$temp/unpacked" /o
    if ($LASTEXITCODE) { throw "MakeAppx unpack failed" }
    $checked = ([xml](Get-Content "$temp/unpacked/AppxManifest.xml" -Raw)).Package
    if ($checked.Identity.Name -cne $package.Identity.Name -or $checked.Identity.Publisher -cne $package.Identity.Publisher -or
        $checked.Identity.Version -cne "$version.0" -or $checked.Properties.PublisherDisplayName -cne $package.Properties.PublisherDisplayName -or
        $checked.Applications.Application.VisualElements.DisplayName -cne $package.Properties.DisplayName) {
        throw "Package identity mismatch"
    }
    foreach ($item in (Get-ChildItem "$stage/App" -File -Recurse)) {
        $path = [IO.Path]::GetRelativePath($stage.FullName, $item.FullName)
        if ((Get-FileHash $item.FullName).Hash -ne (Get-FileHash "$temp/unpacked/$path").Hash) { throw "Payload mismatch" }
    }
    if (Test-Path "$temp/unpacked/App/linkmeter-cli.*") { throw "Unexpected command-line client" }
    Write-Host "Verified $kind MSIX identity, version, GUI and payload."
    if (!$TestOnly) { Get-FileHash $file }
} finally {
    Remove-Item $temp.FullName -Recurse -Force
    if ($TestOnly -and (Test-Path $file)) { Remove-Item $file }
}
