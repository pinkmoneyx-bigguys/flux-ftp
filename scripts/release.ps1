# Builds a release into dist\, ready to attach to a GitHub release tagged v<version>:
#   FluxFTP-<version>-setup.exe              the installer (per user, no administrator rights)
#   FluxFTP-<version>-portable-win64.zip     the portable build: servers and settings stay in its Data folder
#   SHA256SUMS.txt                           checksums of both
#   release-notes.md                         this version's section of CHANGELOG.md, with the downloads
param(
    # keep what build\ and deploy\ already hold
    [switch]$SkipBuild,
    [string]$Sign = ''
)
$ErrorActionPreference = 'Stop'
$repo = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$dist = Join-Path $repo 'dist'
$deploy = Join-Path $repo 'deploy'
$version = (Select-String -Path (Join-Path $repo 'CMakeLists.txt') -Pattern '^\s*VERSION\s+([0-9.]+)').Matches[0].Groups[1].Value
$core = (Select-String -Path (Join-Path $repo 'core\Cargo.toml') -Pattern '^version = "([^"]+)"').Matches[0].Groups[1].Value
if ($core -ne $version) { throw "CMakeLists.txt says version $version, core\Cargo.toml says $core" }
Write-Host "==> Flux FTP $version" -ForegroundColor Cyan

if (-not $SkipBuild) {
    & (Join-Path $PSScriptRoot 'build.ps1') -Deploy
    if ($LASTEXITCODE -ne 0) { throw "build.ps1 failed ($LASTEXITCODE)" }
}

# a copy that has been run in portable mode holds somebody's servers and settings: never pack those
foreach ($own in 'Data', 'portable') {
    if (Test-Path (Join-Path $deploy $own)) { throw "deploy\$own is there: run release.ps1 without -SkipBuild for a clean copy" }
}

# 1. The installer
& (Join-Path $PSScriptRoot 'package.ps1') -Sign $Sign
$setup = Join-Path $dist "FluxFTP-$version-setup.exe"

# 2. The portable build: the file "portable" beside the program keeps everything there
$zip = Join-Path $dist "FluxFTP-$version-portable-win64.zip"
if (Test-Path $zip) { Remove-Item $zip -Force }
$mark = Join-Path $deploy 'portable'
Set-Content -Path $mark -Encoding ascii -Value 'While this file is here, Flux FTP keeps its servers and settings in the Data folder beside it.'
try {
    Add-Type -AssemblyName System.IO.Compression, System.IO.Compression.FileSystem
    $archive = [System.IO.Compression.ZipFile]::Open($zip, 'Create')
    try {
        # names by hand: Windows PowerShell would put backslashes into the archive
        foreach ($file in Get-ChildItem $deploy -Recurse -File) {
            $name = "FluxFTP-$version/" + $file.FullName.Substring($deploy.Length + 1).Replace('\', '/')
            [void][System.IO.Compression.ZipFileExtensions]::CreateEntryFromFile($archive, $file.FullName, $name, 'Optimal')
        }
    } finally { $archive.Dispose() }
} finally {
    Remove-Item $mark -Force
}

# 3. Checksums
$sums = foreach ($file in $setup, $zip) {
    '{0}  {1}' -f (Get-FileHash $file -Algorithm SHA256).Hash.ToLower(), (Split-Path $file -Leaf)
}
# with plain line ends, or sha256sum -c takes the carriage return for a part of the name
[System.IO.File]::WriteAllText((Join-Path $dist 'SHA256SUMS.txt'), ($sums -join "`n") + "`n")

# 4. Release notes: this version's section of CHANGELOG.md, then the downloads
$changelog = Get-Content (Join-Path $repo 'CHANGELOG.md') -Raw -Encoding UTF8
$section = [regex]::Match($changelog, "(?ms)^## \[?v?$([regex]::Escape($version))\]?.*?$\r?\n(.*?)(?=^## |\z)")
if (-not $section.Success) { throw "CHANGELOG.md has no section for $version" }
# GitHub shows every line break of a release's text, so a paragraph wrapped in the file becomes one line again
$notes = [regex]::Replace($section.Groups[1].Value.Trim(), '(?<=\S)[ \t]*\r?\n[ \t]*(?=[^\s\-#|*>])', ' ')
$text = @"
$notes

### Downloads

| File | What it is |
|---|---|
| **FluxFTP-$version-setup.exe** ($([math]::Round((Get-Item $setup).Length / 1MB, 1)) MB) | The installer. Installs for the current user, no administrator rights needed. |
| **FluxFTP-$version-portable-win64.zip** ($([math]::Round((Get-Item $zip).Length / 1MB, 1)) MB) | The portable build. Unpack anywhere and run ``FluxFTP.exe``. |

Windows 10 (1809 or newer) or Windows 11, 64-bit. Checksums are in ``SHA256SUMS.txt``.
"@
[System.IO.File]::WriteAllText((Join-Path $dist 'release-notes.md'), $text, (New-Object System.Text.UTF8Encoding $false))

Write-Host "==> dist\ is ready for the v$version release:" -ForegroundColor Green
Get-ChildItem $dist -File | ForEach-Object { '    {0,-42} {1,8:N1} MB' -f $_.Name, ($_.Length / 1MB) }
