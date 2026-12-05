// SPDX-License-Identifier: GPL-3.0-or-later
module windowspsec

// Use `path` as the launcher instead of the Zed CLI, for an application that
// embeds this crate and ships its own console program. That program must call
// [`run_launcher_if_invoked`] first thing in `main`. Only the first call has
// any effect.
pub fn set_launcher_path(path NativePath, mut state ProcessState) {
	assert !state.released
	state.lock.lock()
	defer { state.lock.unlock() }
	if state.launchers.len == 0 { state.launchers << path }
}

pub fn launcher_path(mut state ProcessState, mut host Host) !NativePath {
	assert !state.released
	state.lock.lock()
	defer { state.lock.unlock() }
	if state.launchers.len > 0 { return simplified_launcher(&state.launchers, mut host) }
	// The launcher has to itself be a console-subsystem program, so it's implemented
	// in the CLI executable.
	launcher := host.zed_cli_path() or {
		return error('could not find the Zed CLI, which starts sandboxed commands: in a development build, run `cargo build -p cli`: ${err}')
	}
	return host.simplified(&launcher)
}

fn simplified_launcher(paths &[]NativePath, mut host Host) NativePath {
	for path in paths { return host.simplified(path) }
	panic('missing initialized launcher')
}

pub fn check_available(mut state ProcessState, mut host Host) ! {
	check_version_supported(mut state, mut host)!
	launcher_path(mut state, mut host)!
}

pub fn check_version_supported(mut state ProcessState, mut host Host) ! {
	api := exports(mut state, mut host)!
	if !api.supports_version(1, 0, mut host)! {
		return error('this Windows build does not support Process Security Environment 1.0')
	}
}

fn load_exports(mut host Host) ?Exports {
	dll := 'processmodel.dll'
	name := wide(&dll)
	module_id := host.load_library(&name, load_library_search_system32) or { return none }
	create_name := 'CreateProcessSecurityEnvironment'
	close_name := 'CloseProcessSecurityEnvironment'
	version_name := 'IsProcessSecurityEnvironmentVersionSupported'
	query_name := 'QueryProcessSecurityEnvironmentSupport'
	create := host.get_proc_address(module_id, &create_name) or { return none }
	close := host.get_proc_address(module_id, &close_name) or { return none }
	return Exports{
		create:            create
		close:             close
		version_supported: host.get_proc_address(module_id, &version_name)
		query_support:     host.get_proc_address(module_id, &query_name)
	}
}

pub fn exports(mut state ProcessState, mut host Host) !Exports {
	assert !state.released
	state.lock.lock()
	defer { state.lock.unlock() }
	if !state.exports_initialized {
		state.exports_initialized = true
		if loaded := load_exports(mut host) { state.loaded_exports << loaded }
	}
	if state.loaded_exports.len == 0 {
		return error('Process Security Environment is unavailable: processmodel.dll is missing or incomplete')
	}
	return state.loaded_exports[0]
}

pub fn (api &Exports) supports_version(major u32, minor u32, mut host Host) !bool {
	// Builds that predate the version query only implement 1.0.
	function := api.version_supported or { return major == 1 && minor == 0 }
	version := host.query_version(function, major) or {
		return error('IsProcessSecurityEnvironmentVersionSupported failed: ${err}')
	}
	return version.available != 0 && version.minor >= minor
}

pub fn (api &Exports) support_flags(mut host Host) !u64 {
	function := api.query_support or { return u64(0) }
	return host.query_support_flags(function) or {
		return error('QueryProcessSecurityEnvironmentSupport failed: ${err}')
	}
}

// Whether this Windows build can deny access to paths (`fs_deny`).
pub fn supports_fs_deny(mut state ProcessState, mut host Host) bool {
	api := exports(mut state, mut host) or { return false }
	flags := api.support_flags(mut host) or { return false }
	return flags & u64(1) != 0
}

// An open `HPROCESS_SECURITY_ENVIRONMENT`, closed on drop.
pub fn create_environment(spec &[]u8, mut state ProcessState, mut host Host) !SecurityEnvironment {
	if u64(spec.len) > u64(0xffffffff) { return error('sandbox policy is too large') }
	api := exports(mut state, mut host)!
	handle := host.create_security_environment(api.create, api.close, spec, u32(spec.len), 1) or {
		return error('CreateProcessSecurityEnvironment failed: ${err}')
	}
	return SecurityEnvironment{ handle: handle }
}
