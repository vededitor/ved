// SPDX-License-Identifier: GPL-3.0-or-later
module greptool

import json2

// Serde's deny_unknown_fields protects search scoping from misspelled keys.
// A native InputSource can either call this decoder or supply its equivalent.
pub fn decode_input(text &string) !Input {
	fields := json2.decode[map[string]json2.Any](*text)!
	for key in fields.keys() {
		if key !in ['regex', 'include_pattern', 'offset', 'case_sensitive', 'max_ancestor_lines',
			'context_lines'] {
			return error('unknown field `${key}`')
		}
	}
	if 'regex' !in fields { return error('missing field `regex`') }
	return json2.decode[Input](*text)
}
