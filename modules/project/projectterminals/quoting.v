module projectterminals

import modules.foundation.shellutil

pub fn format_task_for_activation(task &SpawnInTerminal, kind shellutil.ShellKind, shell &string, windows bool, runtime &shellutil.ShellRuntime) string {
	if command := task.command {
		prefixed := kind.prepend_command_prefix(&command).to_string()
		mut parts := []string{}
		if quoted := kind.try_quote_prefix_aware(&prefixed) { parts << quoted.to_string() }
		for i, arg in task.args {
			if quoted := quote_prepared_task_arg_for_activation(task, kind, &arg, i, windows, runtime) {
				parts << quoted
			}
		}
		return parts.join(' ')
	}
	// todo: this breaks for remotes to windows
	return 'exec ${*shell} -l'
}

pub fn quote_prepared_task_arg_for_activation(task &SpawnInTerminal, kind shellutil.ShellKind, arg &string, index int, windows bool, runtime &shellutil.ShellRuntime) ?string {
	if task.shell.shell_kind(windows, runtime) == .cmd && index >= 2 && index < task.args.len && task.args[index - 2].to_upper() == '/S' && task.args[index - 1].to_upper() == '/C' {
		// The /C argument is already a cmd command string from prepare_task_for_spawn.
		// Quoting it again for venv activation makes cmd see the quotes as literals.
		return quote_cmd_command_arg_for_outer_shell(arg, kind)
	}
	quoted := kind.try_quote(arg) or { return none }
	return quoted.to_string()
}

pub fn quote_cmd_command_arg_for_outer_shell(arg &string, kind shellutil.ShellKind) ?string {
	match kind {
		.powershell, .pwsh { return "'${arg.replace("'", "''")}'" }
		.cmd { return arg.clone() }
		else {
			quoted := kind.try_quote(arg) or { return none }
			return quoted.to_string()
		}
	}
}
