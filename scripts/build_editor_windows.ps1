# Builds the desktop editor on Windows with the managed V toolchain.
# Run scripts/update_v_windows.ps1 first.
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$v = Join-Path $root 'build/toolchain/v/v.exe'
$ui = Join-Path $root 'build/ui-modules/ui'
if (-not (Test-Path $v)) { throw "Missing $v; run scripts/update_v_windows.ps1 first." }

if (Test-Path (Join-Path $ui '.git')) {
	git -C $ui fetch --quiet --depth 1 origin HEAD
	if ($LASTEXITCODE -ne 0) { throw 'git fetch of V UI failed' }
	git -C $ui -c core.autocrlf=false checkout --quiet --detach FETCH_HEAD
	if ($LASTEXITCODE -ne 0) { throw 'git checkout of V UI failed' }
} else {
	git clone --quiet --depth 1 https://github.com/vlang/ui.git $ui
	if ($LASTEXITCODE -ne 0) { throw 'git clone of V UI failed' }
}
Write-Host "V UI source revision: $(git -C $ui rev-parse HEAD)"

Push-Location $root
try {
	Write-Host "Compiler for the editor: $v"
	Write-Host "sha256=$((Get-FileHash $v -Algorithm SHA256).Hash)"
	& $v -version
	$probe = Join-Path $root 'build/vprod_probe_editor'
	New-Item -ItemType Directory -Force $probe | Out-Null
	[IO.File]::WriteAllText((Join-Path $probe 'v.mod'), "Module {`n`tname: 'probe'`n`trequire_vprod: true`n}`n")
	[IO.File]::WriteAllText((Join-Path $probe 'main.v'), "fn main() {}`n")
	& $v -o (Join-Path $probe 'probe.exe') (Join-Path $probe 'main.v')
	Write-Host "Editor-step probe exit: $LASTEXITCODE"
	Remove-Item -Recurse -Force $probe
	& $v -cc msvc -ownership -enable-globals -nocache -no-parallel -no-retry-compilation `
		-d ui_custom_rendering -path "$root/build/ui-modules|@vlib" `
		-o "$root/build/zed-editor.exe" "$root/cmd/editor"
	if ($LASTEXITCODE -ne 0) { throw 'editor build failed' }
} finally {
	Pop-Location
}
Write-Host "Built $root/build/zed-editor.exe"
