// vtest vflags: -ownership
module zedpaths

import sync.arc

fn test_linux_xdg_defaults_and_cached_shared_paths() {
	mut paths := new_paths(Environment{ platform: .linux, home: '/home/me'.to_owned() }, FileSystem{})
	data := paths.data_dir() or { panic(err) }
	assert *data.get() == '/home/me/.local/share/zed'
	second := paths.data_dir() or { panic(err) }
	assert arc.ptr_eq(&data, &second)
	assert *(paths.config_dir() or { panic(err) }).get() == '/home/me/.config/zed'
	assert *(paths.state_dir() or { panic(err) }).get() == '/home/me/.local/state/zed'
	assert *(paths.temp_dir() or { panic(err) }).get() == '/home/me/.cache/zed'
	paths.environment.variables['XDG_DATA_HOME'] = '/changed'.to_owned()
	assert *(paths.data_dir() or { panic(err) }).get() == '/home/me/.local/share/zed'
}

fn test_flatpak_overrides_and_relative_xdg_is_ignored() {
	mut paths := new_paths(Environment{
		platform:  .freebsd
		home:      '/h'.to_owned()
		variables: {
			'FLATPAK_XDG_CONFIG_HOME': 'relative'
			'FLATPAK_XDG_DATA_HOME':   '/data'
			'FLATPAK_XDG_STATE_HOME':  '/state'
			'FLATPAK_XDG_CACHE_HOME':  '/cache'
		}
	}, FileSystem{})
	assert *(paths.config_dir() or { panic(err) }).get() == 'relative/zed'
	assert *(paths.data_dir() or { panic(err) }).get() == '/data/zed'
	assert *(paths.state_dir() or { panic(err) }).get() == '/state/zed'
	assert *(paths.temp_dir() or { panic(err) }).get() == '/cache/zed'
	mut relative := new_paths(Environment{
		platform:  .linux
		home:      '/h'.to_owned()
		variables: {
			'XDG_CONFIG_HOME': 'relative'
		}
	}, FileSystem{})
	assert *(relative.config_dir() or { panic(err) }).get() == '/h/.config/zed'
}

fn test_macos_and_windows_paths() {
	mut mac := new_paths(Environment{ platform: .macos, home: '/Users/me'.to_owned() }, FileSystem{})
	assert *(mac.data_dir() or { panic(err) }).get() == '/Users/me/Library/Application Support/Zed'
	assert *(mac.logs_dir() or { panic(err) }).get() == '/Users/me/Library/Logs/Zed'
	assert *(mac.prompts_dir() or { panic(err) }).get() == '/Users/me/.config/zed/prompts'
	mut windows := new_paths(Environment{
		platform:  .windows
		home:      'C:\\Users\\me'.to_owned()
		variables: {
			'APPDATA':      'C:\\Roaming'
			'LOCALAPPDATA': 'C:\\Local'
		}
	}, FileSystem{})
	assert *(windows.config_dir() or { panic(err) }).get() == 'C:\\Roaming\\Zed'
	assert *(windows.data_dir() or { panic(err) }).get() == 'C:\\Local\\Zed'
	assert windows.global_ssh_config_file() == none
	assert windows.global_agents_file_display() == '%APPDATA%\\Zed\\AGENTS.md'
}

fn fake_create(path &string) ! {
	assert path.len > 0
}

fn fake_canonical(_ &string) !string { return '/canonical/custom'.to_owned() }

fn windows_canonical(_ &string) !string { return '\\\\?\\C:\\custom'.to_owned() }

fn fake_exists(path &string) bool { return *path == '/repo/assets/prompts' }

fn test_custom_data_once_initialization_and_guard() {
	fs := FileSystem{ create_dir_all: fake_create, canonicalize: fake_canonical }
	mut paths := new_paths(Environment{ platform: .linux, home: '/h'.to_owned() }, fs)
	input := 'relative'
	first := paths.set_custom_data_dir(&input) or { panic(err) }
	second := paths.set_custom_data_dir(&input) or { panic(err) }
	assert arc.ptr_eq(&first, &second)
	assert *(paths.config_dir() or { panic(err) }).get() == '/canonical/custom/config'
	assert *(paths.data_dir() or { panic(err) }).get() == '/canonical/custom'
	if _ := paths.set_custom_data_dir(&input) {
		assert false
	} else {
		assert err.msg().contains('after data_dir')
	}
	mut windows := new_paths(Environment{ platform: .windows, home: 'C:\\h'.to_owned() }, FileSystem{ create_dir_all: fake_create, canonicalize: windows_canonical })
	assert *(windows.set_custom_data_dir(&input) or { panic(err) }).get() == 'C:\\custom'
}

fn test_all_derived_filenames_and_relative_constants() {
	mut p := new_paths(Environment{ platform: .linux, home: '/h'.to_owned() }, FileSystem{})
	assert *(p.agents_file() or { panic(err) }).get() == '/h/.config/zed/AGENTS.md'
	assert *(p.log_file() or { panic(err) }).get() == '/h/.local/share/zed/logs/Zed.log'
	assert *(p.old_log_file() or { panic(err) }).get() == '/h/.local/share/zed/logs/Zed.log.old'
	assert *(p.remote_extensions_uploads_dir() or { panic(err) }).get() == '/h/.local/share/zed/remote_extensions/uploads'
	assert *(p.settings_backup_file() or { panic(err) }).get() == '/h/.config/zed/settings_backup.json'
	assert *(p.debug_scenarios_file() or { panic(err) }).get() == '/h/.config/zed/debug.json'
	assert local_vscode_launch_file_relative_path() == '.vscode/launch.json'
	assert local_tasks_file_relative_path() == '.zed/tasks.json'
	assert remote_server_dir_relative() == '.zed_server'
	assert remote_wsl_server_dir_relative() == '.zed_wsl_server'
	assert p.user_ssh_config_file() == '/h/.ssh/config'
}

fn test_prompt_override_development_fallback() {
	mut p := new_paths(Environment{ platform: .linux, home: '/h'.to_owned() }, FileSystem{ exists: fake_exists })
	assert p.prompt_overrides_dir('/repo') or { panic(err) } == '/repo/assets/prompts'
	assert p.prompt_overrides_dir('/missing') or { panic(err) } == '/h/.local/share/zed/prompt_overrides'
	assert p.prompt_overrides_dir(none) or { panic(err) } == '/h/.local/share/zed/prompt_overrides'
}

fn test_vscode_candidate_order_and_cursor() {
	p := new_paths(Environment{
		platform:  .linux
		home:      '/h'.to_owned()
		variables: {
			'VSCODE_PORTABLE': '/portable'
			'VSCODE_APPDATA':  '/app'
		}
	}, FileSystem{})
	candidates := p.vscode_settings_file_paths()
	assert candidates.len == 17
	assert candidates[0] == '/portable/user-data/User/settings.json'
	assert candidates[1] == '/app/Code/User/settings.json'
	assert candidates[9] == '/h/.config/Code/User/settings.json'
	assert p.cursor_settings_file_paths() == ['/h/.config/Cursor/User/settings.json']
}

fn retained_path() arc.Arc[string] {
	mut p := new_paths(Environment{ platform: .linux, home: '/h'.to_owned() }, FileSystem{})
	return p.database_dir() or { panic(err) }
}

fn expired_path() arc.Weak[string] {
	mut p := new_paths(Environment{ platform: .linux, home: '/h'.to_owned() }, FileSystem{})
	path := p.database_dir() or { panic(err) }
	return path.downgrade()
}

fn test_cache_leases_survive_owner_and_drop_last_reference() {
	path := retained_path()
	assert *path.get() == '/h/.local/share/zed/db'
	assert path.strong_count() == 1
	assert expired_path().upgrade() == none
}
