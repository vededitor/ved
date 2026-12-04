module noderuntime

import sync.arc

pub struct NodeRuntime implements IClone { state arc.Arc[noderuntime.RuntimeCell] }
struct NodeRuntimeState {
mut:
	http arc.Arc[noderuntime.HttpClient]
	instance ?RuntimeInstance
	last_options ?NodeBinaryOptions
	options OptionsReceiver
	shell_env_loaded ShellEnvSignal
}
struct RuntimeCell { mut: data NodeRuntimeState mutex NativeMutex }

pub fn new_node_runtime(http arc.Arc[noderuntime.HttpClient], shell ?ShellEnvSignal, options OptionsReceiver) NodeRuntime {
	data := NodeRuntimeState{http: http, options: options, shell_env_loaded: shell or { ShellEnvSignal{canceled: true} }}
	owner := arc.new(RuntimeCell{data: data})
	{
		mut cell := unsafe { owner.get() }
		cell.mutex.value.init()
		cell.mutex.initialized = true
	}
	return NodeRuntime{state: owner}
}
pub fn unavailable() NodeRuntime {
	return new_node_runtime(arc.new(HttpClient{blocked: true}), none, OptionsReceiver{fixed: true, initial: NodeBinaryOptions{}})
}
pub fn (runtime &NodeRuntime) clone() NodeRuntime { return NodeRuntime{state: runtime.state.clone()} }

fn receiver_options(receiver &OptionsReceiver, mut host Host) !OptionsValue {
	if receiver.fixed { return OptionsValue{value: if initial := receiver.initial { initial.clone() } else { none }} }
	return host.options_current(receiver)
}
fn (state &NodeRuntimeState) cached_instance() ?RuntimeInstance { if instance := state.instance { return instance.boxed_clone() }; return none }
fn (state &NodeRuntimeState) options_match(options &NodeBinaryOptions) bool { if previous := state.last_options { return previous == *options }; return false }

fn resolve_instance(mut state NodeRuntimeState, mut host Host) RuntimeInstance {
	mut options := NodeBinaryOptions{}
	mut resolved := RuntimeInstance{}
	for {
		current := receiver_options(&state.options, mut host) or { return unavailable_instance(err.msg()) }
		if selected := current.value { options = selected; break }
		if state.options.fixed { return unavailable_instance('Node options sender was dropped') }
		host.options_changed(&state.options) or { return unavailable_instance(err.msg()) }
	}
	if !state.options_match(&options) { state.instance = none }
	if instance := state.cached_instance() { return instance }
	if paths := options.use_paths {
		resolved = new_system_runtime(paths.node.clone(), paths.npm.clone(), mut host) or {
			// Explicit path validation is cheap; failure is not cached.
			return unavailable_instance('failure checking Node.js from `node.path` in settings (${paths.node}): ${err}')
		}
		host.log_event(.info, 'using Node.js from `node.path` in settings: ${resolved}')
		state.instance = resolved.boxed_clone()
		state.last_options = options.clone()
		return resolved
	}
	mut system_error := ?DetectError(none)
	if options.allow_path_lookup {
		if !state.shell_env_loaded.canceled { host.wait_shell_environment(&state.shell_env_loaded) or {} }
		resolved = detect_system_runtime(mut host) or {
			if err is DetectError { system_error = DetectError{kind: err.kind, detail: err.detail.clone()} }
			else { system_error = DetectError{kind: .other, detail: err.msg()} }
			unavailable_instance(err.msg())
		}
		if resolved.kind != .unavailable {
			host.log_event(.info, 'using Node.js found on PATH: ${resolved}')
			state.instance = resolved.boxed_clone()
			state.last_options = options.clone()
			return resolved
		}
	}
	if options.allow_binary_download {
		mut level := LogLevel.info
		mut reason := '`node.ignore_system_version` is `true` in settings'
		if failure := system_error {
			if failure.kind == .other { level = .warn }
			reason = failure.msg()
		}
		resolved = install_managed_runtime(&state.http, mut host) or {
			// Download/install failures are cached, including transient failures.
			unavailable_instance('failure while downloading and/or installing Zed managed Node.js, restart Zed to retry: ${err}')
		}
		if resolved.kind == .managed { host.log_event(level, 'using Zed managed Node.js at ${resolved.installation_path} since ${reason}') }
	} else if failure := system_error {
		return unavailable_instance('failure while checking system Node.js from PATH: ${failure.msg()}')
	} else {
		resolved = unavailable_instance('`node` settings do not allow any way to use Node.js')
	}
	state.instance = resolved.boxed_clone()
	state.last_options = options.clone()
	return resolved
}

pub fn (runtime &NodeRuntime) instance(mut host Host) RuntimeInstance {
	mut result := RuntimeInstance{}
	{
		mut guard := runtime.state.get().borrow_mut()
		// The Rust async mutex serializes discovery and installation across awaits.
		// Native adapters execute on a worker and must not re-enter this runtime.
		result = resolve_instance(mut guard.data, mut host)
		drop_owned(guard)
	}
	return result
}

fn (runtime &NodeRuntime) http_owner() arc.Arc[noderuntime.HttpClient] {
	guard := runtime.state.get().borrow_mut()
	owner := guard.data.http.clone()
	drop_owned(guard)
	return owner
}

pub fn (runtime &NodeRuntime) binary_path(mut host Host) !string { instance := runtime.instance(mut host); return instance.binary_path() }

pub fn (runtime &NodeRuntime) run_npm_subcommand(directory ?&string, command &string, args &[]string, mut host Host) !CommandOutput {
	mut http := runtime.http_owner(); defer { http.drop() }
	instance := runtime.instance(mut host)
	proxy_value := host.proxy(http.get())!
	proxy := proxy_value.value
	return instance.run_npm_subcommand(directory, &proxy, command, args, mut host)
}

pub fn (runtime &NodeRuntime) npm_command(prefix ?&string, command &string, args &[]string, mut host Host) !NpmCommand {
	mut http := runtime.http_owner(); defer { http.drop() }
	instance := runtime.instance(mut host)
	proxy_value := host.proxy(http.get())!
	proxy := proxy_value.value
	return instance.npm_command(prefix, &proxy, command, args, mut host)
}

pub fn (runtime &NodeRuntime) npm_package_installed_version(directory &string, name &string, mut host Host) !OptionalVersion {
	instance := runtime.instance(mut host)
	return instance.npm_package_installed_version(directory, name, mut host)
}

pub fn (runtime &NodeRuntime) npm_package_latest_version(name &string, mut host Host) !Version { return runtime.npm_package_latest_version_with_requirement(name, none, mut host) }

pub fn (runtime &NodeRuntime) npm_package_latest_version_with_requirement(name &string, requirement ?&VersionRequirement, mut host Host) !Version {
	mut http := runtime.http_owner(); defer { http.drop() }
	instance := runtime.instance(mut host)
	proxy_value := host.proxy(http.get())!
	proxy := proxy_value.value
	args := [name.clone(), '--json', '--fetch-retry-mintimeout', '2000', '--fetch-retry-maxtimeout', '5000', '--fetch-timeout', '5000']
	output := instance.run_npm_subcommand(none, &proxy, &literal_info, &args, mut host)!
	info := deserialize_npm_info_from_response(&output.stdout) or { return error('failed to parse npm info response: ${err}\nstdout: ${lossy_utf8(&output.stdout)}') }
	configuration := npm_config_before(&instance, &proxy, mut host) or { host.log_event(.error, 'getting npm before config: ${err}'); OptionalString{} }
	before := configuration.value
	latest := clone_latest(&info)
	selected := select_npm_package_version(name, info, &before, requirement, mut host)!
	host.log_event(.debug, 'selected latest npm package version package=${*name} version_requirement=${requirement != none} before=${before} dist_tag_latest=${latest} selected=${selected}')
	return selected
}

pub struct PackageVersion implements IClone { pub: name string version string }
pub fn (runtime &NodeRuntime) npm_install_packages(directory &string, packages &[]PackageVersion, mut host Host) ! {
	if packages.len == 0 { return }
	host.log_event(.debug, 'installing npm packages directory=${*directory} packages=${*packages}')
	mut args := []string{}
	for package in packages { args << '${package.name}@${package.version}' }
	args << ['--no-package-lock', '--save-exact', '--fetch-retry-mintimeout', '2000', '--fetch-retry-maxtimeout', '5000', '--fetch-timeout', '5000']
	// This is also wrong because the directory is wrong.
	_ := runtime.run_npm_subcommand(directory, &literal_install, &args, mut host)!
}

pub fn (runtime &NodeRuntime) npm_install_latest_packages(directory &string, names &[]string, mut host Host) ! {
	// Let npm apply user config such as before and min-release-age during resolution.
	host.log_event(.debug, 'installing latest npm packages directory=${*directory} packages=${*names}')
	mut packages := []PackageVersion{}
	for name in names { packages << PackageVersion{name: name.clone(), version: 'latest'} }
	runtime.npm_install_packages(directory, &packages, mut host)!
}

pub fn (runtime &NodeRuntime) should_install_npm_package(name &string, executable &string, directory &string, strategy VersionStrategy, mut host Host) bool {
	host.metadata(executable) or { host.log_event(.debug, 'npm package cache miss package=${*name} reason=missing-executable executable=${*executable}'); return true }
	installed := runtime.npm_package_installed_version(directory, name, mut host) or { host.log_event(.error, err.msg()); OptionalVersion{} }
	version := installed.value or { host.log_event(.debug, 'npm package cache miss package=${*name} reason=missing-installed-version package_dir=${*directory}'); return true }
	label := '${strategy.kind}:${*strategy.version}'
	should_install := should_install_npm_package_version(&version, strategy)
	host.log_event(.debug, 'npm package cache check package=${*name} installed=${version} strategy=${label} should_install=${should_install}')
	return should_install
}
