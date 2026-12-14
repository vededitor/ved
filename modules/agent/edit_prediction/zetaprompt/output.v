// SPDX-License-Identifier: GPL-3.0-or-later
module zetaprompt

// Empty patches are identified by the source's line-count rule, including its
// treatment of headers; this is not replaced by a heuristic change detector.
pub fn seed_no_edits_output(patch &string) ?string {
	if rust_lines(patch).len <= 3 { return seed_no_edits + end_marker }
	return none
}

fn style_for_format(format ZetaFormat) MarkerStyle {
	return match format {
		.v0306_seed_multi_regions { .v0306 }
		.v0316_seed_multi_regions { .v0316 }
		.v0317_seed_multi_regions { .v0317 }
		else { .v0318 }
	}
}

pub fn encode_patch_as_output_for_format(format ZetaFormat, old_text &string, patch &string, cursor ?int, adapters &Adapters) !OptionalText {
	mut result := OptionalText{}
	match format {
		.v0226_hashline {
			result = OptionalText{ value: patch_to_edit_commands(old_text, patch, cursor)! }
		}
		.v0304_variable_edit {
			result = OptionalText{ value: patch_to_variable_edit_output(old_text, patch, cursor)! }
		}
		.v0304_seed_no_edits, .v0306_seed_multi_regions {
			result = OptionalText{ value: seed_no_edits_output(patch) }
		}
		.v0316_seed_multi_regions, .v0318_seed_multi_regions, .v0420_diagnostics,
		.v0608_qwen_multi_regions, .v0317_seed_multi_regions, .v0327_single_file {
			if rust_lines(patch).len > 3 { return OptionalText{} }
			mut tag := ''
			if format == .v0317_seed_multi_regions {
				tag = adapters.marker_tag(0, true)!
			} else {
				offsets := adapters.marker_offsets(style_for_format(format), old_text)!
				number := adapters.nearest_marker_number(cursor, &offsets)!
				tag = adapters.marker_tag(number, false)!
			}
			ending := if format == .v0608_qwen_multi_regions { qwen_end_marker } else { marker_end }
			result = OptionalText{ value: tag + tag + ending }
		}
		else {}
	}
	return result
}

// Cursor location in new text after applying the first diff hunk.
pub fn cursor_in_new_text(cursor ?int, first_hunk ?int, new_text &string) ?int {
	if value := cursor { return min_int((first_hunk or { 0 }) + value, new_text.len) }
	return none
}

// Expected training output from a patch whose cursor marker was extracted.
pub fn format_expected_output(input &Zeta2PromptInput, format ZetaFormat, patch &string, cursor ?int, adapters &Adapters) !string {
	if format == .v0615_hash_regions {
		return adapters.encode_hash_patch(input, patch, cursor, &cursor_marker)
	}
	region := resolve_cursor_region(input, format, adapters)!
	mut old_editable := region.context[region.editable_range.start..region.editable_range.end]
	if old_editable.len > 0 && !old_editable.ends_with('\n') { old_editable += '\n' }
	// Hashline, variable edits and empty multi-region patches have own encoders.
	encoded := encode_patch_as_output_for_format(format, &old_editable, patch, cursor, adapters)!
	if text := encoded.value { return text }
	empty_patch := rust_lines(patch).len <= 3
	match format {
		.v0316_seed_multi_regions, .v0318_seed_multi_regions, .v0420_diagnostics,
		.v0608_qwen_multi_regions, .v0327_single_file, .v0317_seed_multi_regions {
			applied := adapters.apply_diff(patch, &old_editable)!
			cursor_new := cursor_in_new_text(cursor, applied.first_hunk_offset, &applied.text)
			ending := if format == .v0608_qwen_multi_regions { qwen_end_marker } else { marker_end }
			return adapters.encode_marker_span(style_for_format(format), &old_editable, &applied.text, cursor_new, &cursor_marker, &ending)
		}
		else {
			mut result := ''
			mut first_hunk := ?int(none)
			if empty_patch {
				result = old_editable.clone()
			} else {
				applied := adapters.apply_diff(patch, &old_editable)!
				result = applied.text.clone()
				first_hunk = applied.first_hunk_offset
			}
			if value := cursor {
				hunk_start := if empty_patch { 0 } else { first_hunk or { 0 } }
				offset := min_int(hunk_start + value, result.len)
				result = result[..offset] + cursor_marker + result[offset..]
			}
			if result.len > 0 && !result.ends_with('\n') { result += '\n' }
			if marker := output_end_marker_for_format(format) { result += marker }
			return result
		}
	}
}

pub fn parsed_output_from_editable_region(range ByteRange, new_text string) ParsedOutput {
	mut text := new_text
	mut cursor := ?int(none)
	if offset := text.index(cursor_marker) {
		cursor = offset
		text = text[..offset] + text[offset + cursor_marker.len..]
	}
	return ParsedOutput{ new_editable_region: text, range_in_excerpt: range, cursor_offset_in_new_editable_region: cursor }
}

fn strip_output_end_marker['a](output &'a string, format ZetaFormat) &'a string {
	if marker := output_end_marker_for_format(format) {
		if output.ends_with(marker) { return &output[..output.len - marker.len] }
	}
	return output
}

pub fn parse_zeta2_model_output(raw_output &string, format ZetaFormat, input &Zeta2PromptInput, adapters &Adapters) !ParsedOutput {
	output := strip_output_end_marker(raw_output, format)
	region := resolve_cursor_region(input, format, adapters)!
	old := &region.context[region.editable_range.start..region.editable_range.end]
	cursor := sat_sub(region.cursor_offset, region.editable_range.start)
	mut range := region.editable_range
	mut text := ''
	match format {
		.v0226_hashline {
			text = if output_has_edit_commands(output) {
				apply_edit_commands(old, output)
			} else {
				output.clone()
			}
		}
		.v0304_variable_edit {
			edit := apply_variable_edit(region.context, output)!
			range = edit.range
			text = edit.text.clone()
		}
		.v0304_seed_no_edits {
			text = if output.starts_with(seed_no_edits) { old.clone() } else { output.clone() }
		}
		.v0306_seed_multi_regions {
			text = if output.starts_with(seed_no_edits) {
				old.clone()
			} else {
				adapters.apply_marker_span(.v0306, old, output, ?int(none))!
			}
		}
		.v0316_seed_multi_regions {
			text = adapters.apply_marker_span(.v0316, old, output, ?int(none))!
		}
		.v0318_seed_multi_regions, .v0420_diagnostics, .v0608_qwen_multi_regions,
		.v0327_single_file {
			text = adapters.apply_marker_span(.v0318, old, output, ?int(none))!
		}
		.v0317_seed_multi_regions { text = adapters.apply_marker_span(.v0317, old, output, cursor)! }
		.v0615_hash_regions {
			return error('V0615HashRegions output addresses related-file context; use parse_zeta2_model_output_as_patch')
		}
		else { text = output.clone() }
	}
	return parsed_output_from_editable_region(ByteRange{range.start + region.context_range.start, range.end + region.context_range.start}, text)
}

pub fn parse_zeta2_model_output_as_patch(output &string, format ZetaFormat, input &Zeta2PromptInput, adapters &Adapters) !string {
	if format == .v0615_hash_regions {
		return adapters.parse_hash_patch(input, output, &cursor_marker)
	}
	parsed := parse_zeta2_model_output(output, format, input, adapters)!
	return parsed_output_to_patch(input, parsed, adapters)
}

pub fn parse_zeta3_model_output_as_patch(raw_output &string, format ZetaFormat, input &Zeta3PromptInput, adapters &Adapters) !string {
	if format != .v0318_seed_multi_regions {
		return error('unsupported Zeta3 output format: ${format}')
	}
	output := strip_output_end_marker(raw_output, format)
	current := zeta3_current_file_excerpt(input) or { return error('Zeta3 input is missing current-file editable context at cursor') }
	region := resolve_zeta3_cursor_region(current.excerpt.text.get(), current.cursor_offset, &input.syntax_ranges, format, adapters)!
	old := &region.context[region.editable_range.start..region.editable_range.end]
	range := ByteRange{region.editable_range.start + region.context_range.start, region.editable_range.end + region.context_range.start}
	parsed := parsed_output_from_editable_region(range, adapters.apply_marker_span(.v0318, old, output, ?int(none))!)
	return parsed_output_to_patch_for_excerpt(input.cursor_path.get(), current.excerpt.text.get(), current.excerpt.row_range.start, parsed, adapters)
}

pub fn cursor_position_from_parsed_output(input &Zeta2PromptInput, parsed &ParsedOutput) ?CursorPosition {
	cursor := parsed.cursor_offset_in_new_editable_region or { return none }
	offset := parsed.range_in_excerpt.start
	excerpt := input.cursor_excerpt.get()
	start_row := newline_count(&excerpt[..offset])
	prefix := &parsed.new_editable_region[..min_int(cursor, parsed.new_editable_region.len)]
	row := start_row + newline_count(prefix)
	column := if last := prefix.last_index('\n') {
		cursor - last - 1
	} else {
		content_prefix := &excerpt[..offset]
		content_column := if last := content_prefix.last_index('\n') {
			offset - last - 1
		} else {
			offset
		}
		content_column + cursor
	}
	return CursorPosition{ path: input.cursor_path.get().clone(), row: row, column: column, offset: offset + cursor, editable_region_offset: cursor }
}

pub fn parsed_output_to_patch(input &Zeta2PromptInput, parsed ParsedOutput, adapters &Adapters) !string {
	return parsed_output_to_patch_for_excerpt(input.cursor_path.get(), input.cursor_excerpt.get(), 0, parsed, adapters)
}

pub fn parsed_output_to_patch_for_excerpt(path &string, excerpt &string, start_row u32, parsed ParsedOutput, adapters &Adapters) !string {
	range := parsed.range_in_excerpt
	mut old := excerpt[range.start..range.end]
	mut new_text := parsed.new_editable_region.clone()
	if new_text.len > 0 && !new_text.ends_with('\n') { new_text += '\n' }
	if old.len > 0 && !old.ends_with('\n') { old += '\n' }
	row := start_row + u32(newline_count(&excerpt[..range.start]))
	lines := u32(rust_lines(&old).len)
	diff := adapters.unified_diff(&old, &new_text, row, row, lines)!
	clean_path := path.trim_left('/')
	formatted := '--- a/${clean_path}\n+++ b/${clean_path}\n${diff}'
	return adapters.encode_cursor_in_patch(&formatted, parsed.cursor_offset_in_new_editable_region)
}
