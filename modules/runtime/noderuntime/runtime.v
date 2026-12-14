module noderuntime

import sync.arc
import encoding.utf8

pub fn native_join(base &string, child &string, platform &Platform) string {
	if child.starts_with('/') || (platform.os == 'windows' && (child.starts_with('\\') || (child.len >= 2 && (*child)[1] == `:`))) { return child.clone() }
	if base.len == 0 { return child.clone() }
	separator := if platform.os == 'windows' { '\\' } else { '/' }
	if base.ends_with('/') || (platform.os == 'windows' && base.ends_with('\\')) { return base.clone() + child.clone() }
	return base.clone() + separator + child.clone()
}

fn native_parent(path &string, platform &Platform) ?string {
	mut text := path.clone()
	if platform.os == 'windows' { text = text.replace('\\', '/') }
	text = text.trim_right('/')
	if text.len == 0 { return none }
	if index := text.last_index('/') { if index == 0 { return '/' }; return path[..index].clone() }
	return ''
}

fn node_relative_path(platform &Platform) string { return if platform.os == 'windows' { 'node.exe' } else { 'bin/node' } }
fn npm_relative_path(platform &Platform) string { return if platform.os == 'windows' { 'node_modules/npm/bin/npm-cli.js' } else { 'bin/npm' } }

pub fn path_with_node_binary_prepended(node &string, platform &Platform, mut host Host) !OptionalString {
	environment := host.environment(&literal_path)!
	parent := native_parent(node, platform)
	existing := environment.value or { return OptionalString{value: parent} }
	directory := parent or { return OptionalString{value: existing} }
	joined := prepend_path_entries(&directory, &existing, platform)
	return OptionalString{value: joined}
}

fn prepend_path_entries(directory &string, existing &string, platform &Platform) string {
	if platform.os == 'windows' {
		if directory.contains('"') { return existing.clone() }
		entry := if directory.contains(';') { '"${*directory}"' } else { directory.clone() }
		return entry + ';' + existing.clone()
	}
	if directory.contains(':') { return existing.clone() }
	return directory.clone() + ':' + existing.clone()
}

pub fn npm_command_env(node &string, platform &Platform, mut host Host) !map[string]string {
	path := path_with_node_binary_prepended(node, platform, mut host)!
	mut result := map[string]string{}
	value := path.value or { '' }
	path_bytes := value.bytes()
	result['PATH'] = lossy_utf8(&path_bytes)
	ca := host.environment(&node_ca_certs_env_var) or { OptionalString{} }
	if certificates := ca.value { if certificates != '' && utf8.validate_str(certificates) { result[node_ca_certs_env_var] = certificates } }
	if platform.os == 'windows' {
		for name in ['SYSTEMROOT', 'ComSpec'] {
			environment := host.environment(&name) or { host.log_event(.error, 'Missing environment variable: ${name}! ${err}'); continue }
			if text := environment.value { if utf8.validate_str(text) { result[name] = text } }
			else { host.log_event(.error, 'Missing environment variable: ${name}!') }
		}
	}
	return result
}

pub fn find_node_path(configured ?&string, search_path ?&string, directory &string, mut host Host) !string {
	path := if explicit := configured { explicit.clone() } else { 'node' }
	located := host.which_in(&path, search_path, directory) or { return NodeDiscoveryError{kind: .not_found, path: path, detail: err.msg()} }
	platform := host.platform()!
	joined := native_join(directory, &located, &platform)
	return host.absolute(&joined) or { return NodeDiscoveryError{kind: .current_directory, detail: err.msg()} }
}

pub fn check_node_version(path &string, output CommandOutput) !Version {
	if !output.success { return NodeDiscoveryError{kind: .unsuccessful_exit, path: path.clone(), output: output} }
	text := lossy_utf8(&output.stdout)
	version_text := unicode_trim(&text).trim_left('v')
	version := parse_version(&version_text) or { return NodeDiscoveryError{kind: .invalid_version, path: path.clone(), output: output, detail: err.msg()} }
	minimum := Version{major: 22}
	if version.compare(&minimum) < 0 { return NodeDiscoveryError{kind: .too_old, path: path.clone(), version: version} }
	return version
}

pub fn discover_system_node(configured ?string, search_path ?string, mut host Host) !SystemNode {
	directory := '.'
	path := find_node_path(&configured, &search_path, &directory, mut host)!
	mut env := map[string]string{}
	if search := clone_optional_string(&search_path) { env['PATH'] = search }
	output := host.execute(NpmCommand{path: path.clone(), args: ['--version'], env: env, kill_on_drop: true}) or { return NodeDiscoveryError{kind: .probe, path: path.clone(), detail: err.msg()} }
	version := check_node_version(&path, output)!
	return SystemNode{path_value: path, version_value: version}
}

pub fn new_system_runtime(node string, npm string, mut host Host) !RuntimeInstance {
	environment := host.environment(&literal_path)!
	system_node := discover_system_node(node, environment.value, mut host)!
	platform := host.platform()!
	data_dir := host.data_directory()!
	scratch := native_join(&data_dir, &literal_node, &platform)
	host.create_directory(&scratch, false) or {}
	cache := native_join(&scratch, &literal_cache, &platform)
	host.remove_directory_all(&cache) or {}
	host.create_directory(&cache, false) or {}
	return RuntimeInstance{kind: .system, node: system_node.path_value.clone(), npm: npm, scratch_dir: scratch, platform: platform}
}

pub fn detect_system_runtime(mut host Host) !RuntimeInstance {
	node := host.which(&literal_node) or { return DetectError{kind: .not_in_path, detail: err.msg()} }
	npm := host.which(&literal_npm) or { return DetectError{kind: .not_in_path, detail: err.msg()} }
	return new_system_runtime(node, npm, mut host) or { return DetectError{kind: .other, detail: err.msg()} }
}

pub fn find_npm_path(npm &string, search_path ?&string, directory &string, platform &Platform, mut host Host) !string {
	path := host.which_in(npm, search_path, directory) or { return error('finding npm executable ${*npm}: ${err}') }
	joined := native_join(directory, &path, platform)
	return host.absolute(&joined) or { return error('resolving npm executable path: ${err}') }
}

pub fn install_managed_runtime(http &arc.Arc[noderuntime.HttpClient], mut host Host) !RuntimeInstance {
	host.log_event(.info, 'Node runtime install_if_needed')
	platform := host.platform()!
	operating_system := match platform.os { 'macos' { 'darwin' } 'linux' { 'linux' } 'windows' { 'win' } else { return error('Running on unsupported os: ${platform.os}') } }
	arch := match platform.arch { 'x86_64' { 'x64' } 'aarch64' { 'arm64' } else { return error('Running on unsupported architecture: ${platform.arch}') } }
	name := 'node-${managed_node_version}-${operating_system}-${arch}'
	data_dir := host.data_directory()!
	parent := native_join(&data_dir, &literal_node, &platform)
	directory := native_join(&parent, &name, &platform)
	node_relative := node_relative_path(&platform)
	npm_relative := npm_relative_path(&platform)
	node := native_join(&directory, &node_relative, &platform)
	npm := native_join(&directory, &npm_relative, &platform)
	cache := native_join(&directory, &literal_cache, &platform)
	user_config := native_join(&directory, &literal_blank_user_npmrc, &platform)
	global_config := native_join(&directory, &literal_blank_global_npmrc, &platform)
	ca := host.environment(&node_ca_certs_env_var) or { OptionalString{} }
	mut valid := false
	if _ := host.metadata(&node) {
		if output := host.execute(NpmCommand{path: node.clone(), args: [npm, '--version', '--cache', cache.clone(), '--userconfig', user_config.clone(), '--globalconfig', global_config.clone()], env: {node_ca_certs_env_var: ca.value or { '' }}}) {
			valid = output.success
			if !valid { host.log_event(.warn, 'Zed managed Node.js binary at ${node} failed check with output: ${output}') }
		} else { host.log_event(.warn, 'Zed managed Node.js binary at ${node} failed check, so re-downloading it. Error: ${err}') }
	}
	if !valid {
		host.remove_directory_all(&parent) or {}
		host.create_directory(&parent, false) or { return error('error creating node containing dir: ${err}') }
		archive := if platform.os == 'windows' { ArchiveType.zip } else { ArchiveType.tar_gz }
		extension := if archive == .zip { 'zip' } else { 'tar.gz' }
		url := 'https://nodejs.org/dist/${managed_node_version}/${name}.${extension}'
		host.log_event(.info, 'Downloading Node.js binary from ${url}')
		if http.get().blocked { return error('error downloading Node binary tarball: HTTP client is blocked') }
		download := host.get_download(http.get(), &url, true) or { return error('error downloading Node binary tarball: ${err}') }
		host.log_event(.info, 'Download of Node.js complete, extracting...')
		host.unpack_archive(download, archive, &parent)!
		host.log_event(.info, 'Extracted Node.js to ${parent}')
	}
	host.remove_directory_all(&cache) or {}
	// Populate these even for an existing installation.
	host.create_directory(&cache, false) or {}
	host.write_file(&user_config, []u8{}) or {}
	host.write_file(&global_config, []u8{}) or {}
	return RuntimeInstance{kind: .managed, installation_path: directory, platform: platform}
}

pub fn (instance &RuntimeInstance) npm_command(prefix ?&string, proxy ?&ProxyUrl, subcommand &string, args &[]string, mut host Host) !NpmCommand {
	if instance.kind == .unavailable { return error(instance.unavailable_error()) }
	if instance.kind == .managed {
		node_part := node_relative_path(&instance.platform); npm_part := npm_relative_path(&instance.platform)
		node := native_join(&instance.installation_path, &node_part, &instance.platform)
		npm := native_join(&instance.installation_path, &npm_part, &instance.platform)
		host.metadata(&node) or { return error('missing node binary file') }
		host.metadata(&npm) or { return error('missing npm file') }
		directory := npm_command_directory(prefix, &instance.installation_path, &instance.platform, mut host)!
		cache := native_join(&instance.installation_path, &literal_cache, &instance.platform)
		user := native_join(&instance.installation_path, &literal_blank_user_npmrc, &instance.platform)
		global := native_join(&instance.installation_path, &literal_blank_global_npmrc, &instance.platform)
		command_args := build_npm_command_args(&npm, &directory, &cache, &user, &global, proxy, subcommand, args, mut host)!
		return NpmCommand{path: node.clone(), args: command_args, env: npm_command_env(&node, &instance.platform, mut host)!, current_dir: directory}
	}
	search := path_with_node_binary_prepended(&instance.node, &instance.platform, mut host)!
	search_value := search.value
	npm := find_npm_path(&instance.npm, &search_value, &literal_current_directory, &instance.platform, mut host)!
	directory := npm_command_directory(prefix, &instance.scratch_dir, &instance.platform, mut host)!
	cache := native_join(&instance.scratch_dir, &literal_cache, &instance.platform)
	command_args := build_npm_command_args(none, &directory, &cache, none, none, proxy, subcommand, args, mut host)!
	return NpmCommand{path: npm, args: command_args, env: npm_command_env(&instance.node, &instance.platform, mut host)!, current_dir: directory}
}

fn (instance &RuntimeInstance) attempt(directory ?&string, proxy ?&ProxyUrl, subcommand &string, args &[]string, mut host Host) !CommandOutput {
	command := instance.npm_command(directory, proxy, subcommand, args, mut host)!
	return host.execute(command)
}

pub fn (instance &RuntimeInstance) run_npm_subcommand(directory ?&string, proxy ?&ProxyUrl, subcommand &string, args &[]string, mut host Host) !CommandOutput {
	if instance.kind == .unavailable { return error(instance.unavailable_error()) }
	output := instance.attempt(directory, proxy, subcommand, args, mut host) or {
		if instance.kind != .managed { return err }
		instance.attempt(directory, proxy, subcommand, args, mut host) or { return error('failed to launch npm subcommand ${*subcommand} subcommand\nerr: ${err}') }
	}
	if !output.success { return error('failed to execute npm ${*subcommand} subcommand:\nstdout: "${lossy_utf8(&output.stdout)}"\nstderr: "${lossy_utf8(&output.stderr)}"') }
	return output
}

pub fn (instance &RuntimeInstance) npm_package_installed_version(directory &string, name &string, mut host Host) !OptionalVersion {
	if instance.kind == .unavailable { return error(instance.unavailable_error()) }
	node_modules := native_join(directory, &literal_node_modules, &instance.platform)
	return read_package_installed_version(node_modules, name, mut host)
}

fn clone_optional_string(value ?&string) ?string { if text := value { return text.clone() }; return none }
