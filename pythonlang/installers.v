// SPDX-License-Identifier: GPL-3.0-or-later
module pythonlang

pub fn (adapter &Adapter) build_asset_name() !AssetName {
	if adapter.kind !in [.ty, .ruff, .pyrefly] {
		return error('server is not installed from a GitHub archive')
	}
	if adapter.kind == .pyrefly && adapter.host.platform == .freebsd {
		return error('Pyrefly has no upstream FreeBSD asset configuration')
	}
	arch := if adapter.host.architecture == 'x86' {
		'i686'
	} else if adapter.kind == .pyrefly && adapter.host.architecture == 'aarch64' {
		'arm64'
	} else {
		adapter.host.architecture.clone()
	}
	os_name := if adapter.kind == .pyrefly {
		match adapter.host.platform {
			.macos { 'macos' }
			.linux { 'linux' }
			.windows { 'windows' }
			.freebsd { '' }
		}
	} else {
		match adapter.host.platform {
			.macos { 'apple-darwin' }
			.linux { 'unknown-linux-gnu' }
			.windows { 'pc-windows-msvc' }
			.freebsd { 'unknown-freebsd' }
		}
	}
	stem := if adapter.kind == .pyrefly {
		'pyrefly-' + os_name + '-' + arch
	} else {
		adapter.name() + '-' + arch + '-' + os_name
	}
	return AssetName{
		stem: stem.clone()
		name: stem + if adapter.host.platform == .windows {
			'.zip'
		} else {
			'.tar.gz'
		}
		kind: if adapter.host.platform == .windows { .zip } else { .tar_gz }
	}
}

fn server_arguments(kind ServerKind) []string {
	return match kind {
		.ty, .ruff { ['server'] }
		.pyrefly { ['lsp'] }
		.pyright, .basedpyright { ['--stdio'] }
		.pylsp { []string{} }
	}
}

fn node_relative_path(kind ServerKind) string { return kind.str() + '/langserver.index.js' }

fn node_server_path(kind ServerKind) string { return 'node_modules/' + node_relative_path(kind) }

fn shell_environment(host &Host) !map[string]string {
	reply := call(host, &Request{ op: .shell_env })!
	return reply.env.clone()
}

fn which(host &Host, path string) !Text {
	reply := call(host, &Request{ op: .which, path: path.clone() })!
	return Text{ present: reply.present, value: reply.text.clone() }
}

pub fn (adapter &Adapter) fetch_latest_server_version() !BinaryVersion {
	if adapter.kind == .pylsp { return BinaryVersion{} }
	if adapter.kind in [.pyright, .basedpyright] {
		reply := call(&adapter.host, &Request{ op: .npm_latest, server: adapter.kind, text: adapter.name() })!
		return BinaryVersion{ name: reply.text.clone() }
	}
	repository := if adapter.kind == .pyrefly {
		'facebook/pyrefly'
	} else {
		'astral-sh/' + adapter.name()
	}
	release := call(&adapter.host, &Request{ op: .latest_release, text: repository.clone(), pre_release: false, require_assets: true })!
	asset_name := adapter.build_asset_name()!
	for asset in release.release.assets {
		if asset.name == asset_name.name {
			return BinaryVersion{ name: release.release.tag_name.clone(), url: asset.url.clone(), digest: asset.digest.clone() }
		}
	}
	return error('no asset found matching `' + asset_name.name + '`')
}

fn check_native_user_installed(adapter &Adapter, toolchain &Toolchain) !Binary {
	mut candidates := []string{}
	if toolchain.present && toolchain.language_name == 'Python' {
		parent := path_parent(&adapter.host, toolchain.path.clone())!
		if parent.present {
			candidates << path_join(&adapter.host, parent.value.clone(), adapter.name())!
		}
	}
	candidates << adapter.name()
	for candidate in candidates {
		found := which(&adapter.host, candidate.clone())!
		if found.present {
			env := shell_environment(&adapter.host)!
			return Binary{ present: true, path: found.value.clone(), has_env: true, env: env.clone(), arguments: server_arguments(adapter.kind) }
		}
	}
	return Binary{}
}

fn check_node_user_installed(adapter &Adapter) !Binary {
	found := which(&adapter.host, adapter.name() + '-langserver')!
	if found.present {
		env := shell_environment(&adapter.host)!
		return Binary{ present: true, path: found.value.clone(), has_env: true, env: env.clone(), arguments: ['--stdio'] }
	}
	// This intentionally preserves source's delegate.which("node") fallback.
	node := which(&adapter.host, 'node')!
	if !node.present { return Binary{} }
	installed := call(&adapter.host, &Request{ op: .npm_installed, server: adapter.kind, text: adapter.name() }) or {
		log_message(&adapter.host, 'error', err.msg())
		return Binary{}
	}
	if !installed.present { return Binary{} }
	path := path_join(&adapter.host, installed.text.clone(), node_relative_path(adapter.kind))!
	env := shell_environment(&adapter.host)!
	return Binary{
		present:   true
		path:      node.value.clone()
		has_env:   true
		env:       env.clone()
		arguments: [
			path.clone(),
			'--stdio',
		]
	}
}

fn validate_binary(host &Host, binary &Binary, message string) bool {
	call(host, &Request{ op: .try_exec, binary: binary.clone() }) or {
		log_message(host, 'warn', message + ': ' + err.msg())
		return false
	}
	return true
}

fn check_pylsp_user_installed(adapter &Adapter, toolchain &Toolchain) !Binary {
	found := which(&adapter.host, 'pylsp')!
	if found.present {
		env := shell_environment(&adapter.host)!
		check := Binary{ present: true, path: found.value.clone(), has_env: true, env: env.clone(), arguments: ['--version'] }
		if !validate_binary(&adapter.host, &check, 'failed to validate user-installed pylsp at ' + found.value) {
			return Binary{}
		}
		return Binary{ present: true, path: found.value.clone(), has_env: true, env: env.clone() }
	}
	if !toolchain.present { return Binary{} }
	parent := path_parent(&adapter.host, toolchain.path.clone())!
	if !parent.present { return Binary{} }
	path := path_join(&adapter.host, parent.value.clone(), 'pylsp')!
	if !path_exists(&adapter.host, path.clone(), false, false)! { return Binary{} }
	check := Binary{
		present:   true
		path:      toolchain.path.clone()
		arguments: [
			path.clone(),
			'--version',
		]
	}
	if !validate_binary(&adapter.host, &check, 'failed to validate toolchain pylsp at ' + path) {
		return Binary{}
	}
	return Binary{ present: true, path: toolchain.path.clone(), arguments: [path.clone()] }
}

pub fn (adapter &Adapter) check_if_user_installed(toolchain &Toolchain) !Binary {
	return match adapter.kind {
		.ty, .ruff, .pyrefly { check_native_user_installed(adapter, toolchain)! }
		.pyright, .basedpyright { check_node_user_installed(adapter)! }
		.pylsp { check_pylsp_user_installed(adapter, toolchain)! }
	}
}

fn native_binary_path(adapter &Adapter, destination string) !string {
	if adapter.host.platform == .windows {
		return path_join(&adapter.host, destination.clone(), adapter.name() + '.exe')
	}
	if adapter.kind == .pyrefly { return path_join(&adapter.host, destination.clone(), 'pyrefly') }
	asset := adapter.build_asset_name()!
	directory := path_join(&adapter.host, destination.clone(), asset.stem.clone())!
	return path_join(&adapter.host, directory.clone(), adapter.name())
}

fn fetch_native_binary(adapter &Adapter, version &BinaryVersion, container string) !Binary {
	destination := path_join(&adapter.host, container.clone(), adapter.name() + '-' + version.name)!
	if adapter.kind in [.ty, .pyrefly] {
		call(&adapter.host, &Request{ op: .make_dirs, path: destination.clone() })!
	}
	server_path := native_binary_path(adapter, destination.clone())!
	binary := Binary{ present: true, path: server_path.clone(), arguments: server_arguments(adapter.kind) }
	meta_path := call(&adapter.host, &Request{ op: .path_with_extension, path: destination.clone(), text: 'metadata' })!
	metadata_reply := call(&adapter.host, &Request{ op: .read_metadata, path: meta_path.text.clone() }) or { Reply{} }
	metadata := metadata_reply.metadata.clone()
	if metadata.present {
		mut validate := true
		if metadata.digest.present && version.digest.present && metadata.digest.value != version.digest.value {
			validate = false
			log_message(&adapter.host, 'info', 'SHA-256 mismatch for ' + destination + ' asset, downloading new asset. Expected: ' + version.digest.value + ', Got: ' + metadata.digest.value)
		}
		if validate {
			check := Binary{ present: true, path: server_path.clone(), arguments: ['--version'] }
			if validate_binary(&adapter.host, &check, 'Unable to run ' + server_path + ' asset, redownloading') {
				return binary.clone()
			}
		}
	}
	asset := adapter.build_asset_name()!
	call(&adapter.host, &Request{ op: .download, path: destination.clone(), text: version.url.clone(), version: version.clone(), asset_kind: asset.kind })!
	call(&adapter.host, &Request{ op: .make_executable, path: server_path.clone() })!
	// remove_matching handles and logs failures in the sibling utility.
	call(&adapter.host, &Request{ op: .remove_except, path: container.clone(), other_path: destination.clone() })!
	call(&adapter.host, &Request{ op: .write_metadata, path: meta_path.text.clone(), metadata: Metadata{ present: true, version: 1, digest: version.digest.clone() } })!
	return binary.clone()
}

fn fetch_node_binary(adapter &Adapter, container string) !Binary {
	server_path := path_join(&adapter.host, container.clone(), node_server_path(adapter.kind))!
	call(&adapter.host, &Request{ op: .npm_install, server: adapter.kind, path: container.clone(), args: [adapter.name()] })!
	env := shell_environment(&adapter.host)!
	node := call(&adapter.host, &Request{ op: .node_binary })!
	return Binary{
		present:   true
		path:      node.text.clone()
		has_env:   true
		env:       env.clone()
		arguments: [
			server_path.clone(),
			'--stdio',
		]
	}
}

pub fn (adapter &Adapter) fetch_server_binary(version &BinaryVersion, container string) !Binary {
	return match adapter.kind {
		.ty, .ruff, .pyrefly { fetch_native_binary(adapter, version, container.clone())! }
		.pyright, .basedpyright { fetch_node_binary(adapter, container.clone())! }
		.pylsp { fetch_pylsp_binary(&adapter.host)! }
	}
}

pub fn (adapter &Adapter) check_if_version_installed(version &BinaryVersion, container string) !Binary {
	if adapter.kind !in [.pyright, .basedpyright] {
		return error('version-installed override exists only for npm Python servers')
	}
	server_path := path_join(&adapter.host, container.clone(), node_server_path(adapter.kind))!
	check := call(&adapter.host, &Request{ op: .npm_should_install, server: adapter.kind, path: server_path.clone(), other_path: container.clone(), text: adapter.name(), version: version.clone() })!
	if check.success { return Binary{} }
	env := shell_environment(&adapter.host)!
	node := call(&adapter.host, &Request{ op: .node_binary }) or { return Binary{} }
	return Binary{
		present:   true
		path:      node.text.clone()
		has_env:   true
		env:       env.clone()
		arguments: [
			server_path.clone(),
			'--stdio',
		]
	}
}

pub fn (adapter &Adapter) get_cached_server_binary(container string) !Binary {
	if adapter.kind !in [.pyright, .basedpyright] {
		return error('get_cached_server_binary is an npm-only helper')
	}
	path := path_join(&adapter.host, container.clone(), node_server_path(adapter.kind))!
	if !path_exists(&adapter.host, path.clone(), false, false)! {
		log_message(&adapter.host, 'error', 'missing executable in directory ' + path)
		return Binary{}
	}
	node := call(&adapter.host, &Request{ op: .node_binary }) or {
		log_message(&adapter.host, 'error', err.msg())
		return Binary{}
	}
	return Binary{ present: true, path: node.text.clone(), arguments: [path.clone(), '--stdio'] }
}

fn cached_native_binary(adapter &Adapter, container string) !Binary {
	entries := call(&adapter.host, &Request{ op: .read_dir, path: container.clone() })!
	mut last := Text{}
	for entry in entries.strings {
		extension := path_leaf(&adapter.host, .path_extension, entry.clone())!
		if extension.present && extension.value == 'metadata' { continue }
		last = Text{ present: true, value: entry.clone() }
	}
	if !last.present { return error('no cached binary') }
	path := native_binary_path(adapter, last.value.clone())!
	return Binary{ present: true, path: path.clone(), arguments: server_arguments(adapter.kind) }
}

pub fn (mut adapter Adapter) cached_server_binary(container string) !Binary {
	if adapter.kind in [.pyright, .basedpyright] {
		binary := adapter.get_cached_server_binary(container.clone())!
		if !binary.present { return Binary{} }
		env := shell_environment(&adapter.host)!
		return Binary{ present: true, path: binary.path.clone(), has_env: true, env: env.clone(), arguments: binary.arguments.clone() }
	}
	if adapter.kind == .pylsp {
		venv := adapter.base_venv() or { return Binary{} }
		directory := path_join(&adapter.host, venv.clone(), binary_dir(&adapter.host))!
		path := path_join(&adapter.host, directory.clone(), 'pylsp')!
		found := which(&adapter.host, path.clone())!
		if !found.present { return Binary{} }
		return Binary{ present: true, path: path.clone() }
	}
	return cached_native_binary(&adapter, container.clone()) or {
		log_message(&adapter.host, 'error', err.msg())
		Binary{}
	}
}

fn server_command_with_guard(adapter &Adapter, guard CachedBinaryGuard) !Reply {
	// Named owned request storage releases the cloned lease before this helper
	// returns; the consumed unique guard then drops before schema process startup.
	request := Request{ op: .language_server_command, server: .ruff, owners: [guard.native.clone()], allow_path_lookup: true, allow_binary_download: false, pre_release: false }
	reply := call(&adapter.host, &request)!
	return reply
}

pub fn (adapter &Adapter) initialization_options_schema(cached_guard CachedBinaryGuard) !OptionalJson {
	if adapter.kind != .ruff { return error('only Ruff implements this schema provider') }
	binary := server_command_with_guard(adapter, cached_guard) or { return OptionalJson{} }
	if !binary.binary.present { return OptionalJson{} }
	output := call(&adapter.host, &Request{
		op:   .process
		path: binary.binary.path.clone()
		args: [
			'config',
			'--output-format',
			'json',
		]
	}) or {
		log_message(&adapter.host, 'debug', 'failed to execute Ruff schema command: ' + err.msg())
		return OptionalJson{}
	}
	if !output.success { return OptionalJson{} }
	raw := json_parse(&output.text) or {
		log_message(&adapter.host, 'debug', "failed to parse ruff's JSON schema output: " + err.msg())
		return OptionalJson{}
	}
	return OptionalJson{ present: true, value: convert_ruff_schema(&raw) }
}
