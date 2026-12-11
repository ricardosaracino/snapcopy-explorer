param(
    [string]$Platform = 'x64',
    [string]$ManifestPath = (Join-Path (Split-Path -Parent $PSScriptRoot) 'Package.appxmanifest'),
    [Parameter(Mandatory = $true)][string]$OutputDirectory
)
$ErrorActionPreference = 'Stop'
if ($Platform -ne 'x64') { throw 'The Explorer command currently supports x64 builds.' }
$repo = Split-Path -Parent $PSScriptRoot
$output = [System.IO.Path]::GetFullPath($OutputDirectory)
[System.IO.Directory]::CreateDirectory($output) | Out-Null

$vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\Installer\vswhere.exe'
$vsInstall = & $vswhere -latest -products '*' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
$toolsRoot = $env:SNAPCOPY_VCTOOLS_PATH
if (!$toolsRoot -and $vsInstall) {
    $toolsRoot = Get-ChildItem -LiteralPath (Join-Path $vsInstall 'VC\Tools\MSVC') -Directory |
        Sort-Object Name -Descending | Select-Object -First 1 -ExpandProperty FullName
}
# Optional local compiler cache; a normal C++ Build Tools installation takes precedence.
if (!$toolsRoot) {
    $cache = Join-Path $repo 'bin\NativeTools\Contents\VC\Tools\MSVC'
    if (Test-Path -LiteralPath $cache) {
        $toolsRoot = Get-ChildItem -LiteralPath $cache -Directory |
            Sort-Object Name -Descending | Select-Object -First 1 -ExpandProperty FullName
    }
}
if (!$toolsRoot) { throw 'Install the Visual Studio 2022 MSVC v143 x64/x86 build tools to build the Explorer command.' }
$compiler = Join-Path $toolsRoot 'bin\Hostx64\x64\cl.exe'
if (!(Test-Path -LiteralPath $compiler)) { throw "C++ compiler not found: $compiler" }
$sdk = Join-Path ${env:ProgramFiles(x86)} 'Windows Kits\10'
$sdkVersion = '10.0.19041.0'
$includeDirectories = @((Join-Path $toolsRoot 'include'))
foreach ($part in @('ucrt', 'shared', 'um', 'winrt')) { $includeDirectories += Join-Path $sdk "Include\$sdkVersion\$part" }
$libraryDirectories = @((Join-Path $toolsRoot 'lib\x64'), (Join-Path $sdk "Lib\$sdkVersion\ucrt\x64"), (Join-Path $sdk "Lib\$sdkVersion\um\x64"))
$env:INCLUDE = $includeDirectories -join ';'
$env:LIB = $libraryDirectories -join ';'

$manifest = [xml](Get-Content -LiteralPath $ManifestPath -Raw -Encoding UTF8)
function ConvertTo-CppString([string]$value) { return $value.Replace('\', '\\').Replace('"', '\"') }
$header = @(
    ('#define SNAPCOPY_PACKAGE_NAME L"' + (ConvertTo-CppString $manifest.Package.Identity.Name) + '"'),
    ('#define SNAPCOPY_PACKAGE_PUBLISHER L"' + (ConvertTo-CppString $manifest.Package.Identity.Publisher) + '"'),
    ('#define SNAPCOPY_APPLICATION_ID L"' + (ConvertTo-CppString $manifest.Package.Applications.Application.Id) + '"')
) -join "`r`n"
[System.IO.File]::WriteAllText((Join-Path $output 'PackageIdentity.h'), $header)

# Reuse the existing package artwork as a Windows icon resource.
Add-Type -AssemblyName System.Drawing
Add-Type -TypeDefinition 'using System; using System.Runtime.InteropServices; public static class SnapCopyIcon { [DllImport("user32.dll")] public static extern bool DestroyIcon(IntPtr icon); }'
$bitmap = [System.Drawing.Bitmap]::new((Join-Path $repo 'Assets\Icon.png'))
$iconHandle = $bitmap.GetHicon()
$icon = [System.Drawing.Icon]::FromHandle($iconHandle)
$iconPath = Join-Path $output 'SnapCopy.ico'
$iconStream = [System.IO.File]::Create($iconPath)
try { $icon.Save($iconStream) }
finally { $iconStream.Dispose(); $icon.Dispose(); [SnapCopyIcon]::DestroyIcon($iconHandle) | Out-Null; $bitmap.Dispose() }
$resource = Join-Path $output 'SnapCopy.rc'
[System.IO.File]::WriteAllText($resource, '101 ICON "' + $iconPath.Replace('\', '\\') + '"')
$resourceCompiler = Join-Path $sdk "bin\$sdkVersion\x64\rc.exe"
& $resourceCompiler /nologo "/fo$(Join-Path $output 'SnapCopy.res')" $resource
if ($LASTEXITCODE) { exit $LASTEXITCODE }

$arguments = @('/nologo', '/utf-8', '/std:c++17', '/EHsc', '/W4', '/WX', '/O2', '/MT', '/LD', '/DUNICODE', '/D_UNICODE',
    "/I$output", "/Fo$(Join-Path $output 'ShareCommand.obj')", (Join-Path $PSScriptRoot 'ShareCommand.cpp'),
    (Join-Path $output 'SnapCopy.res'), '/link', "/DEF:$(Join-Path $PSScriptRoot 'SnapCopy.ShellExtension.def')",
    "/OUT:$(Join-Path $output 'SnapCopy.ShellExtension.dll')", "/IMPLIB:$(Join-Path $output 'SnapCopy.ShellExtension.lib')", '/DYNAMICBASE', '/NXCOMPAT',
    'ole32.lib', 'shell32.lib', 'shlwapi.lib', 'user32.lib', 'runtimeobject.lib')
& $compiler @arguments
if ($LASTEXITCODE) { exit $LASTEXITCODE }
