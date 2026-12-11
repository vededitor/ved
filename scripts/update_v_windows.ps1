# Builds the managed upstream V compiler on Windows, following the same
# "latest unmodified upstream" policy as scripts/update_v.sh.
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$vDir = Join-Path $root 'build/toolchain/v'

New-Item -ItemType Directory -Force (Split-Path -Parent $vDir) | Out-Null
if (Test-Path (Join-Path $vDir '.git')) {
	git -C $vDir fetch --depth 1 origin HEAD
	if ($LASTEXITCODE -ne 0) { throw 'git fetch failed' }
	git -C $vDir checkout --detach FETCH_HEAD
	if ($LASTEXITCODE -ne 0) { throw 'git checkout failed' }
} else {
	git clone --depth 1 https://github.com/vlang/v.git $vDir
	if ($LASTEXITCODE -ne 0) { throw 'git clone failed' }
}

Push-Location $vDir
try {
	cmd /c 'makev.bat -msvc'
	if ($LASTEXITCODE -ne 0) { throw 'makev.bat failed' }
	# v.mod's require_vprod needs a compiler built with -prod.
	cmd /c 'v.exe -prod -cc msvc self'
	if ($LASTEXITCODE -ne 0) { throw 'v -prod self failed' }
} finally {
	Pop-Location
}
Write-Host "V source revision: $(git -C $vDir rev-parse HEAD)"
& (Join-Path $vDir 'v.exe') -version
