# Windows Store packaging

LinkMeter uses WPF, the taskbar notification area, local preferences and user-selected exports. The MSIX declares `runFullTrust` for the desktop process. It does not request elevation, install services, register protocols or add a startup task. It includes the x64 .NET desktop runtime and its notices. The command-line client is available separately in the portable release.

## Validation

On an isolated Windows x64 test account with PowerShell 7, the Windows 10 or 11 SDK, .NET 10 and Python 3, start with a clean checkout. Run these commands from the project root.

```powershell
./Windows/Package.ps1
./Windows/Store/Package.ps1 -TestOnly
```

The first command exercises the portable client and launches the extracted dashboard. The second creates a temporary package with a test identity, unpacks it with MakeAppx, compares the manifest and file hashes, then deletes the fixture. These checks do not cover Store certification or installed behavior.

## Store submission

Reserve the app name and use the exact values in Partner Center under Product identity. Keep account data out of the repository. After the portable packaging step above run the following locally, replacing the prompts with the registered values when asked.

```powershell
./Windows/Store/Package.ps1 -IdentityName (Read-Host 'Package/Identity/Name') `
  -Publisher (Read-Host 'Package/Identity/Publisher') `
  -PublisherDisplayName (Read-Host 'Package/Properties/PublisherDisplayName') `
  -DisplayName (Read-Host 'Reserved name')
```

Submit the resulting `dist/*-Store-x64.msix` through the MSIX route. Its last version component is zero for Store use. Never offer an unsigned MSIX as a direct download. Validate the signed Store build on a clean machine, including launch, tray, automatic sample consent, clipboard, English and Arabic, exports and uninstall. Check the listing, permissions and privacy policy before submission.

For a tagged release, the manual Store package workflow accepts the three public package identity fields above. The display name defaults to LinkMeter. Never enter credentials. The workflow checks the release ZIP against its GitHub attestation and tagged commit before repackaging. It produces a short-lived artifact for Partner Center and native WPF screenshots using loopback data. Submission and certification are separate.
