// SPDX-License-Identifier: GPL-3.0-or-later
module pythonlang

import modules.foundation.utilpaths

pub fn is_python_env_global(kind EnvironmentKind) bool {
	return kind in [.homebrew, .pyenv, .global_paths, .mac_python_org, .mac_command_line_tools,
		.linux_global, .mac_xcode, .windows_store, .windows_registry]
}

pub fn python_env_kind_display(kind EnvironmentKind) string {
	return match kind {
		.conda { 'Conda' }
		.pixi { 'pixi' }
		.homebrew { 'Homebrew' }
		.pyenv { 'global (Pyenv)' }
		.global_paths, .linux_global { 'global' }
		.pyenv_virtual_env { 'Pyenv' }
		.pipenv { 'Pipenv' }
		.poetry { 'Poetry' }
		.hatch { 'Hatch' }
		.mac_python_org { 'global (Python.org)' }
		.mac_command_line_tools { 'global (Command Line Tools for Xcode)' }
		.mac_xcode { 'global (Xcode)' }
		.venv { 'venv' }
		.virtual_env { 'virtualenv' }
		.virtual_env_wrapper { 'virtualenvwrapper' }
		.win_python { 'WinPython' }
		.windows_store { 'global (Windows Store)' }
		.windows_registry { 'global (Windows Registry)' }
		.uv { 'uv' }
		.uv_workspace { 'uv (Workspace)' }
	}
}

pub fn env_priority(kind KindOption) int {
	if !kind.present { return 14 } // Unknown kinds follow known, unlisted kinds.
	priorities := [EnvironmentKind.uv_workspace, .uv, .poetry, .pipenv, .virtual_env_wrapper, .venv,
		.virtual_env, .pyenv_virtual_env, .pixi, .conda, .pyenv, .global_paths, .homebrew]
	for index, item in priorities { if item == kind.value { return index } }
	return priorities.len
}

fn toolchain_data_from_json(value &Json, host &Host) !PythonToolchainData {
	// PythonEnvironment's serde implementation belongs to PET. The local wrapper
	// flattens that object and adds the optional activation script map itself.
	fields := json_fields(value)
	if !fields.is_object { return error('Python toolchain data is not an object') }
	decoded := call(host, &Request{ op: .decode_environment, value: value.clone() })!
	if !decoded.present { return error('invalid PythonEnvironment') }
	mut scripts := map[string]string{}
	raw_scripts := field(&fields, 'activation_scripts')
	has_scripts := 'activation_scripts' in fields.values && raw_scripts.raw != 'null'
	if has_scripts {
		values := json_fields(&raw_scripts)
		if !values.is_object { return error('activation_scripts must be an object') }
		for key, _ in values.values {
			script := string_field(&values, key.clone())
			if !script.present { return error('activation script path must be a string') }
			if key !in ['Posix', 'Rc', 'Csh', 'Tcsh', 'Fish', 'Nushell', 'PowerShell', 'Pwsh',
				'Cmd', 'Xonsh', 'Elvish'] {
				return error('unknown shell kind')
			}
			scripts[key] = script.value.clone()
		}
	}
	return PythonToolchainData{ environment: decoded.environment.clone(), has_activation_scripts: has_scripts, activation_scripts: scripts.clone() }
}

fn toolchain_data_to_json(data &PythonToolchainData, host &Host) !Json {
	encoded := call(host, &Request{ op: .encode_environment, environment: data.environment.clone() })!
	mut fields := json_fields(&encoded.value)
	if !fields.is_object { return error('PythonEnvironment encoder did not return an object') }
	if data.has_activation_scripts {
		mut scripts := map[string]string{}
		for key, value in data.activation_scripts { scripts[key] = json_string(&value) }
		fields.values['activation_scripts'] = json_object(&scripts).raw.clone()
	}
	return json_object(&fields.values)
}

pub fn get_worktree_venv_declaration(root string, host &Host) !Text {
	path := path_join(host, root.clone(), '.venv')!
	reply := call(host, &Request{ op: .read_first_line, path: path.clone() }) or { return Text{} }
	return Text{ present: reply.present, value: utilpaths.trim_unicode(&reply.text) }
}

pub fn get_venv_parent_dir(env &PythonEnvironment, host &Host) !Text {
	if env.kind.present && is_python_env_global(env.kind.value) { return Text{} }
	if !env.executable.present { return Text{} }
	first := path_parent(host, env.executable.value.clone())!
	if !first.present { return Text{} }
	venv := path_parent(host, first.value.clone())!
	if !venv.present { return Text{} }
	valid := call(host, &Request{ op: .is_virtualenv, path: venv.value.clone() })!
	if !valid.success { return Text{} }
	return path_parent(host, venv.value.clone())
}

pub fn wr_distance(root string, subroot string, venv &Text, host &Host) !Distance {
	if !venv.present { return Distance{} }
	stripped := call(host, &Request{ op: .path_strip_prefix, path: venv.value.clone(), other_path: root.clone() })!
	if !stripped.present { return Distance{} }
	sub_components := call(host, &Request{ op: .path_components, path: subroot.clone() })!
	if sub_components.number > 0 {
		within := call(host, &Request{ op: .path_strip_prefix, path: stripped.text.clone(), other_path: subroot.clone() })!
		if within.present {
			count := call(host, &Request{ op: .path_components, path: within.text.clone() })!
			return Distance{ category: 0, components: count.number }
		}
	}
	count := call(host, &Request{ op: .path_components, path: stripped.text.clone() })!
	return Distance{ category: 1, components: count.number }
}

fn distance_compare(lhs Distance, rhs Distance) int {
	if lhs.category != rhs.category { return if lhs.category < rhs.category { -1 } else { 1 } }
	// Reverse<usize> sorts deeper project matches first.
	return if lhs.components == rhs.components {
		0
	} else if lhs.components > rhs.components {
		-1
	} else {
		1
	}
}

fn compare_environment(lhs &PythonEnvironment, rhs &PythonEnvironment, root string, subroot string, declared &Text, env &map[string]string, host &Host) !int {
	if declared.present {
		left := lhs.name.present && lhs.name.value == declared.value
		right := rhs.name.present && rhs.name.value == declared.value
		if left != right { return if left { -1 } else { 1 } }
	}
	left_project := if lhs.project.present {
		lhs.project.clone()
	} else {
		get_venv_parent_dir(lhs, host)!
	}
	right_project := if rhs.project.present {
		rhs.project.clone()
	} else {
		get_venv_parent_dir(rhs, host)!
	}
	d := distance_compare(wr_distance(root.clone(), subroot.clone(), &left_project, host)!, wr_distance(root.clone(), subroot.clone(), &right_project, host)!)
	if d != 0 { return d }
	lp := env_priority(lhs.kind)
	rp := env_priority(rhs.kind)
	if lp != rp { return if lp < rp { -1 } else { 1 } }
	if lhs.kind.present && lhs.kind.value == .conda {
		mut api := environment_from_env(env, host)!
		prefix := api.get_env_var(env, host, 'CONDA_PREFIX')!
		if prefix.present {
			lmatch := if lhs.executable.present {
				call(host, &Request{ op: .path_starts_with, path: lhs.executable.value.clone(), other_path: prefix.value.clone() })!.success
			} else {
				false
			}
			rmatch := if rhs.executable.present {
				call(host, &Request{ op: .path_starts_with, path: rhs.executable.value.clone(), other_path: prefix.value.clone() })!.success
			} else {
				false
			}
			if lmatch != rmatch { return if lmatch { -1 } else { 1 } }
		}
	}
	if lhs.executable.present != rhs.executable.present {
		return if lhs.executable.present { 1 } else { -1 }
	}
	if !lhs.executable.present { return 0 }
	reply := call(host, &Request{ op: .path_compare, path: lhs.executable.value.clone(), other_path: rhs.executable.value.clone() })!
	return reply.number
}

pub fn (provider &PythonToolchainProvider) list(root string, subroot string, env &map[string]string) !ToolchainList {
	mut ancestors := []string{}
	mut ancestor := subroot.clone()
	for {
		joined := path_join(&provider.host, root.clone(), ancestor.clone())!
		displayed := call(&provider.host, &Request{ op: .path_display, path: joined.clone() })!
		separator := if provider.host.platform == .windows { '\\' } else { '/' }
		// Trailing separators affect Poetry's environment-name hash.
		path := if displayed.text.len > 1 && displayed.text.ends_with(separator) {
			displayed.text.trim_right(separator)
		} else {
			joined.clone()
		}
		ancestors << path.clone()
		parent := path_parent(&provider.host, ancestor.clone())!
		if !parent.present { break }
		ancestor = parent.value.clone()
	}
	discovered := call(&provider.host, &Request{ op: .pet_discover, args: ancestors.clone(), env: env.clone(), has_env: true })!
	mut environments := discovered.environments.clone()
	declared := get_worktree_venv_declaration(root.clone(), &provider.host)!
	// Stable insertion sort retains original order for equal environments.
	for i in 1 .. environments.len {
		mut j := i
		for j > 0 {
			left := environments[j - 1].clone()
			right := environments[j].clone()
			ordering := compare_environment(&left, &right, root.clone(), subroot.clone(), &declared, env, &provider.host)!
			if ordering <= 0 { break }
			old := environments[j - 1].clone()
			environments[j - 1] = environments[j].clone()
			environments[j] = old.clone()
			j--
		}
	}
	mut converted := []Toolchain{}
	for environment in environments {
		result := venv_to_toolchain(&environment, &provider.host)!
		if !result.present { continue }
		if converted.len > 0 {
			previous := converted.last().clone()
			if toolchain_equal(&previous, &result) { continue }
		}
		converted << result.clone()
	}
	return ToolchainList{ toolchains: converted.clone() }
}

fn toolchain_equal(lhs &Toolchain, rhs &Toolchain) bool {
	return lhs.name == rhs.name && lhs.path == rhs.path && lhs.language_name == rhs.language_name
}

pub fn (provider &PythonToolchainProvider) meta() ToolchainMetadata { return ToolchainMetadata{} }

pub fn (provider &PythonToolchainProvider) resolve(path string, env &map[string]string) !Toolchain {
	resolved := call(&provider.host, &Request{ op: .pet_resolve, path: path.clone(), env: env.clone(), has_env: true })!
	if !resolved.present { return error('Could not find a virtual environment in provided path') }
	selected := if resolved.resolved.len > 0 {
		resolved.resolved[0].clone()
	} else {
		resolved.environment.clone()
	}
	toolchain := venv_to_toolchain(&selected, &provider.host)!
	if !toolchain.present { return error('Could not convert a venv into a toolchain') }
	return toolchain
}

pub fn resolve_venv_activation_scripts(env &PythonEnvironment, host &Host) !map[string]string {
	mut scripts := map[string]string{}
	log_message(host, 'debug', '(Python) Resolving activation scripts for venv toolchain')
	if !env.prefix.present { return scripts }
	shells := [ShellKind.posix, .rc, .csh, .tcsh, .fish, .nushell, .powershell, .pwsh, .cmd, .xonsh]
	names := ['activate', 'activate', 'activate.csh', 'activate.csh', 'activate.fish', 'activate.nu',
		'activate.ps1', 'activate.ps1', 'activate.bat', 'activate.xsh']
	base := path_join(host, env.prefix.value.clone(), binary_dir(host))!
	for i, shell in shells {
		path := path_join(host, base.clone(), names[i].clone())!
		log_message(host, 'debug', 'Trying path: ' + path)
		reply := call(host, &Request{ op: .is_file, path: path.clone() })!
		if reply.success { scripts[shell_key(shell)] = path.clone() }
	}
	return scripts
}

pub fn venv_to_toolchain(venv &PythonEnvironment, host &Host) !Toolchain {
	mut name := 'Python'
	if venv.version.present { name += ' ' + venv.version.value }
	if venv.name.present && venv.kind.present {
		name += ' (' + venv.name.value + '; ' + python_env_kind_display(venv.kind.value) + ')'
	} else if venv.name.present {
		name += ' (' + venv.name.value + ')'
	} else if venv.kind.present {
		name += ' (' + python_env_kind_display(venv.kind.value) + ')'
	}
	mut scripts := map[string]string{}
	if venv.kind.present && venv.kind.value in [.venv, .virtual_env, .uv, .uv_workspace, .poetry] {
		scripts = resolve_venv_activation_scripts(venv, host)!
	}
	if !venv.executable.present { return Toolchain{} }
	path := call(host, &Request{ op: .path_to_utf8, path: venv.executable.value.clone() })!
	if !path.present { return Toolchain{} }
	data := PythonToolchainData{ environment: venv.clone(), has_activation_scripts: true, activation_scripts: scripts.clone() }
	encoded := toolchain_data_to_json(&data, host) or { return Toolchain{} }
	return Toolchain{ present: true, name: name.clone(), path: path.text.clone(), as_json: encoded.clone() }
}
