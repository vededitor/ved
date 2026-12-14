// SPDX-License-Identifier: GPL-3.0-or-later
// vtest vflags: -ownership
module markdownparser

fn test_line_col_parsing_and_debug() {
	for input, expected in {'10:5': 'L10:5', '42': 'L42', '+000:+0': 'L0:0', '4294967295': 'L4294967295'} {
		position := parse_line_col(&input) or { panic(input) }
		assert position.str() == expected
	}
	for input in ['', 'not a number', '10:not a number', 'not:5', '1:', ':1', '+', '-1',
		'1:2:3', ' 4', '4 ', '1_2', '4294967296', '1:4294967296', '99999999999999999999999'] {
		assert parse_line_col(&input) == none
	}
}

fn test_pathrange_leading_text_and_last_hash() {
	for input, expected in {'file.rs': 'file.rs', 'c# src/file': 'src/file', 'file.rs#': 'file.rs',
		'path#bad': 'path', 'src/é#v.rs#L3 ': 'src/é#v.rs', '  ': '', ' \t': '', ' \u2003': '', 'file.rs  ': 'file.rs  '} {
		parsed := path_with_range(&input)
		assert parsed.path.copy_text() == expected
		assert parsed.range == none
	}
	for prefix in ['', '  ', '```rust ', '```    ', '```rust code example ', '\t\u2003'] {
		input := prefix + 'src/é.rs#L15:10'
		parsed := path_with_range(&input)
		assert parsed.path.copy_text() == 'src/é.rs'
		lines := parsed.range or { panic(input) }
		assert lines.start.str() == 'L15:10'
		assert lines.start == lines.end
	}
}

fn test_pathrange_with_line_and_column() {
	for fragment, expected in {
		'L10-L20': 'L10-L20'
		'L15': 'L15-L15'
		'l5-l10': 'L5-L10'
		'L10:5-L20:15': 'L10:5-L20:15'
		'L10:5-L20': 'L10:5-L20'
		'L10-L20:15': 'L10-L20:15'
		'bad-LL1l0:5--x-2-3': 'L10:5-L2'
		'4294967296-0:0': 'L0:0-L0:0'
	} {
		input := 'src/a#b.rs#' + fragment
		parsed := path_with_range(&input)
		assert parsed.path.copy_text() == 'src/a#b.rs'
		lines := parsed.range or { panic(input) }
		assert lines.start.str() + '-' + lines.end.str() == expected
	}
}
