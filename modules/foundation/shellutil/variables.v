// SPDX-License-Identifier: GPL-3.0-or-later
module shellutil

pub fn (kind ShellKind) to_shell_variable(input &string) string {
	return match kind {
		.powershell, .pwsh { to_powershell_variable(input) }
		.cmd { to_cmd_variable(input) }
		.nushell { to_nushell_variable(input) }
		else { input.clone() }
	}
}

pub fn to_cmd_variable(input &string) string {
	if input.starts_with(r'${') {
		if input.ends_with('}') {
			name := &(*input)[2..input.len - 1]
			if name.len > 0 && !name.contains(':') { return '%' + *name + '%' }
		}
		return input.clone()
	}
	if input.starts_with('$') { return '%' + (*input)[1..] + '%' }
	return input.clone()
}

pub fn to_powershell_variable(input &string) string {
	if input.starts_with(r'${') {
		if input.ends_with('}') {
			name := &(*input)[2..input.len - 1]
			if name.len > 0 && !name.contains(':') { return r'$env:' + *name }
		}
		return input.clone()
	}
	if input.starts_with('$') { return r'$env:' + (*input)[1..] }
	return input.clone()
}

pub fn to_nushell_variable(input &string) string {
	mut output := VariableOutput{}
	mut offset := 0
	for offset < input.len {
		if (*input)[offset] == `$` {
			remaining := &(*input)[offset + 1..]
			offset += 1 + parse_nushell_var(remaining, mut output, offset == 0)
		} else {
			start := offset
			for offset < input.len && (*input)[offset] != `$` { offset++ }
			output.text += (*input)[start..offset]
		}
	}
	return output.text
}

struct VariableOutput implements Owned {
mut:
	text string
}

// The returned byte cursor is the source parser's remaining borrowed slice.
fn parse_nushell_var(input &string, mut output VariableOutput, is_start bool) int {
	if input.starts_with('env.') {
		output.text += '$'
		return 0
	}
	if input.starts_with('{') {
		if end := input.index('}') {
			if end == 1 {
				output.text += r'${}'
				return 2
			}
			if !is_start { output.text += '(' }
			output.text += r'$env.' + (*input)[1..end]
			if !is_start { output.text += ')' }
			return end + 1
		}
		output.text += r'${'
		return 1
	}
	runes := input.runes()
	if runes.len > 0 && (is_alphabetic(runes[0]) || runes[0] == `_`) {
		mut bytes := 0
		for character in runes {
			if !is_alphanumeric(character) && character != `_` { break }
			bytes += character.str().len
		}
		if !is_start { output.text += '(' }
		output.text += r'$env.' + (*input)[..bytes]
		if !is_start { output.text += ')' }
		return bytes
	}
	output.text += '$'
	return 0
}
