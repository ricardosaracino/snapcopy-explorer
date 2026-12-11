$ErrorActionPreference = 'Stop'
$vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\Installer\vswhere.exe'
$install = & $vswhere -latest -products '*' -requires Microsoft.VisualStudio.ComponentGroup.UWP.BuildTools -property installationPath
if (!$install) { throw 'Install Visual Studio UWP Build Tools to run SnapCopy.' }

$project = Join-Path $PSScriptRoot 'SnapCopy.csproj'
$msbuild = Join-Path $install 'MSBuild\Current\Bin\amd64\MSBuild.exe'
$packageDir = Join-Path $PSScriptRoot 'bin\x64\Debug\LocalPackages'
& $msbuild $project /restore /p:Configuration=Debug /p:Platform=x64 "/p:AppxPackageDir=$packageDir\" /v:minimal
if ($LASTEXITCODE) { exit $LASTEXITCODE }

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
    Add-AppxPackage -Register (Join-Path $layout 'AppxManifest.xml')
}

$package = Get-AppxPackage -Name SnapCopy.Explorer
if (!$package) { throw 'Windows did not register SnapCopy.Explorer.' }
Start-Process explorer.exe -ArgumentList "shell:AppsFolder\$($package.PackageFamilyName)!App"
