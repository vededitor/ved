// SPDX-License-Identifier: Apache-2.0
// Modified translation of crates/util/src/shell_builder.rs.
module shellbuilder

import modules.foundation.shellutil

/// ShellBuilder is used to turn a user-requested task into a
/// program that can be executed by the shell.
pub struct ShellBuilder {
	/// The shell to run
	program     string
	args        []string
	interactive bool
	/// Whether to redirect stdin to /dev/null for the spawned command as a subshell.
	redirect_stdin       bool
	substitute_variables bool
	shell_kind           shellutil.ShellKind
}

/// Create a new ShellBuilder as configured.
pub fn new(shell &shellutil.Shell, is_windows bool, runtime &shellutil.ShellRuntime) ShellBuilder {
	parts := shell.program_and_args(runtime)
	program := parts.program.clone()
	args := parts.args().to_array()
	kind := shellutil.new_kind(&program, is_windows, runtime)
	return ShellBuilder{ program: program, args: args, interactive: true, substitute_variables: true, shell_kind: kind }
}

pub fn (builder ShellBuilder) non_interactive() ShellBuilder {
	return ShellBuilder{ program: builder.program.clone(), args: builder.args.clone(), interactive: false, redirect_stdin: builder.redirect_stdin, substitute_variables: builder.substitute_variables, shell_kind: builder.shell_kind }
}

pub fn (builder ShellBuilder) literal_args() ShellBuilder {
	return ShellBuilder{ program: builder.program.clone(), args: builder.args.clone(), interactive: builder.interactive, redirect_stdin: builder.redirect_stdin, substitute_variables: false, shell_kind: builder.shell_kind }
}

/// Returns the label to show in the terminal tab
pub fn (builder &ShellBuilder) command_label(command &string) string {
	if unicode_blank(command) { return builder.program.clone() }
	return match builder.shell_kind {
		.powershell, .pwsh { "${builder.program} -C '${*command}'" }
		.cmd { '${builder.program} /C "${*command}"' }
		else {
			interactivity := if builder.interactive { '-i ' } else { '' }
			"${builder.program} ${interactivity}-c '${*command}'"
		}
	}
}

pub fn (builder ShellBuilder) redirect_stdin_to_dev_null() ShellBuilder {
	return ShellBuilder{ program: builder.program.clone(), args: builder.args.clone(), interactive: builder.interactive, redirect_stdin: true, substitute_variables: builder.substitute_variables, shell_kind: builder.shell_kind }
}

pub struct ProgramArguments {
pub:
	program string
	args    []string
}

/// Returns the program and arguments to run this task in a shell.
pub fn (builder ShellBuilder) build(task_command TaskCommand, task_args &[]string) ProgramArguments {
	mut args := builder.args.clone()
	if task_command.values.len != 0 {
		command := task_command.values[0].clone()
		mut combined := command.clone()
		if task_args.len > 0 {
			if quoted := builder.shell_kind.try_quote_prefix_aware(&command) {
				combined = quoted.to_string()
			}
		}
		for index in 0 .. task_args.len {
			arg := &(*task_args)[index]
			variable := if builder.substitute_variables {
				builder.shell_kind.to_shell_variable(arg)
			} else {
				arg.clone()
			}
			text := if quoted := builder.shell_kind.try_quote(&variable) {
				quoted.to_string()
			} else {
				variable.clone()
			}
			combined += ' ' + text
		}
		redirected := if builder.redirect_stdin {
			redirect_command(builder.shell_kind, &combined)
		} else {
			combined.clone()
		}
		args << builder.shell_kind.args_for_shell(builder.interactive, redirected)
	}
	return ProgramArguments{ program: builder.program.clone(), args: args }
}

// This should not exist, but our task infra is broken beyond repair right now
pub fn (builder ShellBuilder) build_no_quote(task_command TaskCommand, task_args &[]string) ProgramArguments {
	mut args := builder.args.clone()
	if task_command.values.len != 0 {
		command := task_command.values[0].clone()
		mut combined := command.clone()
		for index in 0 .. task_args.len {
			combined += ' ' + builder.shell_kind.to_shell_variable(&(*task_args)[index])
		}
		redirected := if builder.redirect_stdin {
			redirect_command(builder.shell_kind, &combined)
		} else {
			combined.clone()
		}
		args << builder.shell_kind.args_for_shell(builder.interactive, redirected)
	}
	return ProgramArguments{ program: builder.program.clone(), args: args }
}

fn redirect_command(kind shellutil.ShellKind, command &string) string {
	return match kind {
		.posix {
			// Perform the STDIN redirection prior to the actual
			// command on a separate line, so that it is already
			// active if the command contains a syntax error.
			// Otherwise, with -i, dash will fall back to an
			// interactive shell in this case.
			'exec </dev/null\n${*command}'
		}
		.fish { 'begin; ${*command}; end </dev/null' }
		.powershell, .pwsh { r'$null | & {' + *command + '}' }
		.cmd { '${*command}< NUL' }
		else { '(${*command}\n) </dev/null' }
	}
}

// Owned command descriptions are the typed boundary to std/smol process APIs.
// raw_arguments tells the Windows bridge to call raw_arg for every argument.
pub struct StandardCommand {
pub:
	program       string
	args          []string
	raw_arguments bool
}

pub struct SmolCommand {
pub:
	standard StandardCommand
}

/// Builds a `smol::process::Command` with the given task command and arguments.
///
/// Prefer this over manually constructing a command with the output of `Self::build`,
/// as this method handles `cmd` weirdness on windows correctly.
pub fn (builder ShellBuilder) build_smol_command(task_command TaskCommand, task_args &[]string) SmolCommand {
	return SmolCommand{ standard: builder.build_std_command(task_command, task_args) }
}

/// Builds a `std::process::Command` with the given task command and arguments.
///
/// Prefer this over manually constructing a command with the output of `Self::build`,
/// as this method handles `cmd` weirdness on windows correctly.
pub fn (builder ShellBuilder) build_std_command(task_command TaskCommand, task_args &[]string) StandardCommand {
	$if windows {
		return builder.build_std_command_for_platform(task_command, task_args, true)
	}
	return builder.build_std_command_for_platform(task_command, task_args, false)
}

pub fn (builder ShellBuilder) build_std_command_for_platform(task_command TaskCommand, task_args &[]string, native_windows bool) StandardCommand {
	kind := builder.shell_kind
	mut selected := no_command()
	if task_command.values.len != 0 {
		command := task_command.values[0].clone()
		if task_args.len == 0 {
			if quoted := kind.try_quote_prefix_aware(&command) { selected = owned_command(quoted.to_string()) }
		} else {
			selected = owned_command(command.clone())
		}
	}
	parts := builder.build(selected, task_args)
	return StandardCommand{ program: parts.program.clone(), args: parts.args.clone(), raw_arguments: native_windows && kind == .cmd }
}

pub fn (builder &ShellBuilder) kind() shellutil.ShellKind { return builder.shell_kind }

fn unicode_blank(text &string) bool {
	for c in text.runes() {
		if !(c == 0x20 || (c >= 0x09 && c <= 0x0d) || c == 0x85 || c == 0xa0 || c == 0x1680 || (c >= 0x2000 && c <= 0x200a) || c in [
			rune(0x2028),
			0x2029,
			0x202f,
			0x205f,
			0x3000,
		]) {
			return false
		}
	}
	return true
}

// Rust Option<String> is consumed. Explicit owning storage keeps that contract
// even when the current compiler infers a raw ?string parameter as borrowed.
pub struct TaskCommand implements Owned {
 values []string
}
pub fn owned_command(text string) TaskCommand { return TaskCommand{values: [text]} }
pub fn no_command() TaskCommand { return TaskCommand{} }
