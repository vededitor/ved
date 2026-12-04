// SPDX-License-Identifier: GPL-3.0-or-later
module readfiletool

import math

pub fn (tool &ReadFileTool) initial_title(input &InputPayload) string {
	if value := input.input {
		resolved := tool.project.call(&Request{ op: .find_short_project_path, path: value.path.clone() }) or { return 'Read file' }
		if resolved.present {
			if start := value.start_line {
				if end := value.end_line {
					return 'Read file `${resolved.path}` (lines ${start}-${end})'
				}
				return 'Read file `${resolved.path}` (from line ${start})'
			}
			return 'Read file `${resolved.path}`'
		}
	}
	return 'Read file'
}

pub fn (task ReadTask) complete() !ResultContent {
	tool := task.tool.get()
	event_stream := &task.event_stream
	input := task.input.input or { return error(task.input.error_message) }
	// Fast path: global skills bypass worktree resolution, images and action log.
	skill := tool.project.call(&Request{ op: .resolve_global_skill, path: input.path.clone() })!
	if skill.present {
		loaded := tool.project.call(&Request{ op: .load_global_skill, path: skill.path.clone() })!
		return read_global_skill_file(&skill.path, loaded.text.clone(), input.start_line, input.end_line, &input.path, event_stream)!
	}
	roots := tool.project.call(&Request{ op: .canonicalize_worktree_roots })!
	resolved := tool.project.call(&Request{ op: .resolve_project_path, path: input.path.clone(), roots: roots.roots.clone() })!
	absolute := tool.project.call(&Request{ op: .absolute_path, project_path: resolved.path.clone() })!
	if !absolute.present { return error('Failed to convert ${input.path} to absolute path') }
	// Preserve source order: global exclusions/private, worktree exclusions/private.
	for op in [Operation.global_excluded, .global_private, .worktree_excluded, .worktree_private] {
		settings := tool.project.call(&Request{ op: op, project_path: resolved.path.clone() })!
		if settings.flag {
			where := if op in [.global_excluded, .global_private] { 'global' } else { 'worktree' }
			setting := if op in [.global_excluded, .worktree_excluded] {
				'file_scan_exclusions'
			} else {
				'private_files'
			}
			return error('Cannot read file because its path matches the ${where} `${setting}` setting: ${input.path}')
		}
	}
	directory := tool.project.call(&Request{ op: .is_directory, path: absolute.path.clone() })!
	if directory.flag {
		return error('${input.path} is a directory, not a file. Use the list_directory tool to explore directory contents.')
	}
	if canonical_target := resolved.canonical_target {
		tool.project.call(&Request{ op: .authorize_symlink, path: input.path.clone(), canonical_target: canonical_target.clone() })!
	}
	line := if value := input.start_line { ?u32(math.max(value, u32(1))) } else { ?u32(none) }
	event_stream.call(&Request{ op: .update_location, path: absolute.path.clone(), line: line })!
	image_check := tool.project.call(&Request{ op: .is_image, project_path: resolved.path.clone() })!
	if image_check.flag {
		image := tool.project.call(&Request{ op: .open_image, project_path: resolved.path.clone() })!
		processed := tool.project.call(&Request{ op: .process_image, content: ResultContent{ kind: .image, image: if value := image.image {
			value.clone()
		} else {
			none
		} } }) or { return error('processing image: ${err}') }
		image_data := processed.image or { return error('processing image: image adapter returned no image') }
		result := ResultContent{ kind: .image, image: image_data.clone() }
		event_stream.call(&Request{ op: .update_content, content: result.clone(), tag: 'image/png' })!
		return result
	}
	// The host performs the source's race between opening and user cancellation.
	opened := tool.project.call(&Request{ op: .open_buffer_or_cancel, project_path: resolved.path.clone() })!
	if opened.flag { return error('File read cancelled by user') }
	buffer := &opened.buffer
	if !buffer.exists { return error('${input.path} not found') }
	mut anchor := Point{}
	mut is_outline_response := false
	mut result_text := ''
	if input.start_line != none || input.end_line != none {
		start, end := resolve_line_range(input.start_line, input.end_line)
		start_row := start - 1
		lines := inclusive_lines(&buffer.text)
		max_row := u32(buffer.text.count('\n'))
		if start_row <= max_row {
			mut column := u32(0)
			if u64(start_row) < u64(lines.len) {
				for ch in lines[int(start_row)].bytes() {
					if ch == ` ` || ch == `\t` { column++ } else { break }
				}
			}
			anchor = Point{ row: start_row, column: column }
		}
		// End is already the exclusive zero-based end row. Select chunks and
		// number directly without creating an unnumbered concatenated string.
		start_index := int(math.min(u64(start_row), u64(lines.len)))
		end_index := math.max(start_index, int(math.min(u64(end), u64(lines.len))))
		selected := lines[start_index..end_index].clone()
		result_text = number_chunks(&selected, start)
		tool.action_log.call(&Request{ op: .buffer_read, buffer_id: buffer.id })!
	} else {
		outline := tool.project.call(&Request{ op: .buffer_outline, path: absolute.path.clone(), buffer_id: buffer.id })!
		tool.action_log.call(&Request{ op: .buffer_read, buffer_id: buffer.id })!
		is_outline_response = outline.flag
		if outline.flag {
			result_text = "SUCCESS: File outline retrieved. This file is too large to read all at once, so the outline below shows the file's structure with line numbers.\n\nIMPORTANT: Do NOT retry this call without line numbers - you will get the same outline.\nInstead, use the line numbers below to read specific sections by calling this tool again with start_line and end_line parameters.\n\n${outline.text}\n\nNEXT STEPS: To read a specific symbol's implementation, call read_file with the same path plus start_line and end_line from the outline above.\nFor example, to read a function shown as [L100-150], use start_line: 100 and end_line: 150."
		} else {
			result_text = format_with_line_numbers(&outline.text, 1)
		}
	}
	if tool.update_agent_location {
		tool.project.call(&Request{ op: .set_agent_location, buffer_id: buffer.id, position: anchor })!
	}
	tag := if is_outline_response { '' } else { input.path.clone() }
	markdown := markdown_block(&tag, &result_text)
	event_stream.call(&Request{ op: .update_content, content: ResultContent{ text: markdown } })!
	return ResultContent{ text: result_text }
}

pub fn (tool &ReadFileTool) replay(input ReadFileToolInput, output ResultContent, event_stream &Host) ! {
	if output.kind == .text {
		markdown := markdown_block(&input.path, &output.text)
		event_stream.call(&Request{ op: .update_content, content: ResultContent{ text: markdown } })!
	}
}
