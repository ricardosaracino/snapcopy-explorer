# Windows app audit — 2026-12-11

Audited version: **1.2.1.0**, x64. Reviewed the C# activation/upload/privacy code, XAML, native Explorer command, manifests, build/deployment/validation scripts, dependencies, assets, and repository documentation.

## Issues corrected

- **Transfer screen replacement:** launching the app again could replace the active transfer with instructions. Another Explorer activation could replace its screen and download link. Relaunch now preserves the existing view; a second Explorer selection prompts the user to finish the current transfer first.
- **Unprotected completion callback:** the Done button could let a share-host exception escape. It now uses the guarded error-reporting path, including if the reporting UI has closed.
- **Incomplete submission checks:** version, publisher display name, and privacy URL were not compared with the exact build configuration. The build now verifies all three against the nested MSIX in the upload archive.
- **Missing packaged notices:** added the application license, QRCoder license, and .NET dependency notices to the package and its validation checks.
- **Native argument handling:** added null-output checks to the Explorer title and tooltip methods. Native manifest reading now explicitly uses UTF-8.

The previous clean-rebuild fix remains in place so changing Store identities cannot reuse an earlier upload payload.

## Verification

| Check | Result |
| --- | --- |
| Debug build and local deployment | Passed; deployed 1.2.1.0 |
| Release .NET Native build and Store packaging | Passed; no build warnings or errors |
| Rider inspections of app C# and XAML | No reported problems |
| PowerShell syntax checks | Passed for build, deployment, native build, validation, certification, and packaging tests |
| Retry and activation-error tests | 10 passed |
| Installed Explorer COM command checks | 10 passed |
| Store packaging regression cases | 13 passed, including invalid configurations and deliberately damaged package copies |
| NuGet audit including transitive packages | No advisories reported during the audit |
| Consent and privacy UI | Verified disclosure, policy link and navigation instructions, cancellation, remembered choice, and reset |
| Explorer sharing | Generated files uploaded; copy, Done, progress hiding, and visible completion controls verified |
| Repeated activation | Relaunch and a second Explorer selection preserve the existing result and copied link |
| Windows Share target | Generated file uploaded successfully; completion hides progress |
| Packaged artwork | Icon 44×44, tile 150×150, splash 620×300, Store logo 50×50 |

The layout retains the requested 550×870 effective-pixel content size. Windows adds the title bar and frame; the measured outer window was 566×911 on the test machine.

## Artifact

`bin/Store/Submission/SnapCopy.Package_1.2.1.0_x64.msixupload`

- Identity: `SnapCopy.SnapCopy`
- Publisher: `CN=4DD4191A-4972-42CF-B99D-7190391B892D`
- Publisher display name: `Snap Copy`
- Privacy URL: `https://snapcopy.cc/`, followed by **Privacy Statement** in the site's menu.
- SHA-256: `294156F71553B1A40BBC3939E2F21EBAF5A0687F69499367F25A20D2EEEF6A5F`

## Remaining validation limits

- Windows App Certification Kit was not run: this session is not elevated. Microsoft Store certification and acceptance are pending.
- Interactive tests used the locally registered Debug package. The Release submission package was compiled and structurally checked; a signed Store install, update, uninstall, and Release runtime test remain part of certification.
- Windows 10 and other machines/display configurations were not tested in this session. The native extension supports x64 only.
- Backend operations and the privacy statement's completeness were not independently audited. The configured privacy URL opens the homepage because the statement has no separate URL; Store acceptance of the listing remains subject to review.

This records the checks performed and their limits; it is not a claim that every possible defect or security issue has been ruled out.
