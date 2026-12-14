// Port of extensions/glsl/src/glsl.rs (rank 1346).
module glslextension

import x.json2

pub enum Architecture {
	aarch64
	x86
	x86_64
}

pub enum Platform {
	mac
	linux
	windows
}

pub enum InstallationStatus {
	checking_for_update
	downloading
}

pub struct Asset {
pub:
	name string
	download_url string
}

pub struct Release {
pub:
	version string
	assets []Asset
}

pub struct Command {
pub:
	command string
	args []string
	env map[string]string
}

// Extension API placeholder. Filesystem operations are scoped to the
// extension's own installation directory by the embedding application.
pub interface ExtensionHost {
mut:
	which(worktree u64, name &string) ?string
	is_file(path &string) bool
	set_installation_status(server_id &string, status InstallationStatus)
	latest_github_release(repository &string, require_assets bool, pre_release bool) !Release
	platform() Platform
	architecture() Architecture
	create_dir_all(path &string) !
	download_zip(url &string, directory &string) !
	make_file_executable(path &string) !
	read_extension_dir() ![]string
	remove_extension_dir(path &string) !
	lsp_settings(worktree u64, name &string) !json2.Any
}

pub struct GlslExtension {
mut:
	cached_binary_path ?string
}

pub fn new() GlslExtension {
	return GlslExtension{}
}

pub fn (mut extension GlslExtension) language_server_binary_path(server_id &string, worktree u64, mut host ExtensionHost) !string {
	if path := host.which(worktree, 'glsl_analyzer') { return path }
	if cached := extension.cached_binary_path {
		if host.is_file(&cached) { return cached.clone() }
	}
	host.set_installation_status(server_id, .checking_for_update)
	release := host.latest_github_release('nolanderc/glsl_analyzer', true, false)!
	platform := host.platform()
	arch := match host.architecture() {
		.aarch64 { 'aarch64' }
		.x86 { 'x86' }
		.x86_64 { 'x86_64' }
	}
	os_name := match platform {
		.mac { 'macos' }
		.linux { 'linux-musl' }
		.windows { 'windows' }
	}
	asset_name := '${arch}-${os_name}.zip'
	mut asset_url := ?string(none)
	for i in 0 .. release.assets.len {
		if release.assets[i].name == asset_name {
			asset_url = release.assets[i].download_url.clone()
			break
		}
	}
	url := asset_url or { return error('no asset found matching "${asset_name}"') }
	version_dir := 'glsl_analyzer-${release.version}'
	host.create_dir_all(&version_dir) or {
		return error('failed to create directory ${version_dir}: ${err.msg()}')
	}
	binary_path := '${version_dir}/bin/glsl_analyzer'
	if !host.is_file(&binary_path) {
		host.set_installation_status(server_id, .downloading)
		host.download_zip(&url, &version_dir) or {
			return error('failed to download file: ${err.msg()}')
		}
		host.make_file_executable(&binary_path)!
		entries := host.read_extension_dir() or {
			return error('failed to list working directory ${err.msg()}')
		}
		for i in 0 .. entries.len {
			if entries[i] != version_dir {
				host.remove_extension_dir(&entries[i]) or {}
			}
		}
	}
	extension.cached_binary_path = binary_path.clone()
	return binary_path
}

pub fn (mut extension GlslExtension) language_server_command(server_id &string, worktree u64, mut host ExtensionHost) !Command {
	path := extension.language_server_binary_path(server_id, worktree, mut host)!
	return Command{command: path}
}

pub fn (extension &GlslExtension) language_server_workspace_configuration(worktree u64, mut host ExtensionHost) json2.Any {
	settings := host.lsp_settings(worktree, 'glsl_analyzer') or { json2.Any(json2.Null{}) }
	return json2.Any({'glsl_analyzer': settings})
}

// The V extension registry constructs the owned extension using new().
