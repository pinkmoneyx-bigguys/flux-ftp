# Gathers a runnable Flux FTP in deploy\ from build\: the program, the Qt it uses (trimmed), and the
# Visual C++ runtime beside it. Run after build.ps1 (or as build.ps1 -Deploy).
param(
    [string]$QtPrefix = 'C:\Qt\6.10.1\msvc2022_64',
    [string]$DeployDir = ''
)
$ErrorActionPreference = 'Stop'
$repo = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$deploy = if ($DeployDir) { $DeployDir } else { Join-Path $repo 'deploy' }

# Windows PowerShell turns a native program's stderr lines into errors; tools print progress there
function Invoke-Native([string]$exe, [string[]]$arguments) {
    $prev = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    & $exe @arguments 2>&1 | ForEach-Object { "$_" }
    $code = $LASTEXITCODE
    $ErrorActionPreference = $prev
    if ($code -ne 0) { throw "$exe $($arguments -join ' ') failed with exit code $code" }
}

if (Test-Path $deploy) { Remove-Item -Recurse -Force $deploy }
New-Item -ItemType Directory -Force -Path $deploy | Out-Null
Copy-Item (Join-Path $repo 'build\FluxFTP.exe') $deploy

Invoke-Native (Join-Path $QtPrefix 'bin\windeployqt.exe') @(
    '--qmldir', (Join-Path $repo 'src\app\qml'),
    '--release', '--no-translations', '--no-compiler-runtime',
    '--no-opengl-sw', '--no-system-dxc-compiler', '--no-system-d3d-compiler',
    '--skip-plugin-types', 'tls,networkinformation,sqldrivers,generic,qmltooling',
    (Join-Path $deploy 'FluxFTP.exe'))

# Updates come over https: Windows' own TLS is enough
New-Item -ItemType Directory -Force -Path (Join-Path $deploy 'tls') | Out-Null
Copy-Item (Join-Path $QtPrefix 'plugins\tls\qschannelbackend.dll') (Join-Path $deploy 'tls')

# Only the Basic Controls style is used: drop the others windeployqt brings along
foreach ($style in 'Material', 'Imagine', 'Universal', 'Fusion', 'FluentWinUI3', 'Windows') {
    Remove-Item -Recurse -Force (Join-Path $deploy "qml\QtQuick\Controls\$style") -ErrorAction SilentlyContinue
    Get-ChildItem $deploy -Filter "Qt6QuickControls2$style*.dll" | Remove-Item -Force
}

# The Visual C++ runtime, app-local: the program starts on a Windows that never installed it
if (-not $env:VCToolsRedistDir) { throw 'Run from an MSVC developer shell (build.ps1 enters one)' }
$crt = Get-ChildItem -Path (Join-Path $env:VCToolsRedistDir 'x64') -Directory -Filter 'Microsoft.VC*.CRT' | Select-Object -First 1
if (-not $crt) { throw "The Visual C++ runtime was not found under $env:VCToolsRedistDir" }
Copy-Item (Join-Path $crt.FullName '*.dll') $deploy -Force

$size = (Get-ChildItem $deploy -Recurse -File | Measure-Object -Property Length -Sum).Sum / 1MB
Write-Host ("Deployed to {0} ({1:N1} MB)" -f $deploy, $size)
