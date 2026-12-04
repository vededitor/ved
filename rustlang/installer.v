// SPDX-License-Identifier: GPL-3.0-or-later
module rustlang

import os

pub fn name() string { return server_name }

pub fn disk_based_diagnostic_sources() []string { return ['rustc'] }

pub fn disk_based_diagnostics_progress_token() string { return 'rust-analyzer/flycheck' }

pub fn (adapter &Adapter) asset_kind() AssetKind {
	return if adapter.platform == .windows { AssetKind.zip } else { AssetKind.gz }
}

pub fn build_arch_server_name_linux(musl bool) string {
	return if musl { 'unknown-linux-musl' } else { 'unknown-linux-gnu' }
}

pub fn (adapter &Adapter) build_asset_name() string {
	arch_server := match adapter.platform {
		.macos { 'apple-darwin' }
		.linux { build_arch_server_name_linux(adapter.musl) }
		.freebsd { 'unknown-freebsd' }
		.windows { 'pc-windows-msvc' }
	}
	extension := match adapter.asset_kind() {
		.tar_gz { 'tar.gz' }
		.tar_bz2 { 'tar.bz2' }
		.gz { 'gz' }
		.zip { 'zip' }
	}
	return server_name + '-' + adapter.architecture + '-' + arch_server + '.' + extension
}

pub fn (adapter &Adapter) workspace_has_rust_toolchain_override() bool {
	for file in ['rust-toolchain.toml', 'rust-toolchain'] {
		path := call(&adapter.host, &Request{ op: .resolve_relative_path, path: file.clone() }) or { continue }
		reply := call(&adapter.host, &Request{ op: .metadata, path: path.text.clone() }) or { continue }
		if reply.metadata_status == .found { return true }
	}
	return false
}

pub fn (adapter &Adapter) rustup_rust_analyzer_for_worktree() ?string {
	if !adapter.workspace_has_rust_toolchain_override() { return none }
	rustup := call(&adapter.host, &Request{ op: .which, path: 'rustup' }) or { return none }
	if !rustup.present { return none }
	env := call(&adapter.host, &Request{ op: .shell_env }) or { return none }
	root := call(&adapter.host, &Request{ op: .worktree_root }) or { return none }
	output := call(&adapter.host, &Request{
		op:                .exec
		path:              rustup.text.clone()
		args:              ['which', 'rust-analyzer']
		env:               env.env.clone()
		has_env:           true
		stdout_utf8_lossy: true
		text:              root.text.clone()
	}) or {
		native_log(&adapter.host, 'debug', 'failed to run rustup which rust-analyzer in ${root.text}: ${err}')
		return none
	}
	if !output.success {
		native_log(&adapter.host, 'debug', 'failed to locate rust-analyzer through rustup in ${root.text}: ${output.stderr}')
		return none
	}
	path := trim_rust(&output.text)
	if path.len == 0 { return none }
	return path
}

pub fn (adapter &Adapter) check_if_user_installed() ?Binary {
	env := call(&adapter.host, &Request{ op: .shell_env }) or { return none }
	if path := adapter.rustup_rust_analyzer_for_worktree() {
		if _ := call(&adapter.host, &Request{
			op:      .try_exec
			path:    path.clone()
			args:    ['--help']
			has_env: true
			env:     env.env.clone()
		}) {
			native_log(&adapter.host, 'debug', 'found rust-analyzer in rustup toolchain override')
			return Binary{ path: path.clone(), has_env: true, env: env.env.clone() }
		}
	}
	path := call(&adapter.host, &Request{ op: .which, path: server_name }) or { return none }
	if !path.present { return none }
	// ~/.cargo/bin/rust-analyzer is often a broken symlink to /usr/bin/rust-analyzer.
	// Execute --help before accepting a binary found in PATH.
	native_log(&adapter.host, 'debug', 'found rust-analyzer in PATH. trying to run rust-analyzer --help')
	_ = call(&adapter.host, &Request{
		op:      .try_exec
		path:    path.text.clone()
		args:    ['--help']
		has_env: true
		env:     env.env.clone()
	}) or {
		native_log(&adapter.host, 'debug', 'failed to run rust-analyzer after detecting it in PATH: binary: ${path.text}: ${err}')
		return none
	}
	return Binary{ path: path.text.clone(), has_env: true, env: env.env.clone() }
}

pub fn (adapter &Adapter) fetch_latest_server_version(pre_release bool) !BinaryVersion {
	reply := call(&adapter.host, &Request{
		op:             .latest_release
		path:           'rust-lang/rust-analyzer'
		require_assets: true
		pre_release:    pre_release
	})!
	asset_name := adapter.build_asset_name()
	for asset in reply.release.assets {
		if asset.name == asset_name {
			return BinaryVersion{
				name:   reply.release.tag_name.clone()
				url:    asset.url.clone()
				digest: asset.digest.clone()
			}
		}
	}
	return error('no asset found matching `"${asset_name}"`')
}

fn server_path(destination &string, kind AssetKind) string {
	return match kind {
		.tar_gz, .tar_bz2, .gz { destination.clone() } // Tar and gzip extract in place.
		.zip { os.join_path(*destination, 'rust-analyzer.exe') } // Zip contains an .exe.
	}
}

fn metadata_path(destination &string) string {
	basename := os.file_name(*destination)
	dot := basename.last_index('.') or { -1 }
	// Path::with_extension replaces an existing trailing dot as well.
	if dot > 0 {
		return (*destination)[..destination.len - basename.len + dot] + '.metadata'
	}
	return *destination + '.metadata'
}

pub fn (adapter &Adapter) fetch_server_binary(version BinaryVersion, container_dir string) !Binary {
	destination := os.join_path(container_dir, 'rust-analyzer-' + version.name)
	path := server_path(&destination, adapter.asset_kind())
	metadata_file := metadata_path(&destination)
	if metadata := call(&adapter.host, &Request{ op: .read_binary_metadata, path: metadata_file.clone() }) {
		if metadata.present {
			check_digest := !metadata.digest.present || !version.digest.present
				|| metadata.digest.value == version.digest.value
			if check_digest {
				if _ := call(&adapter.host, &Request{ op: .try_exec, path: path.clone(), args: ['--version'] }) {
					return Binary{ path: path.clone() }
				} else {
					native_log(&adapter.host, 'warn', 'Unable to run ${path} asset, redownloading: ${err}')
				}
			} else {
				native_log(&adapter.host, 'info', 'SHA-256 mismatch for ${destination} asset, downloading new asset. Expected: ${version.digest.value}, Got: ${metadata.digest.value}')
			}
		}
	}
	_ = call(&adapter.host, &Request{
		op:         .download
		path:       destination.clone()
		text:       version.url.clone()
		digest:     version.digest.clone()
		asset_kind: adapter.asset_kind()
	})!
	_ = call(&adapter.host, &Request{ op: .make_executable, path: path.clone() })!
	// Native remove_matching awaits cleanup and excludes the newly downloaded destination.
	_ = call(&adapter.host, &Request{ op: .remove_matching, path: container_dir.clone(), text: destination.clone() }) or { Reply{} }
	_ = call(&adapter.host, &Request{
		op:     .write_binary_metadata
		path:   metadata_file.clone()
		digest: version.digest.clone()
		value:  Json{ raw: '{"metadata_version":1}' }
	})!
	return Binary{ path: path.clone() }
}

pub fn (adapter &Adapter) cached_server_binary(container_dir string) ?Binary {
	return get_cached_server_binary(&adapter.host, &container_dir, adapter.asset_kind())
}

pub fn get_cached_server_binary(host &Host, container_dir &string, kind AssetKind) ?Binary {
	entries := call(host, &Request{ op: .read_dir, path: container_dir.clone() }) or {
		native_log(host, 'error', 'Failed to look up cached rust-analyzer binary: ${err}')
		return none
	}
	mut last := Text{}
	for path in entries.paths {
		if os.file_ext(path) == '.metadata' { continue }
		last = Text{ present: true, value: path.clone() }
	}
	if !last.present {
		native_log(host, 'info', 'No cached rust-analyzer binary found')
		return none
	}
	// Tar and gzip extract in place. Zip contains a rust-analyzer.exe child.
	return Binary{ path: server_path(&last.value, kind) }
}
