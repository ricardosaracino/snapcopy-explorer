# Snap Copy for Windows Explorer

On Windows 10 or 11, select files in File Explorer, right-click, then choose **Share with → Snap Copy**. Keep the share window open during upload. Scan the QR code with your phone to open the existing Snap Copy download page. Choose **Done** to close the share window.

## Build and register on Windows

The share window displays the current filename and the overall upload percentage. Once the server confirms every file, the QR code appears.

1. Install Visual Studio 2022 with the Universal Windows Platform C# development tools and Windows 10 SDK 10.0.19041.0. Enable Windows Developer Mode for local deployment.
2. Open `SnapCopy.csproj`, restore NuGet packages and select **Debug**, **x64**, **Local Machine**.
3. Choose **Build → Deploy SnapCopy**. Windows reads the share-target registration from the deployed package manifest. Launching from Start displays usage instructions.
4. To verify, share two small files together. After scanning, check both filenames and download them on your phone. Use files with distinct names because the API replaces same-name uploads in a group.

Each selection gets a new UUID. Files stream one at a time as multipart field `file` to `https://snapcopy.cc/api/upload/{uuid}`. After every upload returns a receipt, the app displays a QR code containing `https://snapcopy.cc/download/{uuid}`. Retry resumes with the first unconfirmed upload in the same group. Anyone with the link can access the files until they expire.

The package icons are derived from [Snap Copy UI's icon](https://github.com/ricardosaracino/snap-copy/blob/main/src/icon.png). Its license is in Assets/LICENSE.txt. The [API reference](https://github.com/ricardosaracino/snap-copy-api) documents server behavior.

## License

This project uses the [MIT License](LICENSE).
