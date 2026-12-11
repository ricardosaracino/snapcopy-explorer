param([switch]$SkipBuild, [switch]$NoLaunch)
$ErrorActionPreference = 'Stop'
$vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\Installer\vswhere.exe'
$install = & $vswhere -latest -products '*' -requires Microsoft.VisualStudio.ComponentGroup.UWP.BuildTools -property installationPath
if (!$install) { throw 'Install Visual Studio UWP Build Tools to run SnapCopy.' }

$project = Join-Path $PSScriptRoot 'Packaging\SnapCopy.Package.wapproj'
$msbuild = Join-Path $install 'MSBuild\Current\Bin\amd64\MSBuild.exe'
$packageDir = Join-Path $PSScriptRoot 'bin\x64\Debug\PackagedLocal'
if (!$SkipBuild) {
    & $msbuild $project /restore /p:Configuration=Debug /p:Platform=x64 "/p:AppxPackageDir=$packageDir\" /v:minimal
    if ($LASTEXITCODE) { exit $LASTEXITCODE }
}

$msix = Get-ChildItem $packageDir -Recurse -Filter '*.msix' | Sort-Object LastWriteTime -Descending | Select-Object -First 1
if (!$msix) { throw "No Debug MSIX found in $packageDir" }
$layout = Join-Path $packageDir (Get-FileHash $msix.FullName).Hash
$package = Get-AppxPackage -Name SnapCopy.Explorer
if (!$package -or $package.InstallLocation -ne $layout) {
    $sdk = Join-Path ${env:ProgramFiles(x86)} 'Windows Kits\10\bin\10.0.19041.0\x64'
    & (Join-Path $sdk 'makeappx.exe') unpack /p $msix.FullName /d $layout /o
    if ($LASTEXITCODE) { exit $LASTEXITCODE }
    $dependencies = Join-Path $msix.DirectoryName 'Dependencies\x64'
    $manifest = [xml](Get-Content (Join-Path $layout 'AppxManifest.xml') -Raw)
    foreach ($dependency in $manifest.Package.Dependencies.PackageDependency | Sort-Object Name -Descending) {
        $installed = Get-AppxPackage $dependency.Name | Where-Object {
            $_.Architecture -eq 'X64' -and $_.Version -ge [version]$dependency.MinVersion
        }
        if (!$installed) {
            $name = $dependency.Name.Replace('Microsoft.VCLibs.140.00.Debug', 'Microsoft.VCLibs.x64.Debug.14.00')
            Add-AppxPackage -Path (Join-Path $dependencies "$name.appx")
        }
    }
    # Development registrations with the same version can retain the previous layout.
    # Give changed builds a higher local revision so COM and menu registrations are refreshed too.
    if ($package -and [version]$package.Version -ge [version]$manifest.Package.Identity.Version) {
        $installedVersion = [version]$package.Version
        if ($installedVersion.Revision -ge 65535) { throw 'Increment the package version before deploying another development revision.' }
        $manifest.Package.Identity.Version = [version]::new($installedVersion.Major, $installedVersion.Minor, $installedVersion.Build, $installedVersion.Revision + 1).ToString()
        $manifest.Save((Join-Path $layout 'AppxManifest.xml'))
    }
    Add-AppxPackage -Register (Join-Path $layout 'AppxManifest.xml') -ForceApplicationShutdown
}

$package = Get-AppxPackage -Name SnapCopy.Explorer
if (!$package) { throw 'Windows did not register SnapCopy.Explorer.' }
if ($package.InstallLocation -ne $layout) { throw 'Windows did not register the latest build location.' }
Add-Type -TypeDefinition 'using System; using System.Runtime.InteropServices; public static class SnapCopyShellRefresh { [DllImport("shell32.dll")] public static extern void SHChangeNotify(uint change, uint flags, IntPtr item1, IntPtr item2); }'
[SnapCopyShellRefresh]::SHChangeNotify(0x08000000, 0, [IntPtr]::Zero, [IntPtr]::Zero)
Write-Output "Deployed Snap Copy $($package.Version), including the Explorer command."
if (!$NoLaunch) {
    Start-Process explorer.exe -ArgumentList "shell:AppsFolder\$($package.PackageFamilyName)!App"
}
