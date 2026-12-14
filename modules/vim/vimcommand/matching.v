// SPDX-License-Identifier: GPL-3.0-or-later
module vimcommand

import modules.vim.vimmotion

pub fn parse_matching_lines(query &string, range ?CommandRange) MatchParseResult {
	chars := query.runes()
	mut at := 0
	mut invert := false
	if at < chars.len && chars[at] == `v` {
		invert = true
		at++
	}
	global := 'global'.runes()
	mut prefix := 0
	for prefix < global.len && at < chars.len && global[prefix] == chars[at] {
		prefix++
		at++
	}
	if !invert && at < chars.len && chars[at] == `!` {
		invert = true
		at++
	}
	effective := range or { CommandRange{ start: Position{ kind: .line, row: 0 }, end: Position{ kind: .last_line } } }
	if at >= chars.len { return MatchParseResult{} }
	delimiter := chars[at]
	at++
	if vimmotion.rust_is_alphanumeric(delimiter) || delimiter in [`"`, `|`, `'`, `!`] {
		return MatchParseResult{}
	}
	mut search := []rune{}
	mut escaped := false
	for at < chars.len {
		c := chars[at]
		at++
		if escaped {
			escaped = false
			if c != `(` && c != `)` && c != delimiter { search << `\\` }
			search << c
		} else if c == `\\` {
			escaped = true
		} else if c == delimiter {
			break
		} else {
			if c == `(` || c == `)` { search << `\\` }
			search << c
		}
	}
	return MatchParseResult{ values: [MatchParse{ remaining: chars[at..].string(), range: effective, search: search.string(), invert: invert }] }
}

fn compile_regex(host &Host, pattern &string) !NativeReply {
	return host.request(host.context_id, NativeRequest{ kind: .regex_compile, text: pattern.clone() })
}

pub fn run_matching_lines(value &Action, mut vim Vim, mut runtime Runtime) ! {
	if !vim.editor.available || value.nodes.len < 2 { return }
	node := &value.nodes[0]
	range := node.range or { return }
	rows := command_buffer_range(range, &vim.editor) or {
		notify_error(vim, err.msg())!
		return
	}
	compiled := compile_regex(&vim.host, &node.text)!
	if !compiled.accepted {
		notify_error(vim, compiled.text.clone())!
		return
	}
	if compiled.leases.len != 1 {
		return error('regex compiler must return an owning compiled regex')
	}
	mut regexes := [compiled.leases[0].clone()]
	mut expectations := [!node.flag]
	mut last_pattern := node.text.clone()
	mut inner := inner_action(value)
	for action_kind(&inner) == .matching_lines && inner.nodes.len > 1 {
		next := compile_regex(&vim.host, &inner.nodes[0].text)!
		if !next.accepted { break }
		if next.leases.len != 1 {
			return error('regex compiler must return an owning compiled regex')
		}
		last_pattern = inner.nodes[0].text.clone()
		expectations << !inner.nodes[0].flag
		regexes << next.leases[0].clone()
		inner = inner_action(&inner)
	}
	shown := vim.host.request(vim.host.context_id, NativeRequest{ kind: .show_search })!
	if shown.accepted {
		discard_reply(vim.host.request(vim.host.context_id, NativeRequest{ kind: .search, text: last_pattern, flag: true, second_flag: true, third_flag: false })!)
	}
	start := line_start(&vim.editor, rows.start)
	end := point_offset(&vim.editor, clip_point(&vim.editor, Point{ row: saturating_u32_add(rows.end, 1) }, .left))
	require_host_owner(&vim.host)!
	runtime.tasks << Continuation{ kind: .global_match, host: vim.host.clone(), target: editor_target(vim)!, row_range: rows, regexes: regexes, regex_expectations: expectations, action: inner, snapshot: vim.editor.text[start..end].clone(), range: AnchorRange{ start: Anchor{ offset: start, bias: .right, revision: vim.editor.revision }, end: Anchor{ offset: end, bias: .right, revision: vim.editor.revision } } }
}

pub fn matching_line_offsets(chunks &[]string, start_row u32, host &Host, regexes &[]Lease, expectations &[]bool) !Rows {
	mut row := start_row
	mut line := ''.to_owned()
	mut result := Rows{}
	for chunk in chunks {
		parts := chunk.split('\n')
		for i, part in parts {
			if i > 0 {
				mut matches := true
				for r, regex in regexes {
					found := host.request(host.context_id, NativeRequest{ kind: .regex_match, target: regex.id, text: line.clone() })!
					if found.accepted != expectations[r] {
						matches = false
						break
					}
				}
				if matches { result.values << row }
				row++
				line = ''.to_owned()
			}
			line += part
		}
	}
	return result
}

fn finish_global_match(task Continuation, mut runtime Runtime, mut vim Vim) ! {
	chunks := [task.snapshot.clone(), '\n'.to_owned()]
	rows := matching_line_offsets(&chunks, task.row_range.start, &task.host, &task.regexes, &task.regex_expectations)!
	if !target_alive(&task, vim) || !vim.editor.available { return }
	mut selections := []Selection{}
	for row in rows.values {
		// Snapshot anchors are created before yielding; resolve through subsequent
		// local edits, mirroring valid multi-buffer anchor updates.
		relative_row := row - task.row_range.start
		mut offset := task.range.start.offset
		mut n := u32(0)
		for i, c in task.snapshot {
			if n == relative_row { break }
			if c == `\n` {
				n++
				offset = task.range.start.offset + i + 1
			}
		}
		anchor := Anchor{ offset: offset, bias: .right, revision: task.range.start.revision }
		resolved := task.host.request(task.host.context_id, NativeRequest{ kind: .resolve_anchor, target: task.target.id, range: AnchorRange{ start: anchor, end: anchor } })!
		if !resolved.accepted { continue }
		point := if resolved.points.len > 0 {
			resolved.points[0]
		} else {
			anchor_point(&vim.editor, anchor)
		}
		p := Point{ row: point.row }
		selections << Selection{ start: p, end: p, id: u64(selections.len) }
	}
	if selections.len == 0 { return }
	if action_kind(&task.action) == .normal {
		mut normal := task.action.clone()
		normal.nodes[0].has_override = true
		normal.nodes[0].override_rows = []u32{}
		for selection in selections { normal.nodes[0].override_rows << selection.start.row }
		dispatch_native(normal, mut vim)!
		return
	}
	vim.editor.transaction_open = true
	vim.editor.transactions++
	vim.editor.selections = selections
	vim.editor.selection_no_scroll = true
	dispatch_native(task.action.clone(), mut vim)!
	runtime.tasks << Continuation{ kind: .global_finish, host: task.host.clone(), target: task.target.clone() }
}
