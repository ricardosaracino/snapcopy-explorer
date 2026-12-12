# Snap Copy for Windows Explorer

Share files from Windows File Explorer to your phone with a QR code.

Snap Copy is a C# Universal Windows Platform (UWP) app with a native Explorer menu command. It uploads selected files to Snap Copy and displays a QR code and download link for the successfully uploaded files. The Windows share dialog remains supported.

![Snap Copy showing two uploaded files, the updated scan-to-download message, a QR code, share link, and Privacy & sharing link](docs/images/ready-to-share.png)

## Features

- Right-click one or more files and choose **Share with Snap Copy** directly in the Windows 11 context menu.
- Continue using **Share → Snap Copy** from the Windows share dialog or Explorer toolbar.
- See the current filename and overall upload percentage during transfers.
- Scan a QR code or copy the download link after uploading.
- Automatically retry each failed file once, then continue uploading the remaining files.
- See the uploaded file count and any failure details after the progress bar disappears.
- Share any file type; folders and duplicate filenames are rejected before uploading.
- Review an upload disclosure before the first transfer and reset the remembered choice through **Privacy & sharing**.

## Requirements

- Windows 10, build 17763 or later, or Windows 11, on **x64**.
- An internet connection for uploads and downloads.
- To build: Visual Studio 2022 with the UWP C# development tools, Windows Application Packaging Project tools, **MSVC v143 x64/x86 C++ build tools**, and Windows SDK **10.0.19041.0**.
- Windows 11 provides the modern context menu; Windows 10 uses its classic context menu.
- Windows **Developer Mode** enabled for local development deployment. Store installations do not require it.

## Build and deploy

1. Clone the repository:

   ```powershell
   git clone https://github.com/ricardosaracino/snapcopy-explorer.git
   cd snapcopy-explorer
   ```

2. Open [SnapCopy.sln](SnapCopy.sln) in Visual Studio and restore NuGet packages.
3. Select **Debug**, **x64**, and **Local Machine**.
4. Set **SnapCopy.Package** as the startup project, then build and deploy it to register the app, its Explorer command, and its share target with Windows.

To build and redeploy locally from PowerShell:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\Run-SnapCopy.ps1
```

The script registers the latest build and refreshes Explorer's associations. Changed development builds receive a higher local package revision so Windows refreshes the native command registration. Finish any active uploads before redeploying; deployment closes the running app. `-NoLaunch` skips opening the instructions window, and `-SkipBuild` deploys the most recently generated local package.

You can also build from a Visual Studio Developer PowerShell prompt:

```powershell
msbuild .\Packaging\SnapCopy.Package.wapproj /restore /p:Configuration=Debug /p:Platform=x64
```

Building alone does not register either entry point. Complete the deployment step before trying to share files, then open a fresh context menu. The native DLL is compiled and included automatically by [ShellExtension/Build.ps1](ShellExtension/Build.ps1).

The packaging project owns the native COM registration and `runFullTrust` capability. Package signing is disabled for local registration and Store upload; independently distributed installable MSIX files need their own signing setup.

## Microsoft Store builds

Follow [the Store submission guide](docs/store/SUBMISSION.md) for Partner Center identity configuration, Release packaging, privacy information, capability justification, and certification.

```powershell
# Check Release compilation and packaging using a development-only identity:
powershell -NoProfile -ExecutionPolicy Bypass -File .\Build-Store.ps1 -Development

# After filling in Packaging/StoreConfig.json from the example:
powershell -NoProfile -ExecutionPolicy Bypass -File .\Build-Store.ps1
```

The second command builds and checks a `.msixupload` under `bin/Store/Submission`. It requires your actual Partner Center identity and published privacy-policy URL. It does not publish the app. The development command exercises the same build with a test identity under `bin/Store/Development`; that test artifact must not be submitted to the Store. See [the listing draft](docs/store/LISTING.md) and [privacy-policy preparation checklist](docs/store/PRIVACY-CHECKLIST.md).

## Usage

1. Select one or more files in File Explorer.
2. Right-click and choose **Share with Snap Copy**. Alternatively, open the Windows **Share** dialog from the context menu or toolbar and select **Snap Copy**.
3. On first use, review the upload disclosure and choose **Upload files**, or **Cancel** to send nothing. Keep the share window open while the files upload.
4. Once the QR code appears, scan it with your phone to open the download page, or choose **Copy link**.
5. Download the files, then choose **Done** to close the share window.

Launching Snap Copy from the Start menu displays usage instructions. Both Explorer entry points use the same upload, retry, progress, and QR-code flow.

![Snap Copy launch window with File Explorer sharing instructions and Privacy & sharing at the top right](docs/images/launch-instructions.png)

Launching the app again keeps an existing transfer screen and its link. Finish and close the current Explorer transfer before sharing another selection; the app prompts you if a transfer window is already open.

**Privacy & sharing** shows how files are transferred and lets you choose **Ask before uploading again**. This resets the saved choice for future transfers; it does not delete existing uploads or cancel an active transfer. **Read the privacy policy** opens [snapcopy.cc](https://snapcopy.cc/); choose **Privacy Statement** from the site's menu.

The app requests a **550-pixel-wide** content area in effective pixels and fits the height to each screen's content. Windows adds its title bar and frame and may constrain the size to fit the display. The privacy link stays at the top right on every screen. The progress bar disappears after uploading, and the result remains scrollable when needed.

If an upload fails, Snap Copy retries that file once from the beginning. A second failure appears in the failure details, and the remaining files continue uploading. The final QR code and link include the successfully uploaded files. To try failed files again, select them in File Explorer and start a new share. Closing the window does not preserve progress for a later session.

### File selection and sharing

- Select individual files, not folders. To share a folder, create a ZIP archive first.
- Filenames must be unique within a selection, including when compared without regard to letter case.
- Files are uploaded to `snapcopy.cc`. Treat the download link and QR code as access to the shared files, and share them only with intended recipients.

## How it works

Each share operation creates a new UUID and uploads files sequentially as multipart form data:

```text
POST https://snapcopy.cc/api/upload/{uuid}
Multipart field: file
```

The app requires a successful HTTP response and a JSON receipt with a nonempty `encFilename` to count a file as uploaded. Once all files have been attempted, it uses QRCoder to generate a QR code if at least one upload succeeded:

```text
https://snapcopy.cc/download/{uuid}
```

The client uses `Microsoft.NETCore.UniversalWindowsPlatform` 6.2.14 and `QRCoder` 1.6.0. The upload and download URLs are defined in [App.xaml.cs](App.xaml.cs); UWP activation contracts are defined in [Package.appxmanifest](Package.appxmanifest), and Explorer registration is owned by [Packaging/Package.appxmanifest](Packaging/Package.appxmanifest).

[ShellExtension/ShareCommand.cpp](ShellExtension/ShareCommand.cpp) implements `IExplorerCommand` in a native C++ DLL hosted by Windows' COM surrogate. It passes the selected shell items to the UWP file activation contract so Windows grants access to those files. A reserved `.snapcopy` association enables that contract without changing associations for common file types. The native command hides itself for folders or mixed file/folder selections. Its menu-state checks inspect shell attributes without opening files or contacting the upload service.

The application UI lives in [ShareView.xaml](ShareView.xaml), activation and transfer handling in [App.xaml.cs](App.xaml.cs), and the two-attempt retry policy in [UploadRetry.cs](UploadRetry.cs). Activation handlers catch failures from setup and awaited uploads; [ActivationError.cs](ActivationError.cs) reports them through the share host or app window, including when either has already closed. Console test projects under `tests/` are separate from the packaged app.

## Contributing

Issues and pull requests are welcome. Include your Windows version, reproduction steps, and any error message when reporting a problem.

For changes to the share flow, build and deploy the app, then manually check:

1. Share two small files with distinct names through each entry point, confirm upload progress, scan the QR code, and download both files.
2. Interrupt an upload and confirm it is retried once. If both attempts fail, confirm the failed count increases and the remaining files are attempted.
3. Confirm that folders and duplicate filenames are rejected before uploading.
4. Check **Copy link**, **Done**, and the layout in a narrow window. The progress bar should disappear after completion. When all uploads fail, no QR code or share link should appear.
5. Reset the upload choice through **Privacy & sharing**, start a new transfer, and confirm that **Cancel** sends no files. Repeat and accept the disclosure to confirm uploading resumes normally.
6. Launch the app again while a transfer is open and confirm its screen remains visible. Share a second selection before closing the first and confirm the existing transfer and link are preserved.

Run the retry and activation error-handling checks with the .NET 9 SDK:

```powershell
dotnet run --project tests/UploadRetry.Tests
dotnet run --project tests/ActivationError.Tests
```

After deploying, use the .NET 9 SDK to check the installed native command's title, icon, selection rules, and COM activation:

```powershell
dotnet run --project tests/ShellExtension.Tests
```

Add `-- --invoke` to additionally upload two generated sample files through the installed command. This optional integration check contacts `snapcopy.cc` and retains its temporary sample folder until you remove it after the upload finishes.

These test commands do not upload files unless `--invoke` is supplied. The app itself has no preview or simulated-upload launch modes; use the real share flow for layout checks.

## Related projects and credits

- [Snap Copy web app](https://github.com/ricardosaracino/snap-copy)
- [Snap Copy API](https://github.com/ricardosaracino/snap-copy-api)

The package icons are derived from [the Snap Copy web app icon](https://github.com/ricardosaracino/snap-copy/blob/main/src/icon.png). Their MIT license is included in [Assets/LICENSE.txt](Assets/LICENSE.txt).

Packaged dependency notices are included in [Licenses/QRCoder.txt](Licenses/QRCoder.txt), [Licenses/DotNet.txt](Licenses/DotNet.txt), and [Licenses/DotNet-ThirdParty.txt](Licenses/DotNet-ThirdParty.txt). The QRCoder notice comes from the 1.6.0 source commit recorded in its NuGet package; the .NET notices are shipped with the System.Drawing.Common dependency.

## License

Released under the [MIT License](LICENSE). Copyright (c) 2026 Ricardo Saracino.
