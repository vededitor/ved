module zedpaths

import sync.arc

pub fn (mut paths Paths) hang_traces_dir() !arc.Arc[string] {
	if cached := paths.cached['hang_traces_dir'] { return cached.clone() }
	base := paths.data_dir()!
	return paths.store('hang_traces_dir', paths.join(base.get(), 'hang_traces'))
}

pub fn (mut paths Paths) remote_server_state_dir() !arc.Arc[string] {
	if cached := paths.cached['remote_server_state_dir'] { return cached.clone() }
	base := paths.data_dir()!
	return paths.store('remote_server_state_dir', paths.join(base.get(), 'server_state'))
}

pub fn (mut paths Paths) log_file() !arc.Arc[string] {
	if cached := paths.cached['log_file'] { return cached.clone() }
	base := paths.logs_dir()!
	return paths.store('log_file', paths.join(base.get(), 'Zed.log'))
}

pub fn (mut paths Paths) old_log_file() !arc.Arc[string] {
	if cached := paths.cached['old_log_file'] { return cached.clone() }
	base := paths.logs_dir()!
	return paths.store('old_log_file', paths.join(base.get(), 'Zed.log.old'))
}

pub fn (mut paths Paths) database_dir() !arc.Arc[string] {
	if cached := paths.cached['database_dir'] { return cached.clone() }
	base := paths.data_dir()!
	return paths.store('database_dir', paths.join(base.get(), 'db'))
}

pub fn (mut paths Paths) settings_file() !arc.Arc[string] {
	if cached := paths.cached['settings_file'] { return cached.clone() }
	base := paths.config_dir()!
	return paths.store('settings_file', paths.join(base.get(), 'settings.json'))
}

pub fn (mut paths Paths) global_settings_file() !arc.Arc[string] {
	if cached := paths.cached['global_settings_file'] { return cached.clone() }
	base := paths.config_dir()!
	return paths.store('global_settings_file', paths.join(base.get(), 'global_settings.json'))
}

pub fn (mut paths Paths) settings_backup_file() !arc.Arc[string] {
	if cached := paths.cached['settings_backup_file'] { return cached.clone() }
	base := paths.config_dir()!
	return paths.store('settings_backup_file', paths.join(base.get(), 'settings_backup.json'))
}

pub fn (mut paths Paths) keymap_file() !arc.Arc[string] {
	if cached := paths.cached['keymap_file'] { return cached.clone() }
	base := paths.config_dir()!
	return paths.store('keymap_file', paths.join(base.get(), 'keymap.json'))
}

pub fn (mut paths Paths) keymap_backup_file() !arc.Arc[string] {
	if cached := paths.cached['keymap_backup_file'] { return cached.clone() }
	base := paths.config_dir()!
	return paths.store('keymap_backup_file', paths.join(base.get(), 'keymap_backup.json'))
}

pub fn (mut paths Paths) tasks_file() !arc.Arc[string] {
	if cached := paths.cached['tasks_file'] { return cached.clone() }
	base := paths.config_dir()!
	return paths.store('tasks_file', paths.join(base.get(), 'tasks.json'))
}

pub fn (mut paths Paths) debug_scenarios_file() !arc.Arc[string] {
	if cached := paths.cached['debug_scenarios_file'] { return cached.clone() }
	base := paths.config_dir()!
	return paths.store('debug_scenarios_file', paths.join(base.get(), 'debug.json'))
}

pub fn (mut paths Paths) agents_file() !arc.Arc[string] {
	if cached := paths.cached['agents_file'] { return cached.clone() }
	base := paths.config_dir()!
	return paths.store('agents_file', paths.join(base.get(), 'AGENTS.md'))
}

pub fn (mut paths Paths) extensions_dir() !arc.Arc[string] {
	if cached := paths.cached['extensions_dir'] { return cached.clone() }
	base := paths.data_dir()!
	return paths.store('extensions_dir', paths.join(base.get(), 'extensions'))
}

pub fn (mut paths Paths) remote_extensions_dir() !arc.Arc[string] {
	if cached := paths.cached['remote_extensions_dir'] { return cached.clone() }
	base := paths.data_dir()!
	return paths.store('remote_extensions_dir', paths.join(base.get(), 'remote_extensions'))
}

pub fn (mut paths Paths) remote_extensions_uploads_dir() !arc.Arc[string] {
	if cached := paths.cached['remote_extensions_uploads_dir'] { return cached.clone() }
	base := paths.remote_extensions_dir()!
	return paths.store('remote_extensions_uploads_dir', paths.join(base.get(), 'uploads'))
}

pub fn (mut paths Paths) themes_dir() !arc.Arc[string] {
	if cached := paths.cached['themes_dir'] { return cached.clone() }
	base := paths.config_dir()!
	return paths.store('themes_dir', paths.join(base.get(), 'themes'))
}

pub fn (mut paths Paths) snippets_dir() !arc.Arc[string] {
	if cached := paths.cached['snippets_dir'] { return cached.clone() }
	base := paths.config_dir()!
	return paths.store('snippets_dir', paths.join(base.get(), 'snippets'))
}

pub fn (mut paths Paths) languages_dir() !arc.Arc[string] {
	if cached := paths.cached['languages_dir'] { return cached.clone() }
	base := paths.data_dir()!
	return paths.store('languages_dir', paths.join(base.get(), 'languages'))
}

pub fn (mut paths Paths) debug_adapters_dir() !arc.Arc[string] {
	if cached := paths.cached['debug_adapters_dir'] { return cached.clone() }
	base := paths.data_dir()!
	return paths.store('debug_adapters_dir', paths.join(base.get(), 'debug_adapters'))
}

pub fn (mut paths Paths) external_agents_dir() !arc.Arc[string] {
	if cached := paths.cached['external_agents_dir'] { return cached.clone() }
	base := paths.data_dir()!
	return paths.store('external_agents_dir', paths.join(base.get(), 'external_agents'))
}

pub fn (mut paths Paths) copilot_dir() !arc.Arc[string] {
	if cached := paths.cached['copilot_dir'] { return cached.clone() }
	base := paths.data_dir()!
	return paths.store('copilot_dir', paths.join(base.get(), 'copilot'))
}

pub fn (mut paths Paths) default_prettier_dir() !arc.Arc[string] {
	if cached := paths.cached['default_prettier_dir'] { return cached.clone() }
	base := paths.data_dir()!
	return paths.store('default_prettier_dir', paths.join(base.get(), 'prettier'))
}

pub fn (mut paths Paths) remote_servers_dir() !arc.Arc[string] {
	if cached := paths.cached['remote_servers_dir'] { return cached.clone() }
	base := paths.data_dir()!
	return paths.store('remote_servers_dir', paths.join(base.get(), 'remote_servers'))
}

pub fn remote_server_dir_relative() string { return '.zed_server' }

pub fn remote_wsl_server_dir_relative() string { return '.zed_wsl_server' }

pub fn local_settings_folder_name() string { return '.zed' }

pub fn local_vscode_folder_name() string { return '.vscode' }

pub fn local_settings_file_relative_path() string { return '.zed/settings.json' }

pub fn local_tasks_file_relative_path() string { return '.zed/tasks.json' }

pub fn local_vscode_tasks_file_relative_path() string { return '.vscode/tasks.json' }

pub fn debug_task_file_name() string { return 'debug.json' }

pub fn task_file_name() string { return 'tasks.json' }

pub fn local_debug_file_relative_path() string { return '.zed/debug.json' }

pub fn local_vscode_launch_file_relative_path() string { return '.vscode/launch.json' }
