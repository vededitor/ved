// SPDX-License-Identifier: GPL-3.0-or-later
module vimcommand

pub fn action_descriptors() Strings {
	return Strings{
		values: ['vim::VimSet', 'vim::VisualCommand', 'vim::ShellCommand', 'vim::ArgumentRequired',
			'vim::VimSave', 'vim::VimSplit', 'vim::DeleteMarks', 'vim::VimEdit', 'vim::VimRead',
			'vim::VimNorm', 'vim::CountCommand', 'vim::GoToLine', 'vim::YankCommand', 'vim::WithCount',
			'vim::WithRange', 'vim::OnMatchingLines', 'vim::ShellExec']
	}
}

pub fn register(host &Host) ! {
	descriptors := action_descriptors()
	discard_reply(host.request(host.context_id, NativeRequest{ kind: .register_actions, paths: descriptors.values.clone() })!)
}

fn dispatch_native(value Action, mut vim Vim) ! {
	reply := vim.host.request(vim.host.context_id, NativeRequest{ kind: .dispatch, action: value })!
	apply_native_reply(&reply, mut vim)
}

fn apply_native_reply(reply &NativeReply, mut vim Vim) {
	if vim.editor.available {
		for edit in reply.edits { replace_text(mut vim.editor, edit.range, &edit.text) }
		if reply.editor_text.len == 1 && reply.edits.len == 0 {
			all := AnchorRange{ start: anchor_at(&vim.editor, Point{}, .left), end: anchor_at(&vim.editor, max_point(&vim.editor), .right) }
			replace_text(mut vim.editor, all, &reply.editor_text[0])
		}
		if reply.has_selections { vim.editor.selections = reply.selections.clone() }
	}
	if mode := reply.mode { vim.mode = mode }
}

fn switch_normal(mut vim Vim, preserve bool) ! {
	reply := vim.host.request(vim.host.context_id, NativeRequest{ kind: .switch_mode, text: 'normal', flag: preserve })!
	apply_native_reply(&reply, mut vim)
	vim.mode = .normal
}

pub fn dispatch_action(value &Action, mut vim Vim, mut runtime Runtime) ! {
	if value.nodes.len == 0 { return }
	node := &value.nodes[0]
	match node.kind {
		.set_options { run_options(&node.options, mut vim)! }
		.visual_command { palette(vim, "'<,'>")! }
		.shell_command { palette(vim, "'<,'>!")! }
		.argument_required {
			discard_reply(prompt(&vim.host, 'critical', 'Argument required', '', ['Cancel'])!)
		}
		.save { run_save(node, mut vim, mut runtime)! }
		.split { run_split(node, vim)! }
		.edit { run_edit(node, vim)! }
		.read { run_read(node, vim, mut runtime)! }
		.normal { run_normal(node, mut vim, mut runtime)! }
		.delete_marks { run_delete_marks(&node.text, mut vim)! }
		.delete_all_marks {
			for c in `a` .. `z` + 1 { delete_one_mark(rune(c), mut vim)! }
		}
		.count_command {
			if vim.workspace.len == 0 { return }
			count := vim.count or { u32(1) }
			vim.count = none
			vim.forced_motion = false
			palette(vim, if count > 1 { '.,.+${count - 1}' } else { '.' })!
		}
		.goto_line { run_goto(node, mut vim)! }
		.yank { run_yank(node, vim)! }
		.with_count {
			for _ in u32(0) .. node.count { dispatch_native(inner_action(value), mut vim)! }
		}
		.with_range { run_with_range(value, mut vim, mut runtime)! }
		.matching_lines { run_matching_lines(value, mut vim, mut runtime)! }
		.shell_exec { run_shell(node, mut vim, mut runtime)! }
		.no_action {}
		.external, .find, .replace { dispatch_native(value.clone(), mut vim)! }
	}
}

fn run_options(options &[]VimOption, mut vim Vim) ! {
	if !vim.editor.available { return }
	for option in options {
		match option.kind {
			.wrap { vim.editor.wrap = option.enabled }
			.number { vim.editor.show_line_numbers = option.enabled }
			.relative_number { vim.editor.relative_line_numbers = option.enabled }
			.ignore_case { vim.case_sensitive = !option.enabled }
			.gdefault { vim.gdefault = option.enabled }
		}
		discard_reply(vim.host.request(vim.host.context_id, NativeRequest{ kind: .set_option, text: option_to_string(option), flag: option.enabled })!)
	}
}

fn run_goto(node &ActionNode, mut vim Vim) ! {
	switch_normal(mut vim, false)!
	if !vim.editor.available { return }
	range := node.range or { return }
	row := position_buffer_row(range_head(range), &vim.editor) or {
		notify_error(vim, err.msg())!
		return
	}
	current := newest_selection(&vim.editor)
	target := clip_point(&vim.editor, Point{ row: row, column: selection_head(current).column }, .left)
	set_selection(mut vim.editor, target, false)
}

fn run_yank(node &ActionNode, vim &Vim) ! {
	if !vim.editor.available { return }
	range := node.range or { return }
	rows := command_buffer_range(range, &vim.editor) or { return }
	end := if rows.end < max_row(&vim.editor) {
		Point{ row: rows.end + 1 }
	} else {
		max_point(&vim.editor)
	}
	range_anchors := AnchorRange{ start: anchor_at(&vim.editor, Point{ row: rows.start }, .left), end: anchor_at(&vim.editor, end, .right) }
	discard_reply(vim.host.request(vim.host.context_id, NativeRequest{ kind: .copy_ranges, range: range_anchors, flag: true, text: 'linewise' })!)
}

fn run_with_range(value &Action, mut vim Vim, mut runtime Runtime) ! {
	if !vim.editor.available { return }
	node := &value.nodes[0]
	range := node.range or { return }
	rows := command_buffer_range(range, &vim.editor) or {
		notify_error(vim, err.msg())!
		return
	}
	require_host_owner(&vim.host)!
	mut task := queued_deferred(.restore_selection, vim)
	task.row_range = rows
	task.flag = node.restore_selection
	if node.restore_selection {
		for selection in vim.editor.selections {
			task.saved_selections << AnchorRange{ start: anchor_at(&vim.editor, selection.start, .left), end: anchor_at(&vim.editor, selection.end, .right) }
		}
	}
	vim.editor.selections = [Selection{ start: Point{ row: rows.start }, end: Point{ row: rows.end, column: line_len(&vim.editor, rows.end) }, reversed: true }]
	vim.editor.selection_no_scroll = true
	dispatch_native(inner_action(value), mut vim)!
	runtime.tasks << task
}

pub fn invalid_marks(s &string, host &Host) ! {
	discard_reply(prompt(host, 'critical', 'Invalid argument: ${*s}', '', ['Cancel'])!)
}

fn delete_one_mark(c rune, mut vim Vim) ! {
	key := c.str()
	vim.editor.marks.delete(key)
	discard_reply(vim.host.request(vim.host.context_id, NativeRequest{ kind: .delete_mark, text: key })!)
}

pub fn parse_delete_marks(text &string) !string {
	if text.starts_with('-') || text.ends_with('-') || text.contains("'") || text.contains('`') {
		return error('invalid marks')
	}
	if text.len < 3 { return text.clone() }
	chars := text.runes()
	mut seen := map[rune]bool{}
	for i := 0; i + 2 < chars.len; i++ {
		a := chars[i]
		b := chars[i + 1]
		c := chars[i + 2]
		if b == `-` {
			valid := (a >= `a` && a <= `z` && a <= c && c <= `z`) || (a >= `A` && a <= `Z` && a <= c && c <= `Z`) || (a >= `0` && a <= `9` && a <= c && c <= `9`)
			if !valid { return error('invalid marks') }
			for x := a; x <= c; x++ { seen[x] = true }
		} else if a == `-` {
			if c == `-` { return error('invalid marks') }
			seen[c] = true
		} else if c == `-` {
			if a == `-` { return error('invalid marks') }
			seen[a] = true
		} else {
			seen[a] = true
			seen[b] = true
			seen[c] = true
		}
	}
	// Rust's HashSet order is unspecified; retain a deterministic set order.
	mut result := []rune{}
	for c, _ in seen { result << c }
	result.sort()
	return result.string()
}

fn run_delete_marks(text &string, mut vim Vim) ! {
	if !vim.editor.available { return }
	marks := parse_delete_marks(text) or {
		invalid_marks(text, &vim.host)!
		return
	}
	for c in marks.runes() { if !unicode_space(c) { delete_one_mark(c, mut vim)! } }
}

fn relative_path(host &Host, path &string, separator &string) !NativeReply {
	return host.request(host.context_id, NativeRequest{ kind: .relative_path, text: path.clone(), detail: separator.clone() })
}

fn run_split(node &ActionNode, vim &Vim) ! {
	if vim.workspace.len == 0 || vim.worktree.len == 0 { return }
	path := relative_path(&vim.host, &node.text, &vim.path_separator)!
	if !path.accepted {
		log_error(&vim.host, path.text.clone())!
		return
	}
	discard_reply(vim.host.request(vim.host.context_id, NativeRequest{ kind: .split_path, target: vim.workspace[0].id, text: path.text.clone(), flag: node.flag, second_flag: false, leases: [vim.worktree[0].clone()] })!)
}

fn run_edit(node &ActionNode, vim &Vim) ! {
	if !vim.editor.available || vim.workspace.len == 0 || vim.project.len == 0 || vim.worktree.len == 0 {
		return
	}
	path := relative_path(&vim.host, &node.text, &vim.path_separator)!
	if !path.accepted {
		log_error(&vim.host, path.text.clone())!
		return
	}
	discard_reply(vim.host.request(vim.host.context_id, NativeRequest{ kind: .open_path, target: vim.workspace[0].id, text: path.text.clone(), flag: true, leases: [vim.worktree[0].clone()] })!)
}

fn save_active(node &ActionNode, vim &Vim) ! {
	if vim.workspace.len == 0 { return }
	discard_reply(vim.host.request(vim.host.context_id, NativeRequest{ kind: .save_active, target: vim.workspace[0].id, save_intent: node.save_intent or { SaveIntent.save }, text: 'Failed to save' })!)
}

fn run_save(node &ActionNode, mut vim Vim, mut runtime Runtime) ! {
	if range := node.range {
		run_save_range(node, range, mut vim, mut runtime)!
		return
	}
	if node.text.len == 0 {
		save_active(node, vim)!
		return
	}
	if !vim.editor.available || vim.project.len == 0 || vim.worktree.len == 0 { return }
	path := relative_path(&vim.host, &node.text, &vim.path_separator)!
	if !path.accepted {
		discard_reply(prompt(&vim.host, 'critical', 'Failed to save', 'Cannot save buffer with absolute path', ['Cancel'])!)
		return
	}
	exists := vim.host.request(vim.host.context_id, NativeRequest{ kind: .entry_exists, target: vim.project[0].id, text: path.text.clone(), leases: [vim.worktree[0].clone()] })!
	if exists.accepted && (node.save_intent or { SaveIntent.save }) != .overwrite {
		require_host_owner(&vim.host)!
		answer := prompt(&vim.host, 'critical', '${path.text} already exists. Do you want to replace it?', 'A file or folder with the same name already exists. Replacing it will overwrite its current contents.', [
			'Replace',
			'Cancel',
		])!
		runtime.tasks << Continuation{
			kind:     .save_as_prompt
			host:     vim.host.clone()
			target:   editor_target(vim)!
			pending:  pending_from_reply(answer)!
			filename: path.text.clone()
			captures: [
				vim.project[0].clone(),
				vim.worktree[0].clone(),
			]
		}
	} else {
		discard_reply(vim.host.request(vim.host.context_id, NativeRequest{
			kind:   .save_as
			target: vim.editor.entity[0].id
			text:   path.text.clone()
			detail: 'Failed to :w'
			leases: [
				vim.project[0].clone(),
				vim.worktree[0].clone(),
			]
		})!)
	}
}

fn run_save_range(node &ActionNode, range CommandRange, mut vim Vim, mut runtime Runtime) ! {
	if !vim.editor.available { return }
	rows := command_buffer_range(range, &vim.editor) or { return }
	if !vim.editor.singleton { return }
	end := line_start(&vim.editor, saturating_u32_add(rows.end, 1))
	text := vim.editor.text[line_start(&vim.editor, rows.start)..end].clone()
	whole := rows.start == 0 && u64(rows.end) + 1 >= u64(max_row(&vim.editor)) + 1
	filename := if node.text.len == 0 { vim.editor.file_path.clone() } else { node.text.clone() }
	if node.text.len == 0 {
		if !vim.editor.file_present {
			discard_reply(prompt(&vim.host, 'warning', 'No file name', 'Partial buffer write requires file name.', ['Cancel'])!)
			return
		}
		if whole {
			save_active(node, vim)!
			return
		}
		if (node.save_intent or { SaveIntent.save }) != .overwrite {
			discard_reply(prompt(&vim.host, 'warning', 'Use ! to write partial buffer', "Overwriting the current file with selected buffer content requires '!'.", ['Cancel'])!)
			return
		}
		vim.editor.conflict = true
	}
	assert vim.project.len > 0 && vim.worktree.len > 0, 'source partial-write path requires a project and visible worktree'
	path := relative_path(&vim.host, &filename, &vim.path_separator)!
	if !path.accepted { return }
	exists := vim.host.request(vim.host.context_id, NativeRequest{ kind: .entry_exists, target: vim.worktree[0].id, text: path.text.clone() })!
	require_host_owner(&vim.host)!
	answer := if exists.accepted && (node.save_intent or { SaveIntent.save }) != .overwrite {
		if path.debug_text.len == 0 {
			return error('relative_path adapter must supply Rust Debug text for overwrite prompts')
		}
		prompt(&vim.host, 'warning', '${path.debug_text} already exists. Do you want to replace it?', 'A file or folder with the same name already exists. Replacing it will overwrite its current contents.', [
			'Replace',
			'Cancel',
		])!
	} else {
		NativeReply{ number: 0 }
	}
	runtime.tasks << Continuation{ kind: .write_prompt, host: vim.host.clone(), target: downgrade_lease(&vim.worktree[0]), pending: pending_from_reply(answer)!, filename: filename, separator: vim.path_separator.clone(), text: text, line_ending: vim.editor.line_ending.clone(), encoding: vim.editor.encoding.clone(), has_bom: vim.editor.has_bom }
}

fn finish_save(task &Continuation, reply &NativeReply) ! {
	if reply.state != .ready || (reply.number or { -1 }) != 0 { return }
	owners := upgrade_lease(&task.target)
	if owners.values.len == 0 { return }
	if task.kind == .write_prompt {
		path := relative_path(&task.host, &task.filename, &task.separator)!
		if !path.accepted { return }
		discard_reply(task.host.request(task.host.context_id, NativeRequest{
			kind:    .write_file
			target:  owners.values[0].id
			text:    path.text.clone()
			detail:  task.text.clone()
			paths:   [
				task.line_ending.clone(),
				task.encoding.clone(),
			]
			flag:    task.has_bom
			options: ['Failed to write lines']
		})!)
	} else {
		discard_reply(task.host.request(task.host.context_id, NativeRequest{ kind: .save_as, target: owners.values[0].id, text: task.filename.clone(), detail: 'Failed to :w', leases: task.captures.clone() })!)
	}
}

fn run_read(node &ActionNode, vim &Vim, mut runtime Runtime) ! {
	if !vim.editor.available { return }
	mut end := Point{}
	if range := node.range {
		rows := command_buffer_range(range, &vim.editor) or {
			log_error(&vim.host, err.msg())!
			return
		}
		if range.start.kind == .line && range.start.row == 0 && range.start.offset == 0 && range.end == none {
			end = clip_point(&vim.editor, Point{}, .right)
		} else {
			end = clip_point(&vim.editor, Point{ row: saturating_u32_add(rows.end, 1) }, .right)
		}
	} else {
		end = clip_point(&vim.editor, Point{ row: saturating_u32_add(newest_selection(&vim.editor).end.row, 1) }, .right)
	}
	eof := end == max_point(&vim.editor)
	mut initial := if eof { '\n'.to_owned() } else { ''.to_owned() }
	mut pending := Pending{ ready: [NativeReply{}] }
	if node.text.len == 0 {
		if vim.editor.singleton { initial += vim.editor.text }
	} else {
		if vim.project.len == 0 { return }
		if vim.worktree.len > 0 {
			path := relative_path(&vim.host, &node.text, &vim.path_separator)!
			if path.accepted {
				pending = pending_from_reply(vim.host.request(vim.host.context_id, NativeRequest{ kind: .load_file, target: vim.worktree[0].id, text: path.text.clone() })!)!
			} else {
				log_error(&vim.host, path.text.clone())!
			}
		}
	}
	require_host_owner(&vim.host)!
	anchor := anchor_at(&vim.editor, end, .left)
	runtime.tasks << Continuation{ kind: .read, host: vim.host.clone(), target: editor_target(vim)!, pending: pending, text: initial, range: AnchorRange{ start: anchor, end: anchor }, flag: eof }
}

fn finish_read(task &Continuation, reply &NativeReply, mut vim Vim) ! {
	mut text := task.text.clone()
	if reply.state == .ready {
		text += reply.text
	} else if reply.state == .failed {
		log_error(&task.host, reply.text.clone())!
	}
	if text.len > 0 && !task.flag { text += '\n' }
	if !target_alive(task, vim) || !vim.editor.available { return }
	replace_text(mut vim.editor, task.range, &text)
	point := anchor_point(&vim.editor, task.range.start)
	set_selection(mut vim.editor, Point{
		row: if task.flag {
			saturating_u32_add(point.row, 1)
		} else {
			point.row
		}
	}, false)
}

fn run_normal(node &ActionNode, mut vim Vim, mut runtime Runtime) ! {
	mut keys := []string{}
	for c in node.text.runes() {
		key := c.str()
		parsed := vim.host.request(vim.host.context_id, NativeRequest{ kind: .parse_keystroke, text: key })!
		if parsed.accepted { keys << parsed.text.clone() }
	}
	switch_normal(mut vim, true)!
	if vim.editor.available {
		if node.has_override {
			mut selections := []Selection{}
			for i, row in node.override_rows {
				p := clip_point(&vim.editor, Point{ row: row }, .left)
				selections << Selection{ start: p, end: p, id: u64(i) }
			}
			vim.editor.selections = selections
			vim.editor.selection_no_scroll = true
		} else if range := node.range {
			rows := command_buffer_range(range, &vim.editor) or {
				log_error(&vim.host, 'Error selecting range: ${err}')!
				return
			}
			mut selections := []Selection{}
			for row := rows.start; row <= rows.end; row++ {
				selections << Selection{ start: Point{ row: row }, end: Point{ row: row }, id: u64(row - rows.start) }
				if row == u32(0xffffffff) { break }
			}
			vim.editor.selections = selections
			vim.editor.selection_no_scroll = true
			vim.editor.selection_nav_history = false
		}
	}
	if vim.workspace.len == 0 { return }
	require_host_owner(&vim.host)!
	started := vim.host.request(vim.host.context_id, NativeRequest{ kind: .send_keystrokes, target: vim.workspace[0].id, paths: keys })!
	runtime.tasks << Continuation{ kind: .normal, host: vim.host.clone(), target: downgrade_lease(&vim.entity[0]), pending: pending_from_reply(started)!, flag: node.range != none, second_flag: node.has_override }
}

fn finish_normal(task &Continuation, reply &NativeReply, mut vim Vim) ! {
	if !target_alive(task, vim) { return }
	apply_native_reply(reply, mut vim)
	if vim.mode in [.insert, .replace] {
		dispatch_native(external_action('vim::NormalBefore'), mut vim)!
		vim.mode = .normal
	} else {
		switch_normal(mut vim, true)!
	}
	if (task.flag || task.second_flag) && vim.editor.available {
		newest := newest_selection(&vim.editor)
		vim.editor.selections = [newest]
		vim.editor.selection_no_scroll = false
		if vim.editor.last_transaction_id != none {
			if vim.editor.undo_selections.len > 1 {
				vim.editor.undo_selections = vim.editor.undo_selections[..1].clone()
			}
			vim.editor.redo_selections = vim.editor.selections.clone()
		}
	}
}
