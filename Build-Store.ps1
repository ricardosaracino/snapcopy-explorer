param(
    [string]$ConfigPath = (Join-Path $PSScriptRoot 'Packaging\StoreConfig.json'),
    [switch]$Development,
    [switch]$ValidateOnly
)
$ErrorActionPreference = 'Stop'

if ($Development) {
    # A separate identity prevents a packaging check from replacing the installed app.
    $config = [pscustomobject]@{
        packageName = 'SnapCopy.StorePreview'
        publisher = 'CN=SnapCopy'
        publisherDisplayName = 'Snap Copy Development'
        version = '1.2.1.0'
        privacyPolicyUrl = 'https://snapcopy.cc/'
    }
} else {
    if (!(Test-Path -LiteralPath $ConfigPath)) {
        throw 'Copy Packaging/StoreConfig.example.json to Packaging/StoreConfig.json and fill in the exact Partner Center identity and published privacy-policy URL. Use -Development for a Release packaging check with a test identity.'
    }
    $config = Get-Content -LiteralPath $ConfigPath -Raw -Encoding UTF8 | ConvertFrom-Json
    foreach ($field in @('packageName', 'publisher', 'publisherDisplayName', 'version', 'privacyPolicyUrl')) {
        if ([string]::IsNullOrWhiteSpace($config.$field)) { throw "Store configuration is missing '$field'." }
    }
    if ($config.packageName -in @('SnapCopy.Explorer', 'SnapCopy.StorePreview') -or $config.publisher -eq 'CN=SnapCopy') {
        throw 'The local development identity cannot be submitted. Enter the exact identity assigned by Partner Center.'
    }
    $policy = $null
    if (![uri]::TryCreate($config.privacyPolicyUrl, [UriKind]::Absolute, [ref]$policy) -or $policy.Scheme -ne 'https' -or $policy.Host -match '(^|\.)example\.(com|org|net)$') {
        throw 'privacyPolicyUrl must be the public HTTPS URL of your published policy.'
    }
}
if ($config.packageName -notmatch '^[A-Za-z0-9.-]{3,50}$') { throw 'packageName must be a valid Microsoft package identity name (3-50 letters, digits, dots, or hyphens).' }
if ($config.publisher -notmatch '^CN=.+') { throw 'publisher must contain the complete Publisher value from Partner Center, starting with CN=.' }
$version = $null
if (![version]::TryParse($config.version, [ref]$version) -or $version.Revision -ne 0 -or $version.Major -lt 1 -or $version.Major -gt 65535 -or $version.Minor -gt 65535 -or $version.Build -lt 0 -or $version.Build -gt 65535) {
    throw 'Use a four-part package version such as 1.2.1.0. The Store reserves the final component, which must be 0.'
}
if ($ValidateOnly) {
    Write-Output 'Configuration syntax is valid. Confirm the identity against Partner Center and review the published policy before submission.'
    return
}

$mode = if ($Development) { 'Development' } else { 'Submission' }
$generated = Join-Path $PSScriptRoot "obj\Store\$mode"
[IO.Directory]::CreateDirectory($generated) | Out-Null
foreach ($entry in @(
    @{ Input = 'Package.appxmanifest'; Output = 'App.appxmanifest' },
    @{ Input = 'Packaging\Package.appxmanifest'; Output = 'Package.appxmanifest' }
)) {
    $manifest = [xml](Get-Content -LiteralPath (Join-Path $PSScriptRoot $entry.Input) -Raw -Encoding UTF8)
    $manifest.Package.Identity.SetAttribute('Name', $config.packageName)
    $manifest.Package.Identity.SetAttribute('Publisher', $config.publisher)
    $manifest.Package.Identity.SetAttribute('Version', $config.version)
    $manifest.Package.Properties.PublisherDisplayName = $config.publisherDisplayName
    $manifest.Save((Join-Path $generated $entry.Output))
}
$settingsPath = Join-Path $generated 'AppSettings.json'
[IO.File]::WriteAllText($settingsPath, (@{ privacyPolicyUrl = $config.privacyPolicyUrl } | ConvertTo-Json))

$vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\Installer\vswhere.exe'
$install = & $vswhere -latest -products '*' -requires Microsoft.VisualStudio.ComponentGroup.UWP.BuildTools -property installationPath
if (!$install) { throw 'Install Visual Studio UWP Build Tools and Windows Application Packaging Project tools.' }
$msbuild = Join-Path $install 'MSBuild\Current\Bin\amd64\MSBuild.exe'
$output = Join-Path $PSScriptRoot "bin\Store\$mode"
$buildStarted = Get-Date
# WAP reuses an upload staging directory across identities and configurations.
# Rebuild clears cached manifests and payloads before creating the upload archive.
$arguments = @(
    (Join-Path $PSScriptRoot 'Packaging\SnapCopy.Package.wapproj'), '/restore', '/t:Rebuild', '/p:Configuration=Release', '/p:Platform=x64',
    '/p:AppxPackageSigningEnabled=false', '/p:UapAppxPackageBuildMode=StoreUpload', "/p:AppxPackageDir=$output\",
    "/p:SnapCopyAppManifest=$(Join-Path $generated 'App.appxmanifest')",
    "/p:SnapCopyPackageManifest=$(Join-Path $generated 'Package.appxmanifest')", "/p:SnapCopyAppSettings=$settingsPath", '/v:minimal'
)
& $msbuild @arguments
if ($LASTEXITCODE) { throw "Store packaging failed with exit code $LASTEXITCODE." }
$filter = 'SnapCopy.Package_*.msixupload'
$artifact = Get-ChildItem -LiteralPath $output -Recurse -Filter $filter |
    Where-Object { $_.LastWriteTime -ge $buildStarted.AddSeconds(-2) } |
    Sort-Object LastWriteTime -Descending | Select-Object -First 1
if (!$artifact) { throw "The build did not produce a fresh $filter artifact in $output." }
& (Join-Path $PSScriptRoot 'Test-StorePackage.ps1') -PackagePath $artifact.FullName -ExpectedName $config.packageName -ExpectedPublisher $config.publisher -ExpectedVersion $config.version -ExpectedPublisherDisplayName $config.publisherDisplayName -ExpectedPrivacyPolicyUrl $config.privacyPolicyUrl -Development:$Development
Write-Output ("Built $mode package: " + $artifact.FullName)
Write-Output 'Windows App Certification Kit and Partner Center certification have not been run by this build command.'
