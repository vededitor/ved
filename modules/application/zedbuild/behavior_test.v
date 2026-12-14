// vtest vflags: -ownership
module zedbuild

struct Call implements IClone { program string; arguments []string }
struct CopyCall { source string; destination string }
struct ResizeCall { source string; destination string; width int; height int; filter ResizeFilter }
struct TestHost {
mut:
	variables map[string]string
	compiled map[string]string
	libraries map[string]string
	outputs []CommandOutput
	commands []Call
	copies []CopyCall
	resizes []ResizeCall
	resource_calls int
	fail_command int
	fail_dll bool
}
fn (mut host TestHost) env(name &string) ?string {
	if *name !in host.variables { return none }
	return host.variables[*name].clone()
}
fn (mut host TestHost) compile_time_env(name &string) ?string {
	if *name !in host.compiled { return none }
	return host.compiled[*name].clone()
}
fn (mut host TestHost) pkg_variable(package &string, name &string) !string {
	assert *name == 'libdir'
	if *package !in host.libraries { return error('not installed') }
	return host.libraries[*package].clone()
}
fn (mut host TestHost) command(program &string, arguments &[]string) !CommandOutput {
	host.commands << Call{program: program.clone(), arguments: arguments.clone()}
	if host.fail_command == host.commands.len { return error('spawn failed') }
	if host.commands.len <= host.outputs.len { return host.outputs[host.commands.len - 1].clone() }
	return CommandOutput{success: true}
}
fn (mut host TestHost) copy(source &string, destination &string) ! {
	host.copies << CopyCall{source: source.clone(), destination: destination.clone()}
	if host.fail_dll && source.ends_with('conpty.dll') { return error('copy denied') }
}
fn (mut host TestHost) resize_image(source &string, destination &string, width int, height int, filter ResizeFilter) ! {
	host.resizes << ResizeCall{source: source.clone(), destination: destination.clone(), width: width, height: height, filter: filter}
}
fn (mut host TestHost) compile_windows_resources(production bool) ! {
	assert !production
	host.resource_calls++
}
fn base_host() TestHost {
	return TestHost{variables: {'TARGET': 'example-target', 'ZED_COMMIT_SHA': 'injected', 'OUT_DIR': '/target/release/build/zed/out'}}
}

fn test_linux_sorted_rpaths_and_icon() {
	mut host := base_host()
	host.libraries = {'libva': '/z/lib', 'libva-drm': '/a/lib', 'egl': '/z/lib'}
	host.variables['PROFILE'] = 'release'
	host.compiled = {'GITHUB_RUN_NUMBER': '42', 'RELEASE_CHANNEL': 'preview'}
	log := run_build(Target{os: .linux}, mut host) or { panic(err) }
	assert log.stdout[0] == 'cargo:rustc-link-arg=-Wl,-rpath,/a/lib'
	assert log.stdout[1] == 'cargo:rustc-link-arg=-Wl,-rpath,/z/lib'
	assert 'cargo:rustc-env=ZED_BUILD_ID=42' in log.stdout
	assert "cargo::warning=Info: using 'injected' hash for ZED_COMMIT_SHA env var" in log.stdout
	assert host.commands.len == 0
	assert host.resizes.len == 1
	assert host.resizes[0].source == 'resources/app-icon-preview.png'
	assert host.resizes[0].width == 256 && host.resizes[0].height == 256
	assert host.resizes[0].filter == .lanczos3
}

fn test_macos_git_fallback_and_frameworks() {
	mut host := base_host()
	host.variables.delete('ZED_COMMIT_SHA')
	host.outputs = [CommandOutput{success: true, stdout: '\u2003\u00a0abc123\u3000\n'}]
	log := run_build(Target{os: .macos}, mut host) or { panic(err) }
	assert host.commands.len == 1
	assert host.commands[0].program == 'git'
	assert host.commands[0].arguments == ['rev-parse', 'HEAD']
	assert 'cargo:rustc-env=ZED_COMMIT_SHA=abc123' in log.stdout
	assert 'cargo:rustc-link-arg=-Wl,-ObjC' in log.stdout
	assert 'cargo:rustc-link-arg=-Wl,-weak_framework,ScreenCaptureKit' in log.stdout
	assert host.resizes.len == 0
	mut failing := base_host()
	failing.variables.delete('ZED_COMMIT_SHA')
	failing.fail_command = 1
	no_sha := run_build(Target{os: .other}, mut failing) or { panic(err) }
	assert no_sha.stdout.len == 2
}

fn test_windows_download_extract_copy_and_resource_order() {
	mut host := base_host()
	host.fail_dll = true
	log := run_build(Target{os: .windows, arch: .aarch64, msvc: true}, mut host) or { panic(err) }
	assert host.commands.len == 2
	assert host.commands[0].program == 'powershell'
	assert host.commands[0].arguments[3].contains('Invoke-WebRequest')
	assert host.commands[1].arguments[3].contains('Expand-Archive')
	assert host.copies.len == 2
	assert host.copies[0].source.ends_with('/runtimes/win-arm64/native/conpty.dll')
	assert host.copies[0].destination == '/target/release/conpty.dll'
	assert host.copies[1].source.ends_with('/build/native/runtimes/arm64/OpenConsole.exe')
	assert host.copies[1].destination == '/target/release/OpenConsole.exe'
	assert host.resource_calls == 1
	assert 'cargo:rustc-link-arg=/stack:8388608' in log.stdout
	assert log.stdout.any(it.contains('Failed to copy conpty.dll'))
	assert log.stdout.any(it.starts_with('Copied OpenConsole.exe'))
}

fn test_windows_failures_continue_to_resource_step() {
	for fail_at in [1, 2] {
		mut host := base_host()
		host.fail_command = fail_at
		log := run_build(Target{os: .windows, arch: .x86_64}, mut host) or { panic(err) }
		assert host.commands.len == fail_at
		assert host.copies.len == 0
		assert host.resource_calls == 1
		assert log.stdout.any(it.contains('Failed to run PowerShell'))
	}
	mut unsuccessful := base_host()
	unsuccessful.outputs = [CommandOutput{stderr: 'bad archive'}]
	log := run_build(Target{os: .windows, arch: .x86_64}, mut unsuccessful) or { panic(err) }
	assert 'cargo::warning=Failed to download conpty nupkg: bad archive' in log.stdout
	assert unsuccessful.resource_calls == 1
}

fn test_icon_channels_and_required_environment() {
	for channel, expected in {'stable': '', 'preview': '-preview', 'nightly': '-nightly', 'dev': '-dev', 'unknown': '-dev'} {
		mut host := base_host()
		host.compiled['RELEASE_CHANNEL'] = channel.clone()
		assert icon_path(mut host) == 'resources/app-icon${expected}.png'
	}
	mut empty := TestHost{}
	mut failed := false
	run_build(Target{os: .other}, mut empty) or { failed = true; assert err.msg().contains('TARGET') }
	assert failed
}

fn test_relative_out_dir_preserves_empty_third_parent() {
	mut host := base_host()
	host.variables['OUT_DIR'] = 'build/zed/out'
	log := run_build(Target{os: .windows, arch: .x86_64}, mut host) or { panic(err) }
	assert host.copies[0].destination == 'conpty.dll'
	assert host.copies[1].destination == 'OpenConsole.exe'
	assert log.stdout.any(it == 'Copied conpty.dll to conpty.dll')
}
