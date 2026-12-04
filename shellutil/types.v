// SPDX-License-Identifier: GPL-3.0-or-later
module shellutil

pub enum ShellVariant {
	system
	program
	with_arguments
}

pub enum ShellKind {
	posix
	csh
	tcsh
	rc
	fish
	powershell
	pwsh
	nushell
	cmd
	xonsh
	elvish
}

pub struct Shell implements Owned, IClone, Drop {
mut:
	program_name string
	arguments    []string
pub:
	kind ShellVariant
pub mut:
	title_override ?string
}

// Explicitly releasing configuration storage also ties its returned borrows to
// the configuration owner on the current ownership compiler.
pub fn (mut shell Shell) drop() {
	shell.program_name = ''
	shell.arguments = []string{}
	shell.title_override = none
}

pub fn program_shell(program string) Shell {
	return Shell{ kind: .program, program_name: program }
}

pub fn shell_with_arguments(program string, args []string, title_override ?string) Shell {
	return Shell{ kind: .with_arguments, program_name: program, arguments: args, title_override: title_override }
}

pub struct BorrowedArguments['a] implements Copy {
	owner &'a Shell
}

pub fn (view &BorrowedArguments['a]) len['a]() int { return view.owner.arguments.len }

pub fn (view &BorrowedArguments['a]) to_array['a]() []string { return view.owner.arguments.clone() }

pub struct ProgramArgs['a] implements Owned, Drop {
	arguments BorrowedArguments['a]
pub mut:
	program string
}

pub fn (mut parts ProgramArgs['a]) drop['a]() { parts.program = '' }

pub fn (parts &'b ProgramArgs['a]) args['a, 'b]() &'b BorrowedArguments['a] {
	return &parts.arguments
}

pub enum CowKind {
	input
	constant
	owned
}

pub struct CowText['a] implements Owned {
	source &'a string
	value  string
pub:
	kind CowKind
}

pub fn (text &CowText['a]) is_borrowed['a]() bool { return text.kind != .owned }

pub fn (text &CowText['a]) to_string['a]() string {
	return if text.kind == .input { text.source.clone() } else { text.value.clone() }
}

pub fn into_owned['a](text CowText['a]) string {
	return if text.kind == .input { text.source.clone() } else { text.value }
}

fn borrowed['a](source &'a string) CowText['a] { return CowText['a]{ source: source } }

fn constant['a](source &'a string, value string) CowText['a] {
	return CowText['a]{ source: source, value: value, kind: .constant }
}

fn owned['a](source &'a string, value string) CowText['a] {
	return CowText['a]{ source: source, value: value, kind: .owned }
}

pub fn (kind ShellKind) display_name() string {
	return match kind {
		.posix { 'sh' }
		.csh { 'csh' }
		.tcsh { 'tcsh' }
		.rc { 'rc' }
		.fish { 'fish' }
		.powershell { 'powershell' }
		.pwsh { 'pwsh' }
		.nushell { 'nu' }
		.cmd { 'cmd' }
		.xonsh { 'xonsh' }
		.elvish { 'elvish' }
	}
}

pub fn (kind ShellKind) supports_posix_chaining() bool {
	return kind in [.posix, .fish, .powershell, .pwsh, .cmd, .xonsh, .csh, .tcsh, .nushell, .elvish,
		.rc]
}
