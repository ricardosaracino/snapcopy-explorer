param(
    [Parameter(Mandatory = $true)][string]$PackagePath,
    [Parameter(Mandatory = $true)][string]$ExpectedName,
    [Parameter(Mandatory = $true)][string]$ExpectedPublisher,
    [string]$ExpectedVersion,
    [string]$ExpectedPublisherDisplayName,
    [string]$ExpectedPrivacyPolicyUrl,
    [switch]$Development
)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.IO.Compression.FileSystem
function Assert-Package([bool]$condition, [string]$message) {
    if (!$condition) { throw "Package check failed: $message" }
    Write-Output "PASS: $message"
}
function Read-ZipText($archive, [string]$path) {
    $entry = $archive.GetEntry($path)
    if (!$entry) { throw "Missing package file: $path" }
    $reader = [IO.StreamReader]::new($entry.Open())
    try { return $reader.ReadToEnd() } finally { $reader.Dispose() }
}
$outer = [IO.Compression.ZipFile]::OpenRead([IO.Path]::GetFullPath($PackagePath))
$archive = $outer
$memory = $null
try {
    if ([IO.Path]::GetExtension($PackagePath) -eq '.msixupload') {
        $packages = @($outer.Entries | Where-Object { $_.FullName -match '\.msix$' })
        if ($packages.Count -ne 1) { throw 'Expected one x64 MSIX in the upload archive.' }
        $memory = [IO.MemoryStream]::new()
        $stream = $packages[0].Open()
        try { $stream.CopyTo($memory) } finally { $stream.Dispose() }
        $memory.Position = 0
        $archive = [IO.Compression.ZipArchive]::new($memory, [IO.Compression.ZipArchiveMode]::Read, $true)
    }
    $manifest = [xml](Read-ZipText $archive 'AppxManifest.xml')
    $namespaces = [Xml.XmlNamespaceManager]::new($manifest.NameTable)
    $namespaces.AddNamespace('f', 'http://schemas.microsoft.com/appx/manifest/foundation/windows10')
    $namespaces.AddNamespace('uap', 'http://schemas.microsoft.com/appx/manifest/uap/windows10')
    $namespaces.AddNamespace('com', 'http://schemas.microsoft.com/appx/manifest/com/windows10')
    $namespaces.AddNamespace('d5', 'http://schemas.microsoft.com/appx/manifest/desktop/windows10/5')
    $namespaces.AddNamespace('rescap', 'http://schemas.microsoft.com/appx/manifest/foundation/windows10/restrictedcapabilities')
    Assert-Package ($manifest.Package.Identity.Name -ceq $ExpectedName -and $manifest.Package.Identity.Publisher -ceq $ExpectedPublisher) 'Package identity matches the requested identity.'
    if ($ExpectedVersion) {
        Assert-Package ($manifest.Package.Identity.Version -ceq $ExpectedVersion) 'Package version matches the requested version.'
    }
    if ($ExpectedPublisherDisplayName) {
        Assert-Package ($manifest.Package.Properties.PublisherDisplayName -ceq $ExpectedPublisherDisplayName) 'Publisher display name matches the configuration.'
    }
    Assert-Package ($manifest.Package.Identity.ProcessorArchitecture -eq 'x64') 'Package architecture is x64.'
    Assert-Package (([version]$manifest.Package.Identity.Version).Revision -eq 0) 'Package version uses the Store-reserved zero revision.'
    Assert-Package ($manifest.Package.Dependencies.TargetDeviceFamily.Name -eq 'Windows.Desktop') 'Package targets Windows desktop devices.'
    $dependencies = @($manifest.Package.Dependencies.PackageDependency | ForEach-Object { $_.Name })
    Assert-Package (!($dependencies | Where-Object { $_ -match '\.Debug|Microsoft.NET.CoreRuntime|Microsoft.NET.CoreFramework' })) 'Release package has no Debug or managed development runtime dependencies.'
    Assert-Package ($manifest.Package.Applications.Application.EntryPoint -eq 'SnapCopy.App') 'The UWP app remains the entry point.'
    Assert-Package ($manifest.Package.Applications.Application.Id -ceq 'App') 'Application ID matches the Explorer activation target.'
    Assert-Package ($null -ne $manifest.SelectSingleNode('//uap:Extension[@Category="windows.shareTarget"]', $namespaces)) 'Windows Share registration is present.'
    Assert-Package ($null -ne $manifest.SelectSingleNode('//uap:Extension[@Category="windows.fileTypeAssociation"]', $namespaces)) 'Brokered file activation is registered.'
    Assert-Package ($null -ne $manifest.SelectSingleNode('//rescap:Capability[@Name="runFullTrust"]', $namespaces)) 'Native Explorer COM capability is declared.'
    $command = $manifest.SelectSingleNode('//d5:Verb[@Id="ShareWithSnapCopy"]', $namespaces)
    $server = $manifest.SelectSingleNode('//com:Class', $namespaces)
    Assert-Package ($null -ne $command -and $null -ne $server -and $command.Clsid -eq $server.Id) 'Explorer menu and COM class identifiers match.'
    Assert-Package ($null -ne $archive.GetEntry($server.Path.Replace('\', '/'))) 'Native Explorer DLL is included at its registered path.'
    $nativeStream = $archive.GetEntry($server.Path.Replace('\', '/')).Open()
    $nativeBytes = [IO.MemoryStream]::new()
    try {
        $nativeStream.CopyTo($nativeBytes)
        $nativeStrings = [Text.Encoding]::Unicode.GetString($nativeBytes.ToArray())
        Assert-Package ($nativeStrings.Contains($ExpectedName) -and $nativeStrings.Contains($ExpectedPublisher)) 'Native command is compiled for the same package identity.'
    } finally { $nativeStream.Dispose(); $nativeBytes.Dispose() }
    Assert-Package ($null -ne $archive.GetEntry($manifest.Package.Applications.Application.Executable.Replace('\', '/'))) 'App executable is present.'
    # Release .NET Native packaging merges the XAML resources into resources.pri.
    Assert-Package ($null -ne $archive.GetEntry('resources.pri') -and $archive.GetEntry('resources.pri').Length -gt 0) 'Compiled UI resources are present.'
    foreach ($notice in @('LICENSE', 'Assets/LICENSE.txt', 'Licenses/QRCoder.txt', 'Licenses/DotNet.txt', 'Licenses/DotNet-ThirdParty.txt')) {
        Assert-Package ($null -ne $archive.GetEntry($notice)) "License notice is included: $notice"
    }
    $settings = Read-ZipText $archive 'AppSettings.json' | ConvertFrom-Json
    if ($ExpectedPrivacyPolicyUrl) {
        Assert-Package ($settings.privacyPolicyUrl -ceq $ExpectedPrivacyPolicyUrl) 'Privacy URL matches the configuration.'
    }
    if (!$Development) {
        $policy = $null
        Assert-Package ([uri]::TryCreate($settings.privacyPolicyUrl, [UriKind]::Absolute, [ref]$policy) -and $policy.Scheme -eq 'https') 'Published privacy-policy URL is included.'
        Assert-Package ($ExpectedName -notin @('SnapCopy.Explorer', 'SnapCopy.StorePreview') -and $ExpectedPublisher -ne 'CN=SnapCopy') 'Package does not use the local development identity.'
    }
    Write-Output 'Package structure checks passed. These checks do not replace Windows App Certification Kit or Store review.'
} finally {
    if ($archive -ne $outer) { $archive.Dispose() }
    if ($memory) { $memory.Dispose() }
    $outer.Dispose()
}
