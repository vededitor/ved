// SPDX-License-Identifier: GPL-3.0-or-later
module eslintadapter

import json2
import sync.arc

pub struct WorkspaceConfigurationTask {
	adapter arc.Arc[EsLintLspAdapter]
	delegate arc.Arc[LspDelegate]
	toolchain ?Toolchain
	requested_uri ?Uri
	settings arc.Arc[SettingsHost]
}

// Arc<Self> is consumed into the continuation; the delegate is explicitly cloned.
pub fn workspace_configuration(adapter arc.Arc[EsLintLspAdapter], delegate &arc.Arc[LspDelegate], toolchain ?Toolchain, requested_uri ?Uri, settings arc.Arc[SettingsHost]) WorkspaceConfigurationTask {
	return WorkspaceConfigurationTask{
		adapter: adapter
		delegate: delegate.clone()
		toolchain: toolchain
		requested_uri: requested_uri
		settings: settings
	}
}

pub fn (task WorkspaceConfigurationTask) run() !json2.Any {
	return run_workspace_configuration(task)
}

fn requested_file_path(task &WorkspaceConfigurationTask, root &string) ?string {
	if uri := task.requested_uri {
		if uri.scheme == 'file' {
			if path := uri.file_path {
				if path_starts_with(&path, root) { return path.clone() }
			}
		}
	}
	return none
}

fn clone_uri(uri &Uri) Uri {
	return Uri{ scheme: uri.scheme.clone(), file_path: if path := uri.file_path { ?string(path.clone()) } else { ?string(none) } }
}

fn relative_settings_path(path ?string, root &string) string {
	if file := path {
		if path_starts_with(&file, root) {
			base := path_components(root)
			parts := path_components(&file)
			mut relative := []string{}
			for part in parts[base.len..] {
				if part == '..' { return ''.to_owned() }
				relative << part.clone()
			}
			return relative.join('/')
		}
	}
	return ''.to_owned()
}

fn default_workspace_configuration(root &string, root_uri &string) json2.Any {
	return json2.Any({
		'validate': json2.Any('on'.to_owned())
		'rulesCustomizations': json2.Any([]json2.Any{})
		'run': json2.Any('onType'.to_owned())
		'nodePath': json2.Any(json2.Null{})
		'workingDirectory': json2.Any({ 'mode': json2.Any('auto'.to_owned()) })
		'workspaceFolder': json2.Any({
			'uri': json2.Any(root_uri.clone())
			'name': json2.Any(path_file_name(root))
		})
		'problems': json2.Any(map[string]json2.Any{})
		// Enabling this requires code_actions_on_format in the user's Zed
		// configuration before it has an effect.
		'codeActionOnSave': json2.Any({ 'enable': json2.Any(true) })
		'codeAction': json2.Any({
			'disableRuleComment': json2.Any({
				'enable': json2.Any(true)
				'location': json2.Any('separateLine'.to_owned())
			})
			'showDocumentation': json2.Any({ 'enable': json2.Any(true) })
		})
	})
}

fn run_workspace_configuration(task WorkspaceConfigurationTask) !json2.Any {
	delegate := task.delegate.get()
	root := delegate.worktree_root_path()
	file := requested_file_path(&task, &root)
	version_result := find_eslint_version(delegate, &root, clone_optional_string(&file))!
	version := version_result.value
	kind := find_eslint_config_kind(&root, clone_optional_string(&file), version, task.adapter.get().fs.get())
	overrides := eslint_settings_overrides_for(version, kind)
	root_uri := delegate.worktree_root_uri()
	mut configuration := default_workspace_configuration(&root, &root_uri)
	overrides.apply_to(mut configuration)
	location := SettingsLocation{ worktree_id: delegate.worktree_id(), path: relative_settings_path(file, &root) }
	server := server_name
	if options := task.settings.get().language_server_settings_for(&location, &server) {
		mut directories := ?[]WorkingDirectory(none)
		if options is map[string]json2.Any {
			if value := options['workingDirectories'] {
				directories = parse_working_directories(&value)
			}
		}
		task.settings.get().merge_json_value_into(&options, mut configuration)
		if values := directories {
			if uri := task.requested_uri {
				if chosen := determine_working_directory(clone_uri(&uri), values, root.clone(), delegate) {
					if mut configuration is map[string]json2.Any {
						if 'workingDirectory' in configuration {
							configuration['workingDirectory'] = working_directory_json(&chosen)
						}
					}
				}
			}
		}
	}
	return json2.Any({ '': configuration })
}

fn clone_optional_string(value ?&string) ?string {
    if text := value { return text.clone() }
    return none
}
