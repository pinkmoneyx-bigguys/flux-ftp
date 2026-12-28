# Builds the installer, dist\FluxFTP-<version>-setup.exe, as Flux Torrent's: the setup stub with the
# deployed program and the setup's window (FluxFTPSetup.exe) packed after it. Run after
# build.ps1 -Deploy (or as build.ps1 -Deploy -Package).
#   .\scripts\package.ps1 [-Sign <certificate thumbprint>]
param(
    [string]$Sign = ''
)
$ErrorActionPreference = 'Stop'
$repo = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$deploy = Join-Path $repo 'deploy'
$dist = Join-Path $repo 'dist'
# the programs are built straight into build\ (CMAKE_RUNTIME_OUTPUT_DIRECTORY)
$installer = Join-Path $repo 'build'

function Invoke-Native([string]$exe, [string[]]$arguments) {
    $prev = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    & $exe @arguments 2>&1 | ForEach-Object { "$_" }
    $code = $LASTEXITCODE
    $ErrorActionPreference = $prev
    if ($code -ne 0) { throw "$exe $($arguments -join ' ') failed with exit code $code" }
}

if (-not (Test-Path (Join-Path $deploy 'FluxFTP.exe'))) { throw 'Run build.ps1 -Deploy first' }
foreach ($tool in 'fluxpack.exe', 'flux_setup_stub.exe', 'FluxFTPSetup.exe') {
    if (-not (Test-Path (Join-Path $installer $tool))) { throw "$tool is missing from ${installer}: build first" }
}
$version = (Select-String -Path (Join-Path $repo 'CMakeLists.txt') -Pattern '^\s*VERSION\s+([0-9.]+)').Matches[0].Groups[1].Value
# a program that calls itself another version than its setup would confuse "Installed apps"
$built = (Get-Item (Join-Path $deploy 'FluxFTP.exe')).VersionInfo.ProductVersion
if ($built -and ($built -ne $version)) { throw "FluxFTP.exe says version $built, the setup is $version" }

# a signed program inside the setup, when a certificate is given
function Set-Signature([string]$file) {
    if (-not $Sign) { return }
    $signtool = Get-ChildItem "${env:ProgramFiles(x86)}\Windows Kits\10\bin\*\x64\signtool.exe" | Sort-Object FullName | Select-Object -Last 1
    Invoke-Native $signtool.FullName @('sign', '/sha1', $Sign, '/fd', 'SHA256', '/tr', 'http://timestamp.digicert.com', '/td', 'SHA256', $file)
}

New-Item -ItemType Directory -Force -Path $dist | Out-Null
$setupWindow = Join-Path $deploy 'FluxFTPSetup.exe'
Copy-Item (Join-Path $installer 'FluxFTPSetup.exe') $setupWindow -Force
try {
    foreach ($exe in 'FluxFTP.exe', 'FluxFTPSetup.exe') {
        Set-Signature (Join-Path $deploy $exe)
    }
    $out = Join-Path $dist "FluxFTP-$version-setup.exe"
    if (Test-Path $out) { Remove-Item -Force $out }
    Invoke-Native (Join-Path $installer 'fluxpack.exe') @((Join-Path $installer 'flux_setup_stub.exe'), $deploy, $out)
    Set-Signature $out
} finally {
    # deploy\ stays the plain program
    Remove-Item -Force $setupWindow -ErrorAction SilentlyContinue
}
Write-Host ("Installer: {0} ({1:N1} MB)" -f $out, ((Get-Item $out).Length / 1MB))
