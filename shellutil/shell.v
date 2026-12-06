// SPDX-License-Identifier: GPL-3.0-or-later
module shellutil

pub fn (shell &Shell) program(runtime &ShellRuntime) string {
	return if shell.kind == .system {
		get_system_shell(runtime)
	} else {
		shell.program_name.clone()
	}
}

pub fn (shell &'a Shell) program_and_args['a](runtime &ShellRuntime) ProgramArgs['a] {
	return ProgramArgs['a]{ program: shell.program(runtime), arguments: BorrowedArguments['a]{ owner: shell } }
}

pub fn (shell &Shell) shell_kind(is_windows bool, runtime &ShellRuntime) ShellKind {
	return if shell.kind == .system {
		system(runtime)
	} else {
		new_kind(&shell.program_name, is_windows, runtime)
	}
}

pub fn system(runtime &ShellRuntime) ShellKind {
	program := get_system_shell(runtime)
	return new_kind(&program, runtime.target == .windows, runtime)
}

pub fn new_kind(program &string, is_windows bool, runtime &ShellRuntime) ShellKind {
	stem := runtime.file_stem(program)
	name := if is_windows { ascii_lower(&stem) } else { stem.clone() }
	return match name {
		'powershell' { .powershell }
		'pwsh' { .pwsh }
		'cmd' { .cmd }
		'nu' { .nushell }
		'fish' { .fish }
		'csh' { .csh }
		'tcsh' { .tcsh }
		'rc' { .rc }
		'xonsh' { .xonsh }
		'elvish' { .elvish }
		'sh', 'bash', 'zsh' { .posix }
		else {
			if is_windows { .powershell } else { .posix }
		}
	}
}

fn ascii_lower(text &string) string {
	mut bytes := text.bytes()
	for mut byte in bytes { if byte >= `A` && byte <= `Z` { byte += 32 } }
	return bytes.bytestr()
}

pub fn (kind ShellKind) args_for_shell(interactive bool, combined_command string) []string {
	return match kind {
		.powershell, .pwsh { ['-C', combined_command.clone()] }
		.cmd { ['/S', '/C', '"${combined_command}"'] }
		else {
			if interactive { ['-i', '-c', combined_command.clone()] } else { ['-c', combined_command.clone()] }
		}
	}
}

pub fn (kind ShellKind) command_prefix() ?rune {
	return match kind {
		.powershell, .pwsh { `&` }
		.nushell { `^` }
		else { none }
	}
}

pub fn (kind ShellKind) prepend_command_prefix['a](command &'a string) CowText['a] {
	if prefix := kind.command_prefix() {
		if !command.starts_with(prefix.str()) { return owned(command, prefix.str() + *command) }
	}
	return borrowed(command)
}

pub fn (kind ShellKind) sequential_commands_separator() rune {
	return if kind == .cmd { `&` } else { `;` }
}

pub fn (kind ShellKind) sequential_and_commands_separator() string {
	return if kind in [.powershell, .nushell, .elvish] { ';' } else { '&&' }
}

pub fn (kind ShellKind) activate_keyword() string {
	return match kind {
		.cmd { '' }
		.nushell { 'overlay use' }
		.powershell, .pwsh { '.' }
		else { 'source' }
	}
}

pub fn (kind ShellKind) clear_screen_command() string {
	return if kind == .cmd { 'cls' } else { 'clear' }
}

pub fn (kind ShellKind) tty_escape_args() bool { return kind != .cmd }
