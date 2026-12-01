// SPDX-License-Identifier: GPL-3.0-or-later
module pythonlang

pub fn environment_from_env(env &map[string]string, host &Host) !EnvironmentApi {
	mut paths := []string{}
	if value := env['PATH'] {
		reply := call(host, &Request{ op: .split_paths, text: value.clone() })!
		paths = reply.strings.clone()
	}
	return EnvironmentApi{ global_search_locations: paths.clone() }
}

pub fn (env &EnvironmentApi) user_home(project_env &map[string]string, host &Host) !Text {
	for key in ['HOME', 'USERPROFILE'] {
		if value := project_env[key] {
			reply := call(host, &Request{ op: .norm_case, path: value.clone() })!
			return Text{ present: true, value: reply.text.clone() }
		}
	}
	reply := call(host, &Request{ op: .user_home })!
	return Text{ present: reply.present, value: reply.text.clone() }
}

pub fn (env &EnvironmentApi) get_user_home(project_env &map[string]string, host &Host) !Text {
	return env.user_home(project_env, host)
}

pub fn (env &EnvironmentApi) get_root() Text { return Text{} }

pub fn (env &EnvironmentApi) get_env_var(project_env &map[string]string, host &Host, key string) !Text {
	if value := project_env[key] { return Text{ present: true, value: value.clone() } }
	reply := call(host, &Request{ op: .env_var, text: key.clone() })!
	return Text{ present: reply.present, value: reply.text.clone() }
}

pub fn (mut env EnvironmentApi) get_know_global_search_locations(project_env &map[string]string, host &Host) ![]string {
	if env.global_search_locations.len == 0 {
		upper := env.get_env_var(project_env, host, 'PATH')!
		lower := if upper.present {
			upper.clone()
		} else {
			env.get_env_var(project_env, host, 'Path')!
		}
		split := call(host, &Request{ op: .split_paths, text: lower.value.clone() })!
		mut paths := split.strings.clone()
		log_message(host, 'trace', 'Env PATH: ' + paths.str())
		defaults := call(host, &Request{ op: .global_locations })!
		for value in defaults.strings { if value !in paths { paths << value.clone() } }
		for value in paths {
			if path_exists(host, value.clone(), false, false)! {
				env.global_search_locations << value.clone()
			}
		}
	}
	return env.global_search_locations.clone()
}

pub fn (provider &PythonToolchainProvider) activation_script_with_manager(toolchain &Toolchain, shell ShellKind, manager_choice CondaManager) ![]string {
	data := toolchain_data_from_json(&toolchain.as_json, &provider.host) or { return []string{} }
	log_message(&provider.host, 'debug', '(Python) Composing activation script for toolchain ' + toolchain.name)
	mut commands := []string{}
	env := data.environment.clone()
	if !env.kind.present { return commands }
	match env.kind.value {
		.conda {
			if !env.manager.present { return commands }
			mut manager := match manager_choice {
				.conda { 'conda' }
				.mamba { 'mamba' }
				.micromamba { 'micromamba' }
				.auto { '' }
			}
			if manager.len == 0 {
				filename := path_leaf(&provider.host, .path_filename, env.manager.value.clone())!
				manager = if filename.present && filename.value in ['conda', 'mamba', 'micromamba'] {
					filename.value.clone()
				} else {
					'conda'
				}
			}
			// Micromamba requires the hook to initialize the child shell.
			if manager == 'micromamba' {
				if shell in [.powershell, .pwsh] {
					commands << '(& ' + manager + ' shell hook --shell powershell) | Out-String | Invoke-Expression'
				} else {
					commands << 'eval "\$(' + manager + ' shell hook --shell ' + micromamba_shell_name(shell) + ')"'
				}
			}
			// Never fall back to `activate base` when no safe name is available.
			if env.name.present {
				quoted := call(&provider.host, &Request{ op: .shell_quote, shell: shell, text: env.name.value.clone() })!
				if quoted.present {
					commands << manager + ' activate ' + quoted.text
				} else {
					log_message(&provider.host, 'warn', 'Conda environment name could not be safely quoted; skipping terminal activation')
				}
			} else {
				log_message(&provider.host, 'warn', 'Conda toolchain has no name; skipping terminal activation')
			}
		}
		.venv, .virtual_env, .uv, .uv_workspace, .poetry {
			if data.has_activation_scripts {
				key := shell_key(shell)
				if path := data.activation_scripts[key] {
					keyword := call(&provider.host, &Request{ op: .shell_activate, shell: shell })!
					display := call(&provider.host, &Request{ op: .path_display, path: path.clone() })!
					quoted := call(&provider.host, &Request{ op: .shell_quote, shell: shell, text: display.text.clone() })!
					if quoted.present { commands << keyword.text + ' ' + quoted.text }
				}
			}
		}
		.pyenv {
			if !env.manager.present { return commands }
			version := if env.version.present { env.version.value.clone() } else { 'system' }
			display := call(&provider.host, &Request{ op: .path_display, path: env.manager.value.clone() })!
			match shell {
				.fish { commands << '"' + display.text + '" shell - fish ' + version }
				.posix { commands << '"' + display.text + '" shell - sh ' + version }
				.nushell { commands << '^"' + display.text + '" shell - nu ' + version }
				else {}
			}
		}
		else {}
	}
	return commands
}

pub fn (provider &PythonToolchainProvider) activation_script(toolchain &Toolchain, shell ShellKind) ![]string {
	settings := call(&provider.host, &Request{ op: .terminal_settings })!
	manager := if settings.present { settings.conda_manager } else { CondaManager.auto }
	return provider.activation_script_with_manager(toolchain, shell, manager)
}
