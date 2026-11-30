// SPDX-License-Identifier: GPL-3.0-or-later
module vimcommand

pub fn option_from(text &string) ?VimOption {
	return match *text {
		'wrap' { VimOption{ kind: .wrap, enabled: true } }
		'nowrap' { VimOption{ kind: .wrap } }
		'number', 'nu' { VimOption{ kind: .number, enabled: true } }
		'nonumber', 'nonu' { VimOption{ kind: .number } }
		'relativenumber', 'rnu' { VimOption{ kind: .relative_number, enabled: true } }
		'norelativenumber', 'nornu' { VimOption{ kind: .relative_number } }
		'ignorecase', 'ic' { VimOption{ kind: .ignore_case, enabled: true } }
		'noignorecase', 'noic' { VimOption{ kind: .ignore_case } }
		'gdefault', 'gd' { VimOption{ kind: .gdefault, enabled: true } }
		'nogdefault', 'nogd' { VimOption{ kind: .gdefault } }
		else { none }
	}
}

pub fn option_to_string(option VimOption) string {
	return match option.kind {
		.wrap {
			if option.enabled { 'wrap' } else { 'nowrap' }
		}
		.number {
			if option.enabled { 'number' } else { 'nonumber' }
		}
		.relative_number {
			if option.enabled { 'relativenumber' } else { 'norelativenumber' }
		}
		.ignore_case {
			if option.enabled { 'ignorecase' } else { 'noignorecase' }
		}
		.gdefault {
			if option.enabled { 'gdefault' } else { 'nogdefault' }
		}
	}
}

pub fn option_possibilities(query &string) []VimOption {
	names := ['wrap', 'nowrap', 'number', 'nonumber', 'relativenumber', 'norelativenumber', 'rnu',
		'nornu', 'ignorecase', 'noignorecase', 'ic', 'noic', 'gdefault', 'gd', 'nogdefault', 'nogd']
	mut result := []VimOption{}
	for name in names {
		if name.starts_with(*query) { result << option_from(&name) or { continue } }
	}
	return result
}

pub fn option_possible_commands(query &string) InterceptResult {
	mut tokens := query.split(' ')
	prefix := tokens.pop()
	mut before := []VimOption{}
	for token in tokens { before << option_from(&token) or { return InterceptResult{} } }
	mut result := InterceptResult{}
	for possibility in option_possibilities(&prefix) {
		mut options := before.clone()
		options << possibility
		mut names := []string{}
		for option in options { names << option_to_string(option) }
		result.items << InterceptItem{ text: ':set ' + names.join(' '), action: node_action(ActionNode{ kind: .set_options, options: options }) }
	}
	return result
}
