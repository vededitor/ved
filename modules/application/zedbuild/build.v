// SPDX-License-Identifier: GPL-3.0-or-later
// Port of crates/zed/build.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module zedbuild

pub enum TargetOs { linux freebsd macos windows other }
pub enum TargetArch { x86_64 aarch64 other }
pub struct Target { pub: os TargetOs; arch TargetArch; msvc bool }
pub enum ResizeFilter { lanczos3 }

// Output text is decoded with Rust's from_utf8_lossy semantics by the process adapter.
pub struct CommandOutput implements IClone { pub: success bool; stdout string; stderr string }
pub interface BuildHost {
mut:
	env(name &string) ?string
	compile_time_env(name &string) ?string
	pkg_variable(package &string, name &string) !string
	command(program &string, arguments &[]string) !CommandOutput
	copy(source &string, destination &string) !
	resize_image(source &string, destination &string, width int, height int, filter ResizeFilter) !
	compile_windows_resources(production bool) !
}

pub struct BuildLog implements IClone {
pub mut:
	stdout []string
	stderr []string
}

// This adapter is intentionally unattached: no downloads, builds or subprocesses
// occur merely because a translated build plan is imported or tested.
pub struct MissingHost {}
fn (_ &MissingHost) env(_ &string) ?string { return none }
fn (_ &MissingHost) compile_time_env(_ &string) ?string { return none }
fn (_ &MissingHost) pkg_variable(_ &string, _ &string) !string { return error('pkg-config adapter is not attached') }
fn (_ &MissingHost) command(_ &string, _ &[]string) !CommandOutput { return error('process adapter is not attached') }
fn (_ &MissingHost) copy(_ &string, _ &string) ! { return error('filesystem copy adapter is not attached') }
fn (_ &MissingHost) resize_image(_ &string, _ &string, _ int, _ int, _ ResizeFilter) ! { return error('image adapter is not attached') }
fn (_ &MissingHost) compile_windows_resources(_ bool) ! { return error('Windows resource adapter is not attached') }

fn env(mut host BuildHost, name string) ?string { return host.env(&name) }
fn compile_env(mut host BuildHost, name string) ?string { return host.compile_time_env(&name) }
fn required_env(mut host BuildHost, name string) !string {
	return host.env(&name) or { return error('missing required build environment variable ${name}') }
}

pub fn run_build(target Target, mut host BuildHost) !BuildLog {
	mut log := BuildLog{}
	if target.os == .linux {
		// Add rpaths for libraries that webrtc-sys dlopens at runtime.
		mut dirs := []string{}
		variable := 'libdir'
		for library in ['libva', 'libva-drm', 'egl'] {
			if directory := host.pkg_variable(&library, &variable) {
				if directory !in dirs { dirs << directory }
			} else { log.stderr << "zed build.rs: ${library} not found in pkg-config's path" }
		}
		dirs.sort()
		for directory in dirs { log.stdout << 'cargo:rustc-link-arg=-Wl,-rpath,${directory}' }
	}
	if target.os == .macos {
		log.stdout << 'cargo:rustc-env=MACOSX_DEPLOYMENT_TARGET=12.0'
		log.stdout << 'cargo:rustc-link-arg=-Wl,-weak_framework,ReplayKit'
		log.stdout << 'cargo:rustc-link-arg=-Wl,-rpath,/usr/lib/swift'
		log.stdout << 'cargo:rustc-link-arg=-Wl,-ObjC'
		log.stdout << 'cargo:rustc-link-arg=-Wl,-weak_framework,ScreenCaptureKit'
	}
	log.stdout << 'cargo:rerun-if-changed=../../.git/logs/HEAD'
	target_triple := required_env(mut host, 'TARGET')!
	log.stdout << 'cargo:rustc-env=TARGET=${target_triple}'
	mut git_sha := env(mut host, 'ZED_COMMIT_SHA')
	if git_sha == none {
		program := 'git'
		args := ['rev-parse', 'HEAD']
		if output := host.command(&program, &args) {
			if output.success { git_sha = rust_trim(&output.stdout) }
		}
	}
	if sha := git_sha {
		log.stdout << 'cargo:rustc-env=ZED_COMMIT_SHA=${sha}'
		if build_id := compile_env(mut host, 'GITHUB_RUN_NUMBER') { log.stdout << 'cargo:rustc-env=ZED_BUILD_ID=${build_id}' }
		if profile := env(mut host, 'PROFILE') {
			if profile == 'release' { log.stdout << "cargo::warning=Info: using '${sha}' hash for ZED_COMMIT_SHA env var" }
		}
	}
	if target.os == .windows {
		if target.msvc {
			log.stdout << 'cargo:rustc-link-arg=/stack:8388608'
			log.stdout << 'cargo:rustc-link-arg=/DELAYLOAD:windowsperformancerecordercontrol'
			log.stdout << 'cargo:rustc-link-lib=delayimp'
		}
		if target.arch in [.x86_64, .aarch64] { prepare_conpty(target.arch, mut host, mut log)! }
		log.stdout << 'cargo:rerun-if-env-changed=RELEASE_CHANNEL'
		log.stdout << 'cargo:rerun-if-env-changed=GITHUB_RUN_NUMBER'
		host.compile_windows_resources(false)!
	}
	if target.os in [.linux, .freebsd] { prepare_app_icon_x11(mut host, mut log)! }
	return log
}

fn parent(path &string) !string {
	normalized := path.replace('\\', '/').trim_right('/')
	if normalized.len == 0 || (normalized.len == 2 && normalized[1] == `:`) { return error('Failed to find target directory') }
	index := normalized.last_index('/') or { return ''.to_owned() }
	if index == 0 { return '/'.to_owned() }
	if index == 2 && normalized[1] == `:` { return normalized[..3].clone() }
	return normalized[..index].clone()
}

fn prepare_conpty(arch TargetArch, mut host BuildHost, mut log BuildLog) ! {
	out_dir := required_env(mut host, 'OUT_DIR')!
	first := parent(&out_dir)!
	second := parent(&first)!
	target_dir := parent(&second)!
	dll_target := if target_dir.len == 0 { 'conpty.dll'.to_owned() } else { '${target_dir}/conpty.dll' }
	console_target := if target_dir.len == 0 { 'OpenConsole.exe'.to_owned() } else { '${target_dir}/OpenConsole.exe' }
	url := 'https://github.com/microsoft/terminal/releases/download/v1.25.1912.0/Microsoft.Windows.Console.ConPTY.1.25.260710002-preview.nupkg'
	package := '${out_dir}/conpty.nupkg.zip'
	extract_dir := '${out_dir}/conpty'
	download_script := "$ProgressPreference = 'SilentlyContinue'; [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12; Invoke-WebRequest -Uri '${url}' -OutFile '${package}'"
	program := 'powershell'
	download_args := ['-NoProfile', '-NonInteractive', '-Command', download_script]
	download := host.command(&program, &download_args) or {
		log.stdout << 'cargo::warning=Failed to run PowerShell for download: ${err.msg()}'
		return
	}
	if !download.success { log.stdout << 'cargo::warning=Failed to download conpty nupkg: ${download.stderr}'; return }
	log.stdout << 'Downloaded conpty nupkg successfully'
	extract_script := "$ProgressPreference = 'SilentlyContinue'; Expand-Archive -Path '${package}' -DestinationPath '${extract_dir}' -Force"
	extract_args := ['-NoProfile', '-NonInteractive', '-Command', extract_script]
	extracted := host.command(&program, &extract_args) or {
		log.stdout << 'cargo::warning=Failed to run PowerShell for extraction: ${err.msg()}'
		return
	}
	if !extracted.success { log.stdout << 'cargo::warning=Failed to extract conpty nupkg: ${extracted.stderr}'; return }
	dll_source := if arch == .x86_64 { '${extract_dir}/runtimes/win-x64/native/conpty.dll' } else { '${extract_dir}/runtimes/win-arm64/native/conpty.dll' }
	console_source := if arch == .x86_64 { '${extract_dir}/build/native/runtimes/x64/OpenConsole.exe' } else { '${extract_dir}/build/native/runtimes/arm64/OpenConsole.exe' }
	mut dll_copied := true
	host.copy(&dll_source, &dll_target) or {
		dll_copied = false
		log.stdout << 'cargo::warning=Failed to copy conpty.dll from ${dll_source}: ${err.msg()}'
	}
	if dll_copied { log.stdout << 'Copied conpty.dll to ${dll_target}' }
	mut console_copied := true
	host.copy(&console_source, &console_target) or {
		console_copied = false
		log.stdout << 'cargo::warning=Failed to copy OpenConsole.exe from ${console_source}: ${err.msg()}'
	}
	if console_copied { log.stdout << 'Copied OpenConsole.exe to ${console_target}' }
}

pub fn icon_path(mut host BuildHost) string {
	channel := compile_env(mut host, 'RELEASE_CHANNEL') or { 'dev' }
	suffix := match channel { 'stable' { '' } 'preview' { '-preview' } 'nightly' { '-nightly' } else { '-dev' } }
	return 'resources/app-icon${suffix}.png'
}

pub fn prepare_app_icon_x11(mut host BuildHost, mut log BuildLog) ! {
	out_dir := required_env(mut host, 'OUT_DIR')!
	icon := icon_path(mut host)
	output := '${out_dir}/app_icon.png'
	// name should match include_bytes! call in src/zed.rs
	host.resize_image(&icon, &output, 256, 256, .lanczos3)!
	log.stdout << 'cargo:rerun-if-env-changed=RELEASE_CHANNEL'
	log.stdout << 'cargo:rerun-if-changed=${icon}'
}

// Rust char::is_whitespace includes Unicode White_Space, unlike trim_space.
fn is_rust_space(ch rune) bool {
	return (ch >= 0x09 && ch <= 0x0d) || ch in [rune(0x20), 0x85, 0xa0, 0x1680, 0x2028, 0x2029, 0x202f, 0x205f, 0x3000] || (ch >= 0x2000 && ch <= 0x200a)
}
fn rust_trim(text &string) string {
	runes := text.runes()
	mut start := 0
	mut end := runes.len
	for start < end && is_rust_space(runes[start]) { start++ }
	for end > start && is_rust_space(runes[end - 1]) { end-- }
	return runes[start..end].string()
}
