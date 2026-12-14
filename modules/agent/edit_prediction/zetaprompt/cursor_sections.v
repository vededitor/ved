// SPDX-License-Identifier: GPL-3.0-or-later
module zetaprompt

pub fn v0112_write_cursor_excerpt_section(mut prompt TextBuffer, path &string, context &string, editable ByteRange, cursor int) {
	prompt.text += '${file_separator}${*path}\n${fim_prefix}\n'
	prompt.text += context[..editable.start]
	prompt.text += '${fim_suffix}\n'
	prompt.text += context[editable.end..]
	ensure_newline(mut prompt)
	prompt.text += '${fim_middle}current\n'
	append_cursor_region(mut prompt, context, editable, cursor)
	ensure_newline(mut prompt)
	prompt.text += '${fim_middle}updated\n'
}

pub fn v0113_write_cursor_excerpt_section(mut prompt TextBuffer, path &string, context &string, editable ByteRange, cursor int) {
	prompt.text += '${file_separator}${*path}\n${fim_prefix}\n'
	prompt.text += context[..editable.start]
	ensure_newline(mut prompt)
	prompt.text += '${fim_middle}current\n'
	append_cursor_region(mut prompt, context, editable, cursor)
	ensure_newline(mut prompt)
	prompt.text += '${fim_suffix}\n'
	prompt.text += context[editable.end..]
	ensure_newline(mut prompt)
	prompt.text += '${fim_middle}updated\n'
}

pub fn v0120_write_cursor_excerpt_section(mut prompt TextBuffer, path &string, context &string, editable ByteRange, cursor int) {
	prompt.text += '${file_separator}${*path}\n${fim_prefix}'
	prompt.text += context[..editable.start]
	prompt.text += fim_suffix
	prompt.text += context[editable.end..]
	ensure_newline(mut prompt)
	prompt.text += '${fim_middle}${start_marker}'
	append_cursor_region(mut prompt, context, editable, cursor)
	ensure_newline(mut prompt)
	prompt.text += separator
}

pub fn v0131_write_cursor_excerpt_section(mut prompt TextBuffer, path &string, context &string, editable ByteRange, cursor int) {
	prompt.text += '${file_separator}${*path}\n${fim_prefix}'
	prompt.text += context[..editable.start]
	prompt.text += start_marker
	append_cursor_region(mut prompt, context, editable, cursor)
	ensure_newline(mut prompt)
	prompt.text += '${separator}${fim_suffix}'
	prompt.text += context[editable.end..]
	ensure_newline(mut prompt)
	prompt.text += fim_middle
}

fn append_cursor_region(mut out TextBuffer, context &string, range ByteRange, cursor int) {
	out.text += context[range.start..cursor]
	out.text += cursor_marker
	out.text += context[cursor..range.end]
}

pub fn seed_build_cursor_prefix_section(path &string, context &string, editable ByteRange, cursor int) string {
	mut section := TextBuffer{ text: '${seed_file_marker}${*path}\n' }
	section.text += context[..editable.start]
	section.text += start_marker
	append_cursor_region(mut section, context, editable, cursor)
	ensure_newline(mut section)
	section.text += separator
	return section.text
}

pub fn seed_write_cursor_excerpt_section(mut prompt TextBuffer, path &string, context &string, editable ByteRange, cursor int) {
	prompt.text += seed_build_cursor_prefix_section(path, context, editable, cursor)
}

pub fn seed_build_suffix_section(context &string, editable ByteRange) string {
	mut section := TextBuffer{ text: seed_fim_suffix + context[editable.end..] }
	ensure_newline(mut section)
	return section.text
}

pub fn qwen_build_suffix_section(context &string, editable ByteRange) string {
	mut section := TextBuffer{ text: fim_suffix + context[editable.end..] }
	ensure_newline(mut section)
	return section.text
}

pub fn variable_edit_write_cursor_excerpt_section(mut prompt TextBuffer, path &string, context &string, cursor int) {
	prompt.text += '${file_separator}${*path}\n'
	prompt.text += context[..cursor]
	prompt.text += cursor_marker
	prompt.text += context[cursor..]
	ensure_newline(mut prompt)
	prompt.text += '${fim_prefix}\n'
}

pub fn hashline_write_cursor_excerpt_section(mut prompt TextBuffer, path &string, context &string, editable ByteRange, cursor int) {
	prompt.text += '${file_separator}${*path}\n${fim_prefix}\n'
	prompt.text += context[..editable.start]
	prompt.text += hashline_start_marker
	hashline_write_editable_region(mut prompt, &context[editable.start..editable.end], sat_sub(cursor, editable.start))
	ensure_newline(mut prompt)
	prompt.text += '${fim_suffix}\n'
	prompt.text += context[editable.end..]
	ensure_newline(mut prompt)
	prompt.text += '${hashline_end_marker}\n'
}

fn build_multi_cursor_prefix(path &string, context &string, editable ByteRange, cursor int, file_marker &string, style MarkerStyle, adapters &Adapters) !string {
	mut section := TextBuffer{ text: '${*file_marker}${*path}\n' }
	section.text += context[..editable.start]
	if style == .v0306 { section.text += start_marker }
	section.text += adapters.write_marked(style, &context[editable.start..editable.end], cursor - editable.start, &cursor_marker)!
	ensure_newline(mut section)
	if style == .v0306 { section.text += separator }
	return section.text
}

pub fn build_v0306_cursor_prefix(path &string, context &string, editable ByteRange, cursor int, adapters &Adapters) !string {
	return build_multi_cursor_prefix(path, context, editable, cursor, &seed_file_marker, .v0306, adapters)
}

pub fn build_v0316_cursor_prefix(path &string, context &string, editable ByteRange, cursor int, adapters &Adapters) !string {
	return build_multi_cursor_prefix(path, context, editable, cursor, &seed_file_marker, .v0316, adapters)
}

pub fn build_v0317_cursor_prefix(path &string, context &string, editable ByteRange, cursor int, adapters &Adapters) !string {
	return build_multi_cursor_prefix(path, context, editable, cursor, &seed_file_marker, .v0317, adapters)
}

pub fn build_v0318_cursor_prefix(path &string, context &string, editable ByteRange, cursor int, file_marker &string, adapters &Adapters) !string {
	return build_multi_cursor_prefix(path, context, editable, cursor, file_marker, .v0318, adapters)
}

pub fn build_v0615_cursor_prefix(path &string, context &string, editable ByteRange, cursor int, adapters &Adapters) !string {
	mut section := TextBuffer{ text: '${seed_file_marker}${*path}\n' }
	section.text += context[..editable.start]
	text := &context[editable.start..editable.end]
	markers := adapters.hash_markers(text)!
	section.text += adapters.render_hash_snippet(text, &markers, cursor - editable.start, &cursor_marker)!
	ensure_newline(mut section)
	return section.text
}

pub fn write_cursor_excerpt_section_for_format(format ZetaFormat, mut prompt TextBuffer, path &string, context &string, editable ByteRange, cursor int, adapters &Adapters) ! {
	match format {
		.v0112_middle_at_end {
			v0112_write_cursor_excerpt_section(mut prompt, path, context, editable, cursor)
		}
		.v0113_ordered, .v0114180_editable_region {
			v0113_write_cursor_excerpt_section(mut prompt, path, context, editable, cursor)
		}
		.v0120_git_merge_markers {
			v0120_write_cursor_excerpt_section(mut prompt, path, context, editable, cursor)
		}
		.v0131_git_merge_markers_prefix, .v0211_prefill {
			v0131_write_cursor_excerpt_section(mut prompt, path, context, editable, cursor)
		}
		.v0211_seed_coder, .v0331_seed_coder_model_py, .v0304_seed_no_edits {
			seed_write_cursor_excerpt_section(mut prompt, path, context, editable, cursor)
		}
		.v0226_hashline {
			hashline_write_cursor_excerpt_section(mut prompt, path, context, editable, cursor)
		}
		.v0304_variable_edit {
			variable_edit_write_cursor_excerpt_section(mut prompt, path, context, cursor)
		}
		.v0306_seed_multi_regions {
			prompt.text += build_v0306_cursor_prefix(path, context, editable, cursor, adapters)!
		}
		.v0316_seed_multi_regions {
			prompt.text += build_v0316_cursor_prefix(path, context, editable, cursor, adapters)!
		}
		.v0317_seed_multi_regions {
			prompt.text += build_v0317_cursor_prefix(path, context, editable, cursor, adapters)!
		}
		.v0318_seed_multi_regions, .v0420_diagnostics, .v0327_single_file {
			prompt.text += build_v0318_cursor_prefix(path, context, editable, cursor, &seed_file_marker, adapters)!
		}
		.v0608_qwen_multi_regions {
			prompt.text += build_v0318_cursor_prefix(path, context, editable, cursor, &file_separator, adapters)!
		}
		.v0615_hash_regions {
			prompt.text += build_v0615_cursor_prefix(path, context, editable, cursor, adapters)!
		}
	}
}
