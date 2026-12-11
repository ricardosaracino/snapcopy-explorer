# Microsoft Store submission

The repository can build an x64 Release package through the Windows Application Packaging Project. Publishing still requires a Partner Center account, an assigned app identity, a published privacy policy, certification, and a completed Store listing. A development packaging check is not a Store submission or approval.

## Packaging layout

- `SnapCopy.csproj` builds the UWP app and native Explorer DLL. Its manifest contains the app's Share and file activation contracts.
- `Packaging/SnapCopy.Package.wapproj` packages the application. `Packaging/Package.appxmanifest` adds the Explorer COM server, context menu, and required `runFullTrust` capability.
- Both manifests target `Windows.Desktop`, Windows 10 build 17763 or newer, on x64. ARM64 and x86 native Explorer extensions are not provided.
- Release builds use optimization and the .NET Native toolchain. Debug runtime dependencies must not appear in a submission package.
- The native command's application identity is compiled from the same generated manifest as the app. It must be rebuilt when the Store identity changes.

Open `SnapCopy.sln` in Visual Studio 2022 and set **SnapCopy.Package** as the startup project. Install UWP C# development tools, MSVC v143 x64/x86 tools, Windows Application Packaging Project tools, and Windows SDK 10.0.19041.0. Native compilation also accepts `SNAPCOPY_VCTOOLS_PATH` pointing to an MSVC tools directory.

## Configure the Store identity

1. Create or use your Windows developer account in Partner Center and reserve the app name.
2. Copy `Packaging/StoreConfig.example.json` to `Packaging/StoreConfig.json`.
3. Enter the exact **Package/Identity/Name**, **Package/Identity/Publisher**, and **Package/Properties/PublisherDisplayName** from Product management → Product identity. These are public identity values, not passwords or signing keys.
4. Choose a version such as `1.2.0.0`. The final version component must be zero for a Store submission.
5. Publish and review the service privacy policy, then enter its HTTPS URL in `privacyPolicyUrl`. Use [the privacy checklist](PRIVACY-CHECKLIST.md) to collect the service details the client repository cannot establish.

The example includes Snap Copy's registered public identity for Store product `9N5R51NHG5RN`, with package family name `SnapCopy.SnapCopy_ew3debd04epa4`. Forks must use their own Partner Center identity. The configured privacy URL is `https://snapcopy.cc/`: choose **Privacy Statement** from the site's menu. The statement currently opens as a dialog without a separate URL; the app includes these navigation instructions beside its privacy link.

The local configuration is ignored by Git. The build writes configured manifests and app settings under `obj/Store`, leaving the development identity in the tracked source manifests unchanged.

Validate the configuration, then build the upload artifact:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\Build-Store.ps1 -ValidateOnly
powershell -NoProfile -ExecutionPolicy Bypass -File .\Build-Store.ps1
```

The `.msixupload` is written under `bin/Store/Submission`. The script rebuilds the packaging project to clear cached upload payloads when switching identities. It rejects blank identity values, known local development identities, a nonzero version revision, and missing or non-HTTPS privacy-policy URLs. Its validation checks syntax and package structure; it does not verify ownership of a Partner Center identity or the content of a privacy policy.

Upload the generated `SnapCopy.Package_<version>_x64.msixupload` from that folder to Partner Center's **Packages** page. `Package.appxmanifest` is source configuration and cannot be uploaded as a package.

To check Release compilation and packaging before the Store identity is available:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\Build-Store.ps1 -Development
```

This exercises the same Store-upload build and writes a test `.msixupload` with the distinct `SnapCopy.StorePreview` identity under `bin/Store/Development`, alongside its MSIX. **Do not upload that test package to Partner Center.** The command builds but does not install it. Use `Run-SnapCopy.ps1` for normal local deployment.

## Privacy and upload choice

Before its first upload, the app explains that it sends the selected files and filenames to `snapcopy.cc`, that anyone with the link or QR code can access them, and that closing the app does not delete uploaded files. **Upload files** remembers the choice locally; **Cancel** sends no files. The privacy-policy link comes from the configured package settings.

**Privacy & sharing** is available from the instructions window and transfer card. **Ask before uploading again** resets the remembered choice for future transfers. It does not cancel an active transfer or delete existing uploads. Increment `ConsentVersion` in `UploadPrivacy.cs` if the disclosure or service data use materially changes.

Local builds with an empty policy URL display the built-in disclosure but no external policy link. Store builds require the published URL. This disclosure does not replace the operator's complete privacy policy.

## Validate and certify

See [the 1.2.1.0 audit record](AUDIT.md) for completed checks, the artifact hash, and remaining certification work.

`Build-Store.ps1` runs `Test-StorePackage.ps1` against the generated artifact. The checks cover identity, x64 architecture, desktop targeting, Release runtime dependencies, UI assets, both share contracts, the Explorer COM registration and DLL, and the packaged policy URL. They do not claim Microsoft certification.

Run the packaging regression checks against the new upload archive:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\tests\StorePackaging.Tests.ps1 -PackagePath .\bin\Store\Submission\SnapCopy.Package_1.2.1.0_x64.msixupload
```

These checks exercise invalid configuration, mismatched version/publisher/privacy settings, missing DLLs and notices, and a manifest whose identity no longer matches its native command. Temporary modified archives stay under `bin/StoreValidation` and are removed after testing.

Run the Windows App Certification Kit in an **elevated, interactive PowerShell**. Use the generated Release `.msix` test package, not the `.msixupload` archive:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\Test-Certification.ps1 -PackagePath 'C:\path\to\SnapCopy.Package_1.2.0.0_x64.msix'
```

Review every result in `bin/Store/certification.xml`, including supported APIs, startup, runtime dependencies, and package assets. Resolve failures before submission. Test a fresh install, update, and uninstall on supported Windows versions; verify both **Share with Snap Copy** and **Share → Snap Copy**, upload consent/cancel/reset, partial failures, QR scanning, and copied links. Use generated test files for screenshots and certification tests.

Microsoft re-signs accepted MSIX/AppX packages. A purchased signing certificate is not required for Store submission. Testing a signed package outside the Store is a separate deployment scenario; the local development script registers an unpacked layout with Developer Mode enabled.

## Partner Center listing

Use [LISTING.md](LISTING.md) as a draft. Supply the published privacy-policy and support URLs, descriptions, current screenshots that meet Partner Center's image-size requirements, category, age-rating answers, markets, pricing, and availability. The README screenshot is a layout reference; create Store listing screenshots with sample files at an accepted resolution.

Under submission options, explain why `runFullTrust` is required. Suggested technical explanation:

> Snap Copy registers a native x64 IExplorerCommand DLL through packaged COM to add “Share with Snap Copy” to File Explorer. Windows hosts the DLL in a COM surrogate. The command passes only user-selected filesystem files to the UWP file-activation contract. Menu construction does not upload or read file contents. Uploading is performed by the UWP app over HTTPS after the user's upload choice. The app does not request administrator elevation or broadFileSystemAccess.

Certification test instructions: select two small files in Explorer, choose **Share with Snap Copy**, review the first-use disclosure, select **Upload files**, wait for the QR code, and open its link on another device. Repeat using Windows Share → Snap Copy. A network connection and the `snapcopy.cc` service are required; no service account is required.

The build commands do not create a Partner Center account, reserve a name, upload a package, or submit the app for publication.

## Microsoft references

- [Create and submit a Store app](https://learn.microsoft.com/en-us/windows/apps/publish/get-started)
- [Windows Application Packaging Project](https://learn.microsoft.com/en-us/windows/msix/desktop/desktop-to-uwp-packaging-dot-net)
- [Package requirements and signing](https://learn.microsoft.com/en-us/windows/apps/publish/publish-your-app/msix/app-package-requirements)
- [Restricted capabilities](https://learn.microsoft.com/en-us/windows/apps/package-and-deploy/app-capability-declarations)
- [Privacy requirements](https://learn.microsoft.com/en-us/windows/apps/publish/store-policies#105-personal-information)
- [Windows App Certification Kit](https://learn.microsoft.com/en-us/windows/uwp/debug-test-perf/windows-app-certification-kit)
