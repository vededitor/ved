// SPDX-License-Identifier: GPL-3.0-or-later
module zetaprompt

pub fn estimate_tokens(bytes int) int { return bytes / 3 }

// Leave some slack to avoid overflow.
pub fn apply_prompt_budget_margin(max_tokens int) int { return int(f64(max_tokens) * 0.9) }

// Ensure text fits the token budget; trim only at line boundaries.
pub fn clamp_text_to_token_count['a](text &'a string, max_tokens int) &'a string {
	if estimate_tokens(text.len) <= max_tokens { return text }
	mut end := 0
	for range in inclusive_line_ranges(text) {
		if estimate_tokens(range.end) > max_tokens { break }
		end = range.end
	}
	return &text[..end]
}

pub fn all_formats() []ZetaFormat {
	return [.v0112_middle_at_end, .v0113_ordered, .v0114180_editable_region, .v0120_git_merge_markers,
		.v0131_git_merge_markers_prefix, .v0211_prefill, .v0211_seed_coder, .v0331_seed_coder_model_py,
		.v0226_hashline, .v0304_variable_edit, .v0304_seed_no_edits, .v0306_seed_multi_regions,
		.v0316_seed_multi_regions, .v0317_seed_multi_regions, .v0318_seed_multi_regions,
		.v0327_single_file, .v0420_diagnostics, .v0608_qwen_multi_regions, .v0615_hash_regions]
}

pub fn (format ZetaFormat) str() string {
	return match format {
		.v0112_middle_at_end { 'V0112MiddleAtEnd' }
		.v0113_ordered { 'V0113Ordered' }
		.v0114180_editable_region { 'V0114180EditableRegion' }
		.v0120_git_merge_markers { 'V0120GitMergeMarkers' }
		.v0131_git_merge_markers_prefix { 'V0131GitMergeMarkersPrefix' }
		.v0211_prefill { 'V0211Prefill' }
		.v0211_seed_coder { 'V0211SeedCoder' }
		.v0331_seed_coder_model_py { 'V0331SeedCoderModelPy' }
		.v0226_hashline { 'v0226Hashline' }
		.v0304_variable_edit { 'V0304VariableEdit' }
		.v0304_seed_no_edits { 'V0304SeedNoEdits' }
		.v0306_seed_multi_regions { 'V0306SeedMultiRegions' }
		.v0316_seed_multi_regions { 'V0316SeedMultiRegions' }
		.v0317_seed_multi_regions { 'V0317SeedMultiRegions' }
		.v0318_seed_multi_regions { 'V0318SeedMultiRegions' }
		.v0327_single_file { 'V0327SingleFile' }
		.v0420_diagnostics { 'V0420Diagnostics' }
		.v0608_qwen_multi_regions { 'V0608QwenMultiRegions' }
		.v0615_hash_regions { 'V0615HashRegions' }
	}
}

pub fn parse_format(name &string) !ZetaFormat {
	// Rust full lowercase expands U+0130 to i + combining dot; V rune
	// lowercase is one-to-one and would otherwise accept a different format.
	lower := name.replace('İ', 'i\u0307').to_lower()
	// Exact case-insensitive matches take priority over substring ambiguity.
	for variant in all_formats() { if variant.str().to_lower() == lower { return variant } }
	mut found := ?ZetaFormat(none)
	for variant in all_formats() {
		if variant.str().to_lower().contains(lower) {
			if found != none {
				return error('`${*name}` matched more than one of:\n${format_options_as_string()}')
			}
			found = variant
		}
	}
	return found or { return error('`${*name}` did not match any of:\n${format_options_as_string()}') }
}

pub fn format_options_as_string() string {
	mut out := ''
	for variant in all_formats() { out += '- ${variant.str()}\n' }
	return out
}

// Serde aliases are distinct from the source's substring parse method.
pub fn deserialize_format(name &string) !ZetaFormat {
	if *name == 'Zeta2' { return .v0211_seed_coder }
	if *name == 'Zeta2.1' { return .v0318_seed_multi_regions }
	for variant in all_formats() { if variant.str() == *name { return variant } }
	return error('unknown ZetaFormat `${*name}`')
}

pub fn special_tokens_for_format(format ZetaFormat) []string {
	return match format {
		.v0112_middle_at_end { v0112_special_tokens() }
		.v0113_ordered { v0113_special_tokens() }
		.v0114180_editable_region { v0114180_special_tokens() }
		.v0120_git_merge_markers { v0120_special_tokens() }
		.v0131_git_merge_markers_prefix { v0131_special_tokens() }
		.v0211_prefill { v0211_special_tokens() }
		.v0211_seed_coder, .v0331_seed_coder_model_py, .v0304_seed_no_edits {
			seed_special_tokens()
		}
		.v0226_hashline { hashline_special_tokens() }
		.v0304_variable_edit { variable_edit_special_tokens() }
		.v0306_seed_multi_regions {
			[seed_fim_suffix, seed_fim_prefix, seed_fim_middle, seed_file_marker, start_marker,
				separator, end_marker, cursor_marker, marker_tag_prefix]
		}
		.v0316_seed_multi_regions, .v0318_seed_multi_regions, .v0420_diagnostics,
		.v0327_single_file, .v0615_hash_regions {
			[seed_fim_suffix, seed_fim_prefix, seed_fim_middle, seed_file_marker, marker_end,
				cursor_marker, marker_tag_prefix]
		}
		.v0317_seed_multi_regions {
			[seed_fim_suffix, seed_fim_prefix, seed_fim_middle, seed_file_marker, marker_end,
				cursor_marker, relative_marker_tag_prefix]
		}
		.v0608_qwen_multi_regions {
			[fim_prefix, fim_suffix, fim_middle, file_separator, qwen_end_marker, cursor_marker,
				marker_tag_prefix]
		}
	}
}

pub fn v0112_special_tokens() []string {
	return [fim_prefix, fim_suffix, fim_middle, file_separator, cursor_marker]
}

pub fn v0113_special_tokens() []string {
	return [fim_prefix, fim_suffix, fim_middle, file_separator, cursor_marker]
}

pub fn v0114180_special_tokens() []string { return v0113_special_tokens() }

pub fn v0120_special_tokens() []string {
	return [fim_prefix, fim_suffix, fim_middle, file_separator, start_marker, separator, end_marker,
		cursor_marker]
}

pub fn v0131_special_tokens() []string {
	return [fim_prefix, fim_suffix, fim_middle, file_separator, start_marker, separator, end_marker,
		cursor_marker]
}

pub fn v0211_special_tokens() []string { return v0131_special_tokens() }

pub fn seed_special_tokens() []string {
	return [seed_fim_suffix, seed_fim_prefix, seed_fim_middle, seed_file_marker, start_marker,
		separator, end_marker, cursor_marker]
}

pub fn hashline_special_tokens() []string {
	return [set_command_marker, '<|set_range|>', insert_command_marker, no_edits_command_marker,
		cursor_marker, file_separator, fim_prefix, fim_suffix, fim_middle]
}

pub fn variable_edit_special_tokens() []string {
	return [fim_prefix, fim_suffix, fim_middle, file_separator, cursor_marker]
}

pub fn prompt_input_contains_special_tokens(input &Zeta2PromptInput, format ZetaFormat) bool {
	text := input.cursor_excerpt.get()
	for token in special_tokens_for_format(format) {
		if token.ends_with('\n') {
			line_token := token[..token.len - 1]
			for line in rust_lines(text) { if line == line_token { return true } }
		} else if text.contains(token) {
			return true
		}
	}
	return false
}

pub fn max_prompt_tokens_for_format(format ZetaFormat) int {
	return match format {
		.v0615_hash_regions { 8000 }
		.v0420_diagnostics { 8192 }
		.v0327_single_file { 16384 }
		else { 4096 }
	}
}

// Returns (editable token limit, context token limit).
pub fn token_limits_for_format(format ZetaFormat) (int, int) {
	match format {
		.v0112_middle_at_end, .v0113_ordered { return 150, 350 }
		.v0114180_editable_region { return 180, 350 }
		.v0615_hash_regions { return 8000, 0 }
		.v0304_variable_edit { return 1024, 0 }
		else { return 350, 150 }
	}
}

pub fn stop_tokens_for_format(format ZetaFormat) []string {
	return match format {
		.v0226_hashline { [no_edits_command_marker] }
		.v0316_seed_multi_regions, .v0317_seed_multi_regions, .v0318_seed_multi_regions,
		.v0420_diagnostics, .v0327_single_file, .v0615_hash_regions {
			[marker_end]
		}
		.v0608_qwen_multi_regions { [qwen_end_marker] }
		else { []string{} }
	}
}

// Exhaustive by design: every added format needs response-only SFT delimiters.
pub fn training_delimiters_for_format(format ZetaFormat) TrainingDelimiters {
	return match format {
		.v0211_seed_coder, .v0331_seed_coder_model_py, .v0304_seed_no_edits,
		.v0306_seed_multi_regions, .v0316_seed_multi_regions, .v0317_seed_multi_regions,
		.v0318_seed_multi_regions, .v0327_single_file, .v0420_diagnostics, .v0615_hash_regions {
			TrainingDelimiters{seed_fim_suffix, seed_fim_middle}
		}
		.v0608_qwen_multi_regions { TrainingDelimiters{fim_prefix, fim_middle} }
		.v0112_middle_at_end, .v0113_ordered, .v0114180_editable_region {
			TrainingDelimiters{file_separator, '<|fim_middle|>updated\n'}
		}
		.v0120_git_merge_markers { TrainingDelimiters{file_separator, separator} }
		.v0131_git_merge_markers_prefix, .v0211_prefill {
			TrainingDelimiters{file_separator, fim_middle}
		}
		.v0226_hashline { TrainingDelimiters{file_separator, hashline_end_marker} }
		.v0304_variable_edit { TrainingDelimiters{file_separator, fim_prefix} }
	}
}

pub fn max_edit_event_count_for_format(_ ZetaFormat) int { return 6 }

pub fn output_end_marker_for_format(format ZetaFormat) ?string {
	return match format {
		.v0120_git_merge_markers, .v0131_git_merge_markers_prefix, .v0211_prefill,
		.v0211_seed_coder, .v0331_seed_coder_model_py, .v0304_seed_no_edits,
		.v0306_seed_multi_regions {
			end_marker
		}
		.v0316_seed_multi_regions, .v0318_seed_multi_regions, .v0420_diagnostics,
		.v0317_seed_multi_regions, .v0327_single_file, .v0615_hash_regions {
			marker_end
		}
		.v0608_qwen_multi_regions { qwen_end_marker }
		else { none }
	}
}

pub fn excerpt_ranges_for_format(format ZetaFormat, ranges &ExcerptRanges) (ByteRange, ByteRange) {
	match format {
		.v0112_middle_at_end, .v0113_ordered {
			return ranges.editable_150, ranges.editable_150_context_350
		}
		.v0114180_editable_region { return ranges.editable_180, ranges.editable_180_context_350 }
		.v0327_single_file {
			return ranges.editable_350_context_150, ranges.context_8192 or { ranges.editable_350_context_150 }
		}
		.v0615_hash_regions {
			context := ranges.context_8192 or { ranges.editable_350_context_150 }
			return context, context
		}
		.v0304_variable_edit {
			context := ranges.editable_350_context_1024 or { ranges.editable_350_context_512 or { ranges.editable_350_context_150 } }
			return context, context
		}
		else { return ranges.editable_350, ranges.editable_350_context_150 }
	}
}

pub fn excerpt_range_for_format(format ZetaFormat, ranges &ExcerptRanges) (ByteRange, ByteRange) {
	return excerpt_ranges_for_format(format, ranges)
}
