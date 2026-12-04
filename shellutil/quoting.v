// SPDX-License-Identifier: GPL-3.0-or-later
module shellutil

pub fn (kind ShellKind) try_quote['a](arg &'a string) ?CowText['a] {
	return match kind {
		.powershell { quote_powershell(arg) }
		.pwsh { quote_pwsh(arg) }
		.cmd { quote_cmd(arg) }
		.csh, .tcsh { quote_csh(arg) }
		.nushell { quote_nushell(arg) }
		else { shlex_quote(arg) }
	}
}

fn quote_windows['a](arg &'a string, enclose bool) CowText['a] {
	if arg.len == 0 { return constant(arg, '""') }
	if !arg.contains(' ') && !arg.contains('\t') && !arg.contains('"') { return borrowed(arg) }
	mut result := if enclose { '"' } else { '' }
	mut index := 0
	for index < arg.len {
		if (*arg)[index] == `\\` {
			mut count := 0
			for index < arg.len && (*arg)[index] == `\\` {
				count++
				index++
			}
			if index < arg.len && (*arg)[index] == `"` {
				// Backslashes followed by quote: double the backslashes and escape the quote.
				result += '\\'.repeat(count * 2 + 1) + '"'
				index++
			} else if index >= arg.len {
				// Trailing backslashes: double them (they precede the closing quote).
				result += '\\'.repeat(count * 2)
			} else {
				// Backslashes not followed by quote: output as-is.
				result += '\\'.repeat(count)
			}
		} else if (*arg)[index] == `"` {
			// Quote not preceded by backslash: escape it.
			result += '\\"'
			index++
		} else {
			result += (*arg)[index..index + 1]
			index++
		}
	}
	if enclose { result += '"' }
	return owned(arg, result)
}

fn needs_quoting_powershell(input &string) bool {
	if input.len == 0 { return true }
	for character in input.runes() {
		if is_whitespace(character) || character in [`"`, `\u0060`, `$`, `&`, `|`, `<`, `>`, `;`,
			`(`, `)`, `[`, `]`, `{`, `}`, `,`, `'`, `@`] {
			return true
		}
	}
	return false
}

fn need_quotes_powershell(arg &string) bool {
	mut quote_count := 0
	for character in arg.runes() {
		if character == `"` {
			quote_count++
		} else if is_whitespace(character) && quote_count % 2 == 0 {
			return true
		}
	}
	return false
}

fn escape_powershell_quotes(input &string) string { return "'" + input.replace("'", "''") + "'" }

pub fn quote_powershell['a](arg &'a string) CowText['a] {
	crt := quote_windows(arg, !need_quotes_powershell(arg))
	if !needs_quoting_powershell(arg) { return crt }
	text := crt.to_string()
	return owned(arg, escape_powershell_quotes(&text))
}

pub fn quote_pwsh['a](arg &'a string) CowText['a] {
	if arg.len == 0 { return constant(arg, "''") }
	if !needs_quoting_powershell(arg) { return borrowed(arg) }
	return owned(arg, escape_powershell_quotes(arg))
}

pub fn quote_csh['a](arg &'a string) ?CowText['a] {
	if arg.contains('\x00') { return none }
	if is_unquoted_safe(arg) && !arg.starts_with('%') { return borrowed(arg) }
	if arg.len == 0 { return constant(arg, "''") }
	mut quoted := ''
	mut in_quotes := false
	for character in arg.runes() {
		if character in [`'`, `!`, `\\`] {
			if in_quotes {
				quoted += "'"
				in_quotes = false
			}
			quoted += '\\' + character.str()
		} else {
			if !in_quotes {
				quoted += "'"
				in_quotes = true
			}
			if character == `\n` { quoted += '\\' }
			quoted += character.str()
		}
	}
	if in_quotes { quoted += "'" }
	return owned(arg, quoted)
}

pub fn quote_nushell['a](arg &'a string) ?CowText['a] {
	if arg.contains('\x00') { return none }
	if is_unquoted_safe(arg) { return borrowed(arg) }
	if !arg.contains("'") { return owned(arg, "'" + *arg + "'") }
	mut quoted := '"'
	for character in arg.runes() {
		if character in [`\\`, `"`] { quoted += '\\' }
		quoted += character.str()
	}
	quoted += '"'
	return owned(arg, quoted)
}

fn is_unquoted_safe(arg &string) bool {
	if arg.len == 0 { return false }
	for byte in arg.bytes() {
		if !(byte >= `a` && byte <= `z`) && !(byte >= `A` && byte <= `Z`) && !(byte >= `0` && byte <= `9`) && !'-_./:,+@%'.contains_u8(byte) {
			return false
		}
	}
	return true
}

pub fn quote_cmd['a](arg &'a string) CowText['a] {
	crt := quote_windows(arg, true)
	text := crt.to_string()
	mut needs_escape := false
	for byte in text.bytes() {
		if '"%^<>&|()'.contains_u8(byte) {
			needs_escape = true
			break
		}
	}
	if !needs_escape { return crt }
	mut result := ''
	for character in text.runes() {
		if character in [`^`, `"`, `<`, `>`, `&`, `|`, `(`, `)`] {
			result += '^' + character.str()
		} else if character == `%` {
			result += '%%cd:~,%'
		} else {
			result += character.str()
		}
	}
	return owned(arg, result)
}

/// Quotes an argument while preserving its command prefix. Use this instead of
/// try_quote when quoting a shell command, since the prefix must execute it.
pub fn (kind ShellKind) try_quote_prefix_aware['a](arg &'a string) ?CowText['a] {
	if prefix := kind.command_prefix() {
		if arg.starts_with(prefix.str()) {
			// A prefixed command may wrap its literal to force command interpretation.
			rest := &(*arg)[1..]
			for quote in ["'", '"'] {
				if rest.len >= 2 && rest.starts_with(quote) && rest.ends_with(quote) {
					inner := &(*rest)[1..rest.len - 1]
					quoted := kind.try_quote(inner) or { return none }
					text := quoted.to_string()
					// Re-add the literal quotes when requoting removes them.
					if text.starts_with("'") || text.starts_with('"') {
						return owned(arg, into_owned(kind.prepend_command_prefix(&text)))
					}
					wrapped := quote + text + quote
					return owned(arg, into_owned(kind.prepend_command_prefix(&wrapped)))
				}
			}
			quoted := kind.try_quote(rest) or { return none }
			text := quoted.to_string()
			return owned(arg, into_owned(kind.prepend_command_prefix(&text)))
		}
	}
	quoted := kind.try_quote(arg) or { return none }
	if quoted.is_borrowed() { return quoted }
	text := into_owned(quoted)
	return owned(arg, into_owned(kind.prepend_command_prefix(&text)))
}
