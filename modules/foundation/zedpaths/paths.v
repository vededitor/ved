module zedpaths

import os
import sync.arc

// Paths to locations used by Zed. Source comments are in source_comments.v.
// Rust's process-global OnceLocks are an explicit application-owned Paths value.
// Cached immutable path strings use Arc leases: a returned path remains valid
// after the Paths owner drops, without manufacturing a 'static borrow.
pub const editorconfig_name = '.editorconfig'
pub const app_name = 'Zed'
pub const app_name_lowercase = 'zed'
pub const global_agents_file_display_unix = '~/.config/zed/AGENTS.md'
pub const global_agents_file_display_windows = '%APPDATA%\\Zed\\AGENTS.md'

pub enum Platform {
	macos
	linux
	freebsd
	windows
	other
}

pub struct Environment implements IClone {
pub mut:
	platform     Platform
	home         string
	variables    map[string]string
	config       ?string
	data_local   ?string
	data_roaming ?string
	state        ?string
	cache        ?string
}

pub struct FileSystem {
pub:
	create_dir_all          fn (path &string) !       = create_dir_all
	canonicalize            fn (path &string) !string = canonicalize
	exists                  fn (path &string) bool    = exists
	gitconfig_excludes_path fn () ?string             = missing_gitconfig_excludes_path
}

fn create_dir_all(path &string) ! { os.mkdir_all(*path)! }

fn canonicalize(path &string) !string {
	if !os.exists(*path) { return error('path does not exist') }
	result := os.real_path(*path)
	if !os.is_abs_path(result) { return error('canonical path is not absolute') }
	return result
}

fn exists(path &string) bool { return os.exists(*path) }

fn missing_gitconfig_excludes_path() ?string {
	panic('ignore::gitignore::gitconfig_excludes_path adapter is unavailable')
}

pub struct Paths {
pub mut:
	environment Environment
mut:
	fs                    FileSystem
	custom_data           arc.Arc[string]
	has_custom_data       bool
	cached                map[string]arc.Arc[string]
	gitignore_initialized bool
	gitignore             ?string
}

pub fn new_paths(environment Environment, fs FileSystem) Paths {
	assert app_name.len > 0
	for byte in app_name {
		assert byte >= 0x20 && byte < 128 && byte != `/` && byte != `\\`
	}
	return Paths{ environment: environment, fs: fs, custom_data: arc.new(''.to_owned()) }
}

pub fn system_environment() Environment {
	mut platform := Platform.other
	$if macos {
		platform = .macos
	}
	$if windows {
		platform = .windows
	}
	$if linux {
		platform = .linux
	}
	$if freebsd {
		platform = .freebsd
	}
	return Environment{ platform: platform, home: os.home_dir(), variables: os.environ() }
}

pub fn home_dir(paths &Paths) string { return paths.environment.home.clone() }

pub fn (paths &Paths) separator() string {
	return if paths.environment.platform == .windows { '\\' } else { '/' }
}

fn join_path(base &string, child &string, platform Platform) string {
	separator := if platform == .windows { '\\' } else { '/' }
	mut tail := child.clone()
	if platform == .windows { tail = tail.replace('/', '\\') }
	if tail.starts_with(separator) || (platform == .windows && tail.len >= 2 && tail[1] == `:`) {
		return tail
	}
	if base.len == 0 { return tail }
	if base.ends_with('/') || (platform == .windows && base.ends_with('\\')) { return *base + tail }
	return *base + separator + tail
}

fn (paths &Paths) join(base &string, child string) string {
	return join_path(base, &child, paths.environment.platform)
}

fn (paths &Paths) home_join(child string) string {
	return paths.join(&paths.environment.home, child)
}

fn (mut paths Paths) store(key string, value string) arc.Arc[string] {
	owned := arc.new(value)
	paths.cached[key] = owned.clone()
	return owned
}

fn (paths &Paths) directory(kind string) !string {
	env := &paths.environment
	match kind {
		'config' {
			if value := env.config { return value.clone() }
		}
		'data_local' {
			if value := env.data_local { return value.clone() }
		}
		'data_roaming' {
			if value := env.data_roaming { return value.clone() }
		}
		'state' {
			if value := env.state { return value.clone() }
		}
		'cache' {
			if value := env.cache { return value.clone() }
		}
		else { return error('unknown directory kind') }
	}
	if env.platform == .windows {
		name := if kind in ['config', 'data_roaming'] { 'APPDATA' } else { 'LOCALAPPDATA' }
		value := env.variables[name] or { return error('failed to determine ${name} directory') }
		return value.clone()
	}
	if env.platform == .macos {
		return paths.home_join(if kind == 'cache' {
			'Library/Caches'
		} else {
			'Library/Application Support'
		})
	}
	name := match kind {
		'config' { 'XDG_CONFIG_HOME' }
		'data_local', 'data_roaming' { 'XDG_DATA_HOME' }
		'state' { 'XDG_STATE_HOME' }
		else { 'XDG_CACHE_HOME' }
	}
	if value := env.variables[name] {
		// dirs follows XDG only for absolute paths; Flatpak overrides below do not.
		if value.starts_with('/') { return value.clone() }
	}
	if env.home.len == 0 { return error('failed to determine ${name} directory') }
	return paths.home_join(match kind {
		'config' { '.config' }
		'data_local', 'data_roaming' { '.local/share' }
		'state' { '.local/state' }
		else { '.cache' }
	})
}

fn sanitize_windows_path(value &string) string {
	if value.starts_with('\\\\?\\UNC\\') { return '\\\\' + (*value)[8..] }
	if value.starts_with('\\\\?\\') { return (*value)[4..] }
	return value.clone()
}

pub fn (mut paths Paths) set_custom_data_dir(dir &string) !arc.Arc[string] {
	if 'data' in paths.cached || 'config' in paths.cached {
		return error('set_custom_data_dir called after data_dir or config_dir was initialized')
	}
	if paths.has_custom_data { return paths.custom_data.clone() }
	paths.fs.create_dir_all(dir) or { return error('failed to create custom data directory: ' + err.msg()) }
	canonical := paths.fs.canonicalize(dir) or { return error("failed to canonicalize custom data directory's path to an absolute path: " + err.msg()) }
	value := if paths.environment.platform == .windows {
		sanitize_windows_path(&canonical)
	} else {
		canonical.clone()
	}
	owned := arc.new(value)
	paths.custom_data = owned.clone()
	paths.has_custom_data = true
	return owned
}

pub fn (mut paths Paths) config_dir() !arc.Arc[string] {
	if cached := paths.cached['config'] { return cached.clone() }
	if paths.has_custom_data {
		return paths.store('config', paths.join(paths.custom_data.get(), 'config'))
	}
	platform := paths.environment.platform
	base := if platform == .windows {
		paths.directory('config')!
	} else if platform in [.linux, .freebsd] {
		if value := paths.environment.variables['FLATPAK_XDG_CONFIG_HOME'] {
			value.clone()
		} else {
			paths.directory('config')!
		}
	} else {
		paths.home_join('.config')
	}
	name := if platform == .windows { app_name } else { app_name_lowercase }
	return paths.store('config', paths.join(&base, name))
}

pub fn (mut paths Paths) data_dir() !arc.Arc[string] {
	if cached := paths.cached['data'] { return cached.clone() }
	if paths.has_custom_data { return paths.store('data', paths.custom_data.get().clone()) }
	platform := paths.environment.platform
	mut base := ''
	match platform {
		.macos { base = paths.home_join('Library/Application Support') }
		.linux, .freebsd {
			if value := paths.environment.variables['FLATPAK_XDG_DATA_HOME'] {
				base = value.clone()
			} else {
				base = paths.directory('data_local')!
			}
		}
		.windows { base = paths.directory('data_local')! }
		.other {
			config := paths.config_dir()!
			return paths.store('data', config.get().clone())
		}
	}

	return paths.store('data', paths.join(&base, if platform in [.linux, .freebsd] {
		app_name_lowercase
	} else {
		app_name
	}))
}

pub fn (mut paths Paths) state_dir() !arc.Arc[string] {
	if cached := paths.cached['state'] { return cached.clone() }
	platform := paths.environment.platform
	base := if platform == .macos {
		paths.home_join('.local/state')
	} else if platform in [.linux, .freebsd] {
		if value := paths.environment.variables['FLATPAK_XDG_STATE_HOME'] {
			value.clone()
		} else {
			paths.directory('state')!
		}
	} else {
		paths.directory('data_local')!
	}
	return paths.store('state', paths.join(&base, if platform in [.linux, .freebsd] {
		app_name_lowercase
	} else {
		app_name
	}))
}

pub fn (mut paths Paths) temp_dir() !arc.Arc[string] {
	if cached := paths.cached['temp'] { return cached.clone() }
	platform := paths.environment.platform
	base := if platform in [.macos, .windows] {
		paths.directory('cache')!
	} else if platform in [.linux, .freebsd] {
		if value := paths.environment.variables['FLATPAK_XDG_CACHE_HOME'] {
			value.clone()
		} else {
			paths.directory('cache')!
		}
	} else {
		paths.home_join('.cache')
	}
	return paths.store('temp', paths.join(&base, if platform in [.macos, .windows] {
		app_name
	} else {
		app_name_lowercase
	}))
}

pub fn (mut paths Paths) logs_dir() !arc.Arc[string] {
	if cached := paths.cached['logs'] { return cached.clone() }
	if paths.environment.platform == .macos {
		base := paths.home_join('Library/Logs')
		return paths.store('logs', paths.join(&base, app_name))
	}
	data := paths.data_dir()!
	return paths.store('logs', paths.join(data.get(), 'logs'))
}

pub fn (mut paths Paths) prompts_dir() !arc.Arc[string] {
	if cached := paths.cached['prompts'] { return cached.clone() }
	base := if paths.environment.platform == .macos {
		paths.config_dir()!
	} else {
		paths.data_dir()!
	}
	return paths.store('prompts', paths.join(base.get(), 'prompts'))
}

pub fn (mut paths Paths) prompt_overrides_dir(repo_path ?string) !string {
	if repo := repo_path {
		dev_path := paths.join(&repo, 'assets/prompts')
		if paths.fs.exists(&dev_path) { return dev_path }
	}
	if cached := paths.cached['prompt_overrides'] { return cached.get().clone() }
	base := if paths.environment.platform == .macos {
		paths.config_dir()!
	} else {
		paths.data_dir()!
	}
	cached := paths.store('prompt_overrides', paths.join(base.get(), 'prompt_overrides'))
	return cached.get().clone()
}

pub fn (paths &Paths) global_agents_file_display() string {
	return if paths.environment.platform == .windows {
		global_agents_file_display_windows
	} else {
		global_agents_file_display_unix
	}
}

pub fn (paths &Paths) user_ssh_config_file() string { return paths.home_join('.ssh/config') }

pub fn (paths &Paths) global_ssh_config_file() ?string {
	if paths.environment.platform == .windows { return none }
	return '/etc/ssh/ssh_config'
}

pub fn (mut paths Paths) global_gitignore_path() ?string {
	if !paths.gitignore_initialized {
		paths.gitignore = paths.fs.gitconfig_excludes_path()
		paths.gitignore_initialized = true
	}
	if value := paths.gitignore { return value.clone() }
	return none
}

pub fn (paths &Paths) global_gitignore_path_for_tests() ?string {
	return paths.home_join('.config/git/ignore')
}

pub fn (paths &Paths) vscode_user_data_paths() []string {
	products := ['Code', 'Code - Insiders', 'Code - OSS', 'VSCodium', 'VSCodium - Insiders', 'Code Dev',
		'Code - OSS Dev', 'code-oss-dev']
	mut result := []string{}
	if portable := paths.environment.variables['VSCODE_PORTABLE'] {
		result << paths.join(&portable, 'user-data')
	}
	if appdata := paths.environment.variables['VSCODE_APPDATA'] {
		for product in products { result << paths.join(&appdata, product.clone()) }
	}
	for product in products { paths.add_vscode_user_data_paths(mut result, &product) }
	return result
}

pub fn (paths &Paths) cursor_user_data_paths() []string {
	mut result := []string{}
	product := 'Cursor'
	paths.add_vscode_user_data_paths(mut result, &product)
	return result
}

pub fn (paths &Paths) add_vscode_user_data_paths(mut result []string, product_name &string) {
	match paths.environment.platform {
		.macos {
			base := paths.home_join('Library/Application Support')
			result << paths.join(&base, product_name.clone())
		}
		.windows {
			if base := paths.directory('data_local') {
				result << paths.join(&base, product_name.clone())
			}
			if base := paths.directory('data_roaming') {
				result << paths.join(&base, product_name.clone())
			}
		}
		else {
			base := paths.directory('config') or { paths.home_join('.config') }
			result << paths.join(&base, product_name.clone())
		}
	}
}

pub fn (paths &Paths) vscode_settings_file_paths() []string {
	mut result := []string{}
	for path in paths.vscode_user_data_paths() { result << paths.join(&path, 'User/settings.json') }
	return result
}

pub fn (paths &Paths) cursor_settings_file_paths() []string {
	mut result := []string{}
	for path in paths.cursor_user_data_paths() { result << paths.join(&path, 'User/settings.json') }
	return result
}
