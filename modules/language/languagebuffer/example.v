// SPDX-License-Identifier: GPL-3.0-or-later
module languagebuffer

// A standalone example of source-local algorithms, independent of native hosts.
pub fn example_summary() string {
	parts:=['alpha  \n', 'β\t ']
	trailing:=trailing_whitespace_ranges(&parts,none)
	indent:=IndentSize.spaces(4).with_delta(.less,IndentSize.spaces(2))
	classifier:=CharClassifier.new(none)
	preview,more:=HighlightedText{text:'  first line\nsecond line'}.first_line_preview()
	return 'languagebuffer: indent=${indent.len}; trailing_ranges=${trailing.len}; unicode_word=${classifier.is_word(`β`)}; preview="${preview.text}"; more=${more}'
}
