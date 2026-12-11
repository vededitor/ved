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
	# v.mod's require_vprod needs a compiler built with -prod. Build it
	# explicitly instead of relying on `v self` to replace the running binary,
	# and force a clean compile: the whole-program cache can otherwise carry
	# the non-prod compiler that makev.bat just built.
	cmd /c 'v.exe -prod -cc msvc -nocache -o v_prod.exe cmd/v'
	if ($LASTEXITCODE -ne 0) { throw 'v -prod build failed' }
	Move-Item -Force 'v_prod.exe' 'v.exe'
	# Prove the replacement really is a -prod compiler.
	$probe = Join-Path ([IO.Path]::GetTempPath()) "vprod_probe_$PID"
	New-Item -ItemType Directory -Force $probe | Out-Null
	[IO.File]::WriteAllText((Join-Path $probe 'v.mod'), "Module {`n`tname: 'probe'`n`trequire_vprod: true`n}`n")
	[IO.File]::WriteAllText((Join-Path $probe 'main.v'), "fn main() {}`n")
	& '.\v.exe' -o (Join-Path $probe 'probe.exe') (Join-Path $probe 'main.v')
	if ($LASTEXITCODE -ne 0) { throw 'The managed V compiler is not a -prod build' }
	Remove-Item -Recurse -Force $probe
} finally {
	Pop-Location
}
Write-Host "V source revision: $(git -C $vDir rev-parse HEAD)"
& (Join-Path $vDir 'v.exe') -version
