# Configures and builds Flux FTP (Rust engine + Qt application) with MSVC and Ninja.
#   .\scripts\build.ps1                 build Release into build\
#   .\scripts\build.ps1 -Dev            build-dev\ with the scripted bench (tools\bench.sh)
#   .\scripts\build.ps1 -Translations   only collect new texts into i18n\*.ts
#   .\scripts\build.ps1 -Deploy         also gather a runnable folder in deploy\
#   .\scripts\build.ps1 -Deploy -Package  and the installer in dist\
param(
    [ValidateSet('Release', 'Debug')] [string]$Config = 'Release',
    [switch]$Dev,
    [switch]$Deploy,
    [switch]$Package,
    [switch]$Translations,
    [string]$QtPrefix = 'C:\Qt\6.10.1\msvc2022_64'
)
$ErrorActionPreference = 'Stop'
$repo = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path

# Windows PowerShell turns a native program's stderr lines into errors; tools print progress there
function Invoke-Native([string]$exe, [string[]]$arguments) {
    $prev = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    $global:LASTEXITCODE = 127 # stays so when the program is not found
    & $exe @arguments 2>&1 | ForEach-Object { "$_" }
    $code = $LASTEXITCODE
    $ErrorActionPreference = $prev
    if ($code -ne 0) { throw "$exe $($arguments -join ' ') failed with exit code $code" }
}

# vcvars looks vswhere up by name
$env:Path = (Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\Installer') + ';' + $env:Path
# The MSVC 2022 x64 developer environment (Qt's kit is built with it), unless this shell already has one
if (-not ($env:VSCMD_ARG_TGT_ARCH -eq 'x64' -and (Get-Command cl.exe -ErrorAction SilentlyContinue))) {
    $vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\Installer\vswhere.exe'
    $vs = (& $vswhere -latest -version '[17.0,18.0)' -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath).Trim()
    if (-not $vs) { throw 'Visual Studio 2022 C++ build tools not found' }
    Import-Module (Join-Path $vs 'Common7\Tools\Microsoft.VisualStudio.DevShell.dll')
    Enter-VsDevShell -VsInstallPath $vs -DevCmdArguments '-arch=x64 -host_arch=x64' -SkipAutomaticLocation | Out-Null
}
# CMake and Ninja that come with the build tools, when there are none on PATH
if (-not (Get-Command cmake.exe -ErrorAction SilentlyContinue) -and $env:VSINSTALLDIR) {
    $tools = Join-Path $env:VSINSTALLDIR 'Common7\IDE\CommonExtensions\Microsoft\CMake'
    $env:Path = "$tools\CMake\bin;$tools\Ninja;" + $env:Path
}
# Tests and the program load Qt's DLLs at run time
$env:Path = (Join-Path $QtPrefix 'bin') + ';' + $env:Path
Set-Location $repo

$out = if ($Dev) { 'build-dev' } else { 'build' }
$devtools = if ($Dev) { 'ON' } else { 'OFF' }
Invoke-Native 'cmake' @('-S', '.', '-B', $out, '-G', 'Ninja',
    "-DCMAKE_BUILD_TYPE=$Config",
    "-DFLUX_DEVTOOLS=$devtools",
    '-DCMAKE_EXPORT_COMPILE_COMMANDS=ON',
    "-DCMAKE_PREFIX_PATH=$QtPrefix")
if ($Translations) {
    Invoke-Native 'cmake' @('--build', $out, '--target', 'update_translations')
    exit 0
}
Invoke-Native 'cmake' @('--build', $out)

if ($Deploy) {
    & (Join-Path $PSScriptRoot 'deploy.ps1') -QtPrefix $QtPrefix
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
    if ($Package) {
        & (Join-Path $PSScriptRoot 'package.ps1')
        if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
    }
}
