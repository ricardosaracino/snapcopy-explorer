param(
    [Parameter(Mandatory = $true)][string]$PackagePath,
    [string]$ReportPath = (Join-Path $PSScriptRoot 'bin\Store\certification.xml')
)
$ErrorActionPreference = 'Stop'
$identity = [Security.Principal.WindowsIdentity]::GetCurrent()
$principal = [Security.Principal.WindowsPrincipal]::new($identity)
if (!$principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    throw 'Windows App Certification Kit requires an elevated PowerShell in an interactive Windows session. Run this script there; no certification tests have run.'
}
$package = (Resolve-Path -LiteralPath $PackagePath).Path
if ([IO.Path]::GetExtension($package) -ne '.msix') { throw 'Pass the .msix test package, not the .msixupload submission archive.' }
$report = [IO.Path]::GetFullPath($ReportPath)
[IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($report)) | Out-Null
$appcert = Join-Path ${env:ProgramFiles(x86)} 'Windows Kits\10\App Certification Kit\appcert.exe'
if (!(Test-Path -LiteralPath $appcert)) { throw 'Install the Windows App Certification Kit from the Windows SDK.' }
& $appcert reset
if ($LASTEXITCODE) { throw "Certification Kit reset failed ($LASTEXITCODE)." }
& $appcert test -appxpackagepath $package -reportoutputpath $report
if ($LASTEXITCODE) { throw "Certification Kit returned $LASTEXITCODE. Review $report before submission." }
if (!(Test-Path -LiteralPath $report)) { throw 'Certification Kit did not create its report.' }
Write-Output "Certification Kit finished. Review every result in $report; command completion alone is not certification approval."
