param(
    [Parameter(Mandatory = $true)][string]$PackagePath,
    [string]$ConfigPath
)
$ErrorActionPreference = 'Stop'
$repo = Split-Path $PSScriptRoot -Parent
if (!$ConfigPath) { $ConfigPath = Join-Path $repo 'Packaging\StoreConfig.json' }
$config = Get-Content -LiteralPath $ConfigPath -Raw -Encoding UTF8 | ConvertFrom-Json
$package = (Resolve-Path -LiteralPath $PackagePath).Path
$check = Join-Path $repo 'Test-StorePackage.ps1'
$build = Join-Path $repo 'Build-Store.ps1'
$expected = @{
    ExpectedName = $config.packageName
    ExpectedPublisher = $config.publisher
    ExpectedVersion = $config.version
    ExpectedPublisherDisplayName = $config.publisherDisplayName
    ExpectedPrivacyPolicyUrl = $config.privacyPolicyUrl
}
function Must-Fail([scriptblock]$action, [string]$errorPattern, [string]$description) {
    $rejected = $false
    try { & $action | Out-Null } catch {
        if ($_.Exception.Message -notmatch $errorPattern) { throw }
        $rejected = $true
    }
    if (!$rejected) { throw "Validation accepted $description" }
    Write-Output "PASS: Rejects $description"
}

# Exercise the real archive checker before testing intentionally damaged copies.
& $check -PackagePath $package @expected | Out-Null
Write-Output 'PASS: Submission archive matches the complete configuration.'
$testDirectory = Join-Path $repo ('bin\StoreValidation\' + [guid]::NewGuid().ToString('N'))
[IO.Directory]::CreateDirectory($testDirectory) | Out-Null
$testConfigPath = Join-Path $testDirectory 'config.json'
$original = Join-Path $testDirectory 'original.msix'
$changed = Join-Path $testDirectory 'changed.msix'
Add-Type -AssemblyName System.IO.Compression.FileSystem
try {
    $outer = [IO.Compression.ZipFile]::OpenRead($package)
    try {
        $entry = @($outer.Entries | Where-Object { $_.FullName -match '\.msix$' })
        if ($entry.Count -ne 1) { throw 'Pass the generated .msixupload archive.' }
        [IO.Compression.ZipFileExtensions]::ExtractToFile($entry[0], $original)
    } finally { $outer.Dispose() }

    foreach ($case in @(
        @{ Field = 'version'; Value = '1.2.1.1'; Error = 'final component'; Description = 'a nonzero Store revision' },
        @{ Field = 'privacyPolicyUrl'; Value = ''; Error = 'missing'; Description = 'a missing privacy URL' },
        @{ Field = 'privacyPolicyUrl'; Value = 'http://snapcopy.cc/'; Error = 'HTTPS'; Description = 'an HTTP privacy URL' },
        @{ Field = 'privacyPolicyUrl'; Value = 'https://example.com/privacy'; Error = 'HTTPS'; Description = 'a placeholder privacy URL' },
        @{ Field = 'packageName'; Value = 'SnapCopy.Explorer'; Error = 'local development identity'; Description = 'a local development identity' }
    )) {
        $invalid = $config | ConvertTo-Json | ConvertFrom-Json
        $invalid.($case.Field) = $case.Value
        $invalid | ConvertTo-Json | Set-Content -LiteralPath $testConfigPath -Encoding UTF8
        Must-Fail { & $build -ConfigPath $testConfigPath -ValidateOnly } $case.Error $case.Description
    }

    foreach ($case in @(
        @{ Field = 'ExpectedName'; Value = 'Wrong.Identity'; Error = 'Package identity'; Description = 'an unexpected package identity' },
        @{ Field = 'ExpectedVersion'; Value = '99.0.0.0'; Error = 'Package version'; Description = 'a stale package version' },
        @{ Field = 'ExpectedPublisherDisplayName'; Value = 'Wrong publisher'; Error = 'Publisher display name'; Description = 'a stale publisher display name' },
        @{ Field = 'ExpectedPrivacyPolicyUrl'; Value = 'https://snapcopy.cc/different-policy'; Error = 'Privacy URL'; Description = 'a stale privacy URL' }
    )) {
        $wrong = $expected.Clone()
        $wrong[$case.Field] = $case.Value
        Must-Fail { & $check -PackagePath $original @wrong } $case.Error $case.Description
    }

    foreach ($case in @(
        @{ Path = 'ShellExtension/SnapCopy.ShellExtension.dll'; Error = 'DLL'; Description = 'a missing Explorer DLL' },
        @{ Path = 'Licenses/QRCoder.txt'; Error = 'License notice'; Description = 'a missing dependency license' }
    )) {
        Copy-Item -LiteralPath $original -Destination $changed -Force
        $archive = [IO.Compression.ZipFile]::Open($changed, [IO.Compression.ZipArchiveMode]::Update)
        try { $archive.GetEntry($case.Path).Delete() } finally { $archive.Dispose() }
        Must-Fail { & $check -PackagePath $changed @expected } $case.Error $case.Description
    }

    Copy-Item -LiteralPath $original -Destination $changed -Force
    $archive = [IO.Compression.ZipFile]::Open($changed, [IO.Compression.ZipArchiveMode]::Update)
    try {
        $entry = $archive.GetEntry('AppxManifest.xml')
        $reader = [IO.StreamReader]::new($entry.Open())
        try { $manifest = [xml]$reader.ReadToEnd() } finally { $reader.Dispose() }
        $manifest.Package.Identity.Name = 'Changed.PackageIdentity'
        $entry.Delete()
        $writer = [IO.StreamWriter]::new($archive.CreateEntry('AppxManifest.xml').Open())
        try { $manifest.Save($writer) } finally { $writer.Dispose() }
    } finally { $archive.Dispose() }
    $wrong = $expected.Clone()
    $wrong.ExpectedName = 'Changed.PackageIdentity'
    Must-Fail { & $check -PackagePath $changed @wrong } 'Native command' 'an Explorer DLL built for another identity'
} finally {
    # Remove only this test's known files, never recursively delete a computed directory.
    foreach ($file in @($original, $changed, $testConfigPath)) {
        if (Test-Path -LiteralPath $file) { Remove-Item -LiteralPath $file }
    }
    Remove-Item -LiteralPath $testDirectory
}
