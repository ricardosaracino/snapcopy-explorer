# Snap Copy for Windows Explorer

Share files from Windows File Explorer to your phone with a QR code.

Snap Copy is a C# Universal Windows Platform (UWP) app that appears in the Windows share dialog. It uploads selected files to Snap Copy and displays a QR code and download link when every file has been confirmed by the server.

## Features

- Share one or more files through the Windows share dialog.
- See the current filename and overall upload percentage.
- Scan a QR code or copy the download link after uploading.
- Retry a failed transfer from the first unconfirmed file in the same upload group.
- Share any file type; folders and duplicate filenames are rejected before uploading.

## Requirements

- Windows 10, build 17763 or later, or Windows 11.
- An internet connection for uploads and downloads.
- To build: Visual Studio 2022 with the UWP C# development tools and Windows SDK **10.0.19041.0**.
- Windows **Developer Mode** enabled for local deployment.

## Build and deploy

1. Clone the repository:

   ```powershell
   git clone https://github.com/ricardosaracino/snapcopy-explorer.git
   cd snapcopy-explorer
   ```

2. Open [SnapCopy.csproj](SnapCopy.csproj) in Visual Studio and restore NuGet packages.
3. Select **Debug**, **x64**, and **Local Machine**.
4. Build the project, then choose **Build > Deploy SnapCopy** to register the app and its share target with Windows.

You can also build from a Visual Studio Developer PowerShell prompt:

```powershell
msbuild .\SnapCopy.csproj /restore /p:Configuration=Debug /p:Platform=x64
```

Building alone does not register the share target. Complete the deployment step before trying to share files. Package signing is disabled in the project; these instructions cover local development deployment.

## Usage

1. Select one or more files in File Explorer.
2. Open the Windows **Share** dialog from the context menu or toolbar, then select **Snap Copy**.
3. Keep the share window open while the files upload.
4. Once the QR code appears, scan it with your phone to open the download page. You can also select and copy the displayed link.
5. Download the files, then choose **Done** to close the share window.

Launching Snap Copy from the Start menu displays usage instructions. Start transfers through the Windows share dialog.

If an upload fails, choose **Retry** in the same window. Files already confirmed by the server are skipped; the failed file is uploaded again from the beginning. Closing the window does not preserve retry progress for a later session.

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

The app requires a successful HTTP response and a JSON receipt with a nonempty `encFilename` for each upload. After all files are confirmed, it uses QRCoder to generate a QR code containing:

```text
https://snapcopy.cc/download/{uuid}
```

The client uses `Microsoft.NETCore.UniversalWindowsPlatform` 6.2.14 and `QRCoder` 1.6.0. The upload and download URLs are defined in [App.xaml.cs](App.xaml.cs); Windows share-target registration is defined in [Package.appxmanifest](Package.appxmanifest).

## Contributing

Issues and pull requests are welcome. Include your Windows version, reproduction steps, and any error message when reporting a problem.

For changes to the share flow, build and deploy the app, then manually check:

1. Share two small files with distinct names, confirm upload progress, scan the QR code, and download both files.
2. Interrupt an upload, restore connectivity, and use **Retry** to finish the transfer.
3. Confirm that folders and duplicate filenames are rejected before uploading.

## Related projects and credits

- [Snap Copy web app](https://github.com/ricardosaracino/snap-copy)
- [Snap Copy API](https://github.com/ricardosaracino/snap-copy-api)

The package icons are derived from [the Snap Copy web app icon](https://github.com/ricardosaracino/snap-copy/blob/main/src/icon.png). Their MIT license is included in [Assets/LICENSE.txt](Assets/LICENSE.txt).

## License

Released under the [MIT License](LICENSE). Copyright (c) 2026 Ricardo Saracino.
