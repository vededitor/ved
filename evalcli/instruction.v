// SPDX-License-Identifier: GPL-3.0-or-later
module evalcli

import strconv

fn whitespace(value rune) bool {
	return value in [`\t`, `\n`, `\v`, `\f`, `\r`, ` `, rune(0x85), rune(0xa0), rune(0x1680),
		rune(0x2028), rune(0x2029), rune(0x202f), rune(0x205f), rune(0x3000)] || (value >= 0x2000 && value <= 0x200a)
}

pub fn trim_space(value &string) string {
	chars := value.runes()
	mut first := 0
	mut last := chars.len
	for first < last && whitespace(chars[first]) { first++ }
	for last > first && whitespace(chars[last - 1]) { last-- }
	return chars[first..last].string()
}

pub fn read_instruction(args &Args, mut host Host) !string {
	mut text := if instruction := args.instruction {
		instruction.clone()
	} else {
		host.read_stdin() or { return error('reading instruction from stdin: ${err}') }
	}
	if trim_space(&text).len == 0 { return error('instruction is empty') }
	if path := args.instruction_suffix_file {
		suffix := read_instruction_suffix_file(&path, mut host)!
		text += '\n\n' + suffix
	}
	return text
}

pub fn read_instruction_suffix_file(path &string, mut host Host) !string {
	value := host.read_file(path) or { return error('reading instruction suffix file ${*path}: ${err}') }
	suffix := trim_space(&value)
	if suffix.len == 0 { return error('instruction suffix file is empty') }
	return suffix
}

pub fn parse_args(arguments &[]string) !Args {
	mut args := Args{}
	mut i := 0
	for i < arguments.len {
		argument := arguments[i]
		if argument == '--printenv' {
			args.printenv = true
			i++
			continue
		}
		if argument == '--no-staff' {
			args.no_staff = true
			i++
			continue
		}
		mut name := argument.clone()
		mut value := ''
		if at := argument.index('=') {
			name = argument[..at]
			value = argument[at + 1..]
		} else {
			i++
			if i >= arguments.len { return error('missing value for ${argument}') }
			value = arguments[i].clone()
		}
		match name {
			'--workdir' { args.workdir = value }
			'--instruction' { args.instruction = value }
			'--instruction-suffix-file' { args.instruction_suffix_file = value }
			'--model' { args.model = value }
			'--timeout' { args.timeout = strconv.parse_uint(value, 10, 64)! }
			'--output-dir' { args.output_dir = value }
			'--reasoning-effort' { args.reasoning_effort = value }
			'--thinking' {
				if value == 'true' {
					args.thinking = true
				} else if value == 'false' {
					args.thinking = false
				} else {
					return error('--thinking must be true or false')
				}
			}
			else { return error('unknown argument ${name}') }
		}
		i++
	}
	return args
}
