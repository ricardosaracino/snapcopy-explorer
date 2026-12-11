# Privacy policy preparation

This is a preparation checklist, not a published privacy policy. The service operator must supply and confirm the service-side facts before publication. Set the final public HTTPS URL in `Packaging/StoreConfig.json`.

## Confirmed client behavior

- The app reads only files selected through Explorer or Windows Share. It does not request broad filesystem access.
- Uploads send file contents and original filenames to `https://snapcopy.cc/api/upload/{group}`. A randomly generated group identifier connects the upload to its download page.
- Anyone with the link or QR code can access the shared files. The service API does not require a user account.
- The app retries a failed upload once and reports successful and failed file counts.
- The client stores the upload-consent version in Windows app local settings. **Privacy & sharing** can reset that choice.
- The Windows client does not include advertising or analytics SDKs. Clipboard access occurs when the user selects **Copy link**.
- Closing the app does not delete files already sent to the service. The client does not currently offer a server-side delete action.

## Service facts to confirm before publishing

- Operator/legal name, privacy contact, and support contact.
- Hosting location and the hosting, CDN, security, and logging providers that receive requests or file data.
- Whether IP addresses, request metadata, security logs, backups, or telemetry are retained, and their retention periods.
- The deployed upload-retention setting and what happens during service downtime or a cleanup failure. The service advertises availability for up to one hour; the API source defaults to 60 minutes and runs scheduled cleanup. This is not a verified promise about every retained copy or log.
- How a user requests early deletion or exercises other privacy rights. The API has a delete endpoint, but confirm which supported user-facing controls or support process should be documented.
- Whether uploaded images receive generated thumbnails, how these are protected, and when they are removed.
- How the operator handles link disclosure, abuse reports, consent withdrawal, minors, and policy changes.

Describe actual practices; do not promise end-to-end encryption, immediate deletion, zero logging, a specific hosting jurisdiction, or backup deletion without confirming those facts. The HTTPS transport used by the client does not make files inaccessible to the service operator.

Source references reviewed while preparing this checklist:

- [Windows client](../../App.xaml.cs)
- [API behavior, retention configuration, and deletion](https://github.com/ricardosaracino/snap-copy-api/blob/main/README.md)
- [Service](https://snapcopy.cc/)
- [Microsoft Store privacy requirements](https://learn.microsoft.com/en-us/windows/apps/publish/store-policies#105-personal-information)
