// SPDX-License-Identifier: GPL-3.0-or-later
module promptformat

import math
import sync.arc

pub fn resolved_excerpt_ranges_for_format(host &Host, input &PromptInput, format ZetaFormat) (Range, Range) {
	resolved := host.resolve_cursor_region(input, format)
	editable := Range{ start: resolved.context_range.start + resolved.editable_range_in_context.start, end: resolved.context_range.start + resolved.editable_range_in_context.end }
	return editable, resolved.context_range
}

pub fn run_format_prompt(host &Host, mut example Example, args &FormatPromptArgs, app_state arc.Arc[NativeResource], progress &ExampleProgress, cx arc.Arc[NativeResource]) ! {
	host.retrieve_context(mut example, app_state.clone(), progress, [ContextRetrievalType.lsp], false, cx.clone())!
	if args.provider.kind in [.teacher_jumps, .teacher_jumps_non_batching] {
		if mut input := example.prompt_inputs {
			host.ensure_cursor_file_excerpt(mut input)
			example.prompt_inputs = input
		}
	}
	step := host.start_progress(progress, .format_prompt)
	input := example.prompt_inputs or { return error('prompt_inputs must be set after context retrieval') }
	match args.provider.kind {
		.teacher, .teacher_non_batching {
			status := 'formatting teacher prompt'
			host.set_substatus(&step, &status)
			editable, context := resolved_excerpt_ranges_for_format(host, &input, args.provider.format)
			prompt := teacher_format_prompt(host, &example, editable, context, args.provider.format == .v0420_diagnostics)
			example.prompt = ExamplePrompt{ input: prompt, provider: args.provider }
		}
		.teacher_jumps, .teacher_jumps_non_batching {
			status := 'formatting teacher jumps prompt'
			host.set_substatus(&step, &status)
			prompt := jumps_format_prompt(host, &example, args.related_files_budget)!
			example.prompt = ExamplePrompt{ input: prompt, provider: args.provider }
		}
		.zeta2 {
			status := 'formatting zeta2 prompt'
			host.set_substatus(&step, &status)
			prompt := host.format_zeta_prompt(&input, args.provider.format)
			prefill := host.get_prefill(&input, args.provider.format)
			mut expected := ?string(none)
			if example.spec.expected_patches.len > 0 {
				patch := &example.spec.expected_patches[0]
				if output := host.format_expected_output(&input, args.provider.format, &patch.patch, patch.cursor_offset) {
					expected = output
				}
			}
			mut rejected := ?string(none)
			if patch := example.spec.rejected_patch {
				if output := host.format_expected_output(&input, args.provider.format, &patch, ?int(none)) {
					rejected = output
				}
			}
			if value := prompt {
				example.prompt = ExamplePrompt{ input: value, expected_output: expected, rejected_output: rejected, provider: args.provider, prefill: prefill }
			} else {
				example.prompt = none
			}
		}
		.other { panic('Cannot format prompt for ${args.provider}') }
	}
}

pub fn teacher_format_prompt(host &Host, example &Example, editable Range, context Range, include_diagnostics bool) string {
	history := teacher_format_edit_history(&example.spec.edit_history)
	related := teacher_format_context(host, example)
	excerpt := teacher_format_cursor_excerpt(example, editable, context)
	diagnostics := if include_diagnostics {
		'# 4. Diagnostics\n\n' + teacher_format_diagnostics(host, example)
	} else {
		''
	}
	name := 'teacher.md'
	template := host.get_prompt(&name)
	return template.replace('{{context}}', related).replace('{{edit_history}}', history).replace('{{diagnostics}}', diagnostics).replace('{{cursor_excerpt}}', excerpt)
}

pub fn teacher_parse(host &Host, example &Example, response &string) !ParseResult {
	if last := extract_last_codeblock(response) {
		if last.trim_space() == no_edits { return ParseResult{} }
	}
	if response.trim_right(' \n`').ends_with(no_edits) { return ParseResult{} }
	region := extract_editable_region(response)!
	cursor_offset := region.index(user_cursor_marker)
	mut new_region := region.replace(user_cursor_marker, '')
	prompt := example.prompt or { return error('example prompt missing') }
	old_region := extract_editable_region(&prompt.input)!.replace(user_cursor_marker, '')
	input := example.prompt_inputs or { return error('example is missing prompt inputs') }
	if old_region.starts_with('\n') && !new_region.starts_with('\n') {
		new_region = '\n' + new_region
	}
	mut found := ?int(none)
	mut best_distance := int(0x7fffffff)
	mut search := 0
	for search <= input.cursor_excerpt.len {
		relative := input.cursor_excerpt[search..].index(old_region) or { break }
		position := search + relative
		distance := math.abs(position - input.cursor_offset_in_excerpt)
		if distance < best_distance {
			found = position
			best_distance = distance
		}
		search = position + math.max(1, old_region.len)
	}
	offset := found or { return error('editable region not found in prompt content') }
	start_line := input.cursor_excerpt[..offset].count('\n')
	line_count := rust_lines(&old_region).len
	diff := host.unified_diff_with_context(&old_region, &new_region, u32(start_line), u32(start_line), u32(line_count))
	patch := '--- a/${example.spec.cursor_path}\n+++ b/${example.spec.cursor_path}\n${diff}'
	mut actual_cursor := ?ActualCursor(none)
	if cursor := cursor_offset {
		actual_cursor = host.actual_cursor(&example.spec.cursor_path, cursor, &new_region, &input.cursor_excerpt, offset, start_line)
	}
	return ParseResult{ patch: patch, cursor: actual_cursor }
}

pub fn teacher_format_edit_history(history &string) string {
	lines := rust_lines(history)
	if lines.len == 0 { return '(No edit history)'.to_owned() }
	if lines.len > max_history_lines {
		return lines[lines.len - max_history_lines..].join('\n') + '\n[...truncated...]'
	}
	return lines.join('\n')
}

pub fn teacher_format_context(host &Host, example &Example) string {
	input := example.prompt_inputs or { return '(No context)'.to_owned() }
	files := input.related_files or { return '(No context)'.to_owned() }
	if files.len == 0 { return '(No context)'.to_owned() }
	prefix := '`````'
	suffix := '`````\n\n'
	return host.related_files_within_budget(&files, &prefix, &suffix, 1024)
}

pub fn teacher_format_cursor_excerpt(example &Example, editable Range, context Range) string {
	input := example.prompt_inputs or { panic('missing prompt inputs') }
	excerpt := &input.cursor_excerpt
	cursor := input.cursor_offset_in_excerpt
	return '`````${example.spec.cursor_path}\n' + excerpt[context.start..editable.start] + editable_region_start + excerpt[editable.start..cursor] + user_cursor_marker + excerpt[cursor..editable.end] + editable_region_end + excerpt[editable.end..context.end] + '\n`````'
}

pub fn extract_editable_region(text &string) !string {
	start := if pos := text.last_index(editable_region_start) {
		pos + editable_region_start.len
	} else {
		0
	}
	end := text.last_index(editable_region_end) or { text.len }
	if start >= end { return error('Invalid editable region markers') }
	region := text[start..end]
	return region.trim_string_right('\n')
}

pub fn teacher_format_diagnostics(host &Host, example &Example) string {
	input := example.prompt_inputs or { return 'No Diagnostics'.to_owned() }
	mut cursor_row := ?u32(none)
	if start_row := input.excerpt_start_row {
		cursor_row = start_row + u32(input.cursor_excerpt[..input.cursor_offset_in_excerpt].count('\n'))
	}
	diagnostic := host.active_diagnostics_with_budget(&input.active_buffer_diagnostics, cursor_row, 2000)
	stripped := diagnostic.trim_string_left('<filename>diagnostics\n')
	return if stripped.len == 0 { 'No Diagnostics'.to_owned() } else { stripped }
}
