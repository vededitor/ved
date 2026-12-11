# Builds the Windows release artifacts (portable zip, MSI) from an already-built
# editor binary. Run scripts/build_editor_windows.ps1 first.
#
# Environment:
#   VERSION   package version, without the leading v (required)
#   ARCH      amd64 (default)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
Set-Location $root

if (-not $env:VERSION) { throw 'VERSION is required, for example 0.119.0' }
$version = $env:VERSION
$arch = if ($env:ARCH) { $env:ARCH } else { 'amd64' }
$binary = Join-Path $root 'build/zed-editor.exe'
if (-not (Test-Path $binary)) { throw 'Missing build/zed-editor.exe; run scripts/build_editor_windows.ps1 first.' }

$out = Join-Path $root 'dist'
$stage = Join-Path $root "build/package/zed-v_${version}_windows_${arch}"
New-Item -ItemType Directory -Force $out | Out-Null
Remove-Item -Recurse -Force $stage -ErrorAction SilentlyContinue
New-Item -ItemType Directory -Force $stage | Out-Null
Copy-Item $binary $stage
Copy-Item (Join-Path $root 'LICENSE') $stage

$zip = Join-Path $out "zed-v_${version}_windows_${arch}.zip"
Compress-Archive -Path (Join-Path $stage '*') -DestinationPath $zip -Force
Write-Host "wrote $zip"

# The MSI is optional: it needs WiX and a numeric major.minor.patch version.
$wix = Get-Command wix -ErrorAction SilentlyContinue
if ($wix) { $wix = $wix.Source } else {
	$wix = Join-Path $root 'build/wix/wix.exe'
	if (-not (Test-Path $wix)) { $wix = Join-Path $env:USERPROFILE '.dotnet/tools/wix.exe' }
	if (-not (Test-Path $wix)) { $wix = $null }
}
if (-not $wix) {
	Write-Host 'Skipping MSI: wix is not installed'
	exit 0
}
if ($version -notmatch '^\d+\.\d+\.\d+$') {
	Write-Host "Skipping MSI: $version is not a numeric major.minor.patch version"
	exit 0
}
$wxs = Join-Path $root 'build/package/zed-v.wxs'
(Get-Content (Join-Path $root 'packaging/windows/zed-v.wxs') -Raw).
	Replace('@VERSION@', $version).
	Replace('@BINARY@', $binary).
	Replace('@LICENSE@', (Join-Path $root 'LICENSE')) | Set-Content $wxs -Encoding utf8
$msi = Join-Path $out "zed-v_${version}_windows_${arch}.msi"
& $wix build -arch x64 -o $msi -pdb (Join-Path $root 'build/package/zed-v.wixpdb') $wxs
if ($LASTEXITCODE -ne 0) { throw 'WiX build failed' }
Write-Host "wrote $msi"
