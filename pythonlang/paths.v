// SPDX-License-Identifier: GPL-3.0-or-later
module pythonlang

fn path_parent(host &Host, path string) !Text {
	reply := call(host, &Request{ op: .path_parent, path: path.clone() })!
	return Text{ present: reply.present, value: reply.text.clone() }
}

fn path_join(host &Host, path string, suffix string) !string {
	reply := call(host, &Request{ op: .path_join, path: path.clone(), other_path: suffix.clone() })!
	return reply.text.clone()
}

fn path_exists(host &Host, path string, has_directory bool, directory bool) !bool {
	reply := call(host, &Request{ op: .exists, path: path.clone(), has_directory: has_directory, directory: directory })!
	return reply.success
}

fn path_leaf(host &Host, op Op, path string) !Text {
	reply := call(host, &Request{ op: op, path: path.clone() })!
	return Text{ present: reply.present, value: reply.text.clone() }
}

fn binary_dir(host &Host) string {
	return if host.platform == .windows { 'Scripts' } else { 'bin' }
}

fn shell_key(shell ShellKind) string {
	return match shell {
		.posix { 'Posix' }
		.rc { 'Rc' }
		.csh { 'Csh' }
		.tcsh { 'Tcsh' }
		.fish { 'Fish' }
		.nushell { 'Nushell' }
		.powershell { 'PowerShell' }
		.pwsh { 'Pwsh' }
		.cmd { 'Cmd' }
		.xonsh { 'Xonsh' }
		.elvish { 'Elvish' }
	}
}

pub fn micromamba_shell_name(shell ShellKind) string {
	return match shell {
		.csh { 'csh' }
		.fish { 'fish' }
		.nushell { 'nu' }
		.powershell, .pwsh { 'powershell' }
		.cmd { 'cmd.exe' }
		else { 'posix' }
	}
}
