// SPDX-License-Identifier: GPL-3.0-or-later
module vimcommand

pub struct TerminalSpawn implements Owned, IClone {
pub:
	id                    string = 'vim'
	full_label            string
	label                 string
	command               string
	args                  []string
	command_label         string
	cwd                   string
	has_cwd               bool
	env                   map[string]string
	use_new_terminal      bool   = true
	allow_concurrent_runs bool   = true
	reveal                string = 'no_focus'
	reveal_target         string = 'dock'
	hide                  string = 'never'
	shell                 string = 'system'
	show_summary          bool
	show_command          bool
	show_rerun            bool
	save                  string = 'default'
}

pub fn shell_command_motion(mut vim Vim, motion Lease, times ?u64, forced bool) ! {
	vim.recording = false
	discard_reply(vim.host.request(vim.host.context_id, NativeRequest{ kind: .stop_recording })!)
	if vim.workspace.len == 0 || !vim.editor.available { return }
	reply := vim.host.request(vim.host.context_id, NativeRequest{ kind: .motion_range, leases: [motion.clone()], count: times or { u64(0) }, flag: forced, second_flag: times != none })!
	source := newest_selection(&vim.editor)
	start := if reply.points.len >= 2 { reply.points[0] } else { source.start }
	mut end := if reply.points.len >= 2 { reply.points[1] } else { source.end }
	if start != source.start { set_selection(mut vim.editor, start, true) }
	if end.row > start.row && end.column != 0 {
		end = Point{ row: end.row - 1, column: end.column }
	}
	palette(vim, if end.row == start.row { '.!' } else { '.,.+${end.row - start.row}!' })!
}

pub fn shell_command_object(mut vim Vim, object Lease, around bool) ! {
	vim.recording = false
	discard_reply(vim.host.request(vim.host.context_id, NativeRequest{ kind: .stop_recording })!)
	if vim.workspace.len == 0 || !vim.editor.available { return }
	reply := vim.host.request(vim.host.context_id, NativeRequest{ kind: .object_range, leases: [object.clone()], flag: around })!
	source := newest_selection(&vim.editor)
	start := if reply.points.len >= 2 { reply.points[0] } else { source.start }
	end := if reply.points.len >= 2 { reply.points[1] } else { source.end }
	if start != source.start { set_selection(mut vim.editor, start, true) }
	palette(vim, if end.row == start.row { '.!' } else { '.,.+${end.row - start.row}!' })!
}

pub fn run_shell(node &ActionNode, mut vim Vim, mut runtime Runtime) ! {
	if vim.workspace.len == 0 { return }
	command := prepare_shell_command(mut vim, &node.text)
	require_host_owner(&vim.host)!
	if node.range == none && !node.flag {
		terminal := TerminalSpawn{
			full_label:    command.clone()
			label:         command.clone()
			command:       command.clone()
			command_label: command.clone()
			cwd:           if vim.project_directory.len > 0 {
				vim.project_directory[0].clone()
			} else {
				''
			}
			has_cwd:       vim.project_directory.len > 0
		}
		reply := vim.host.request(vim.host.context_id, NativeRequest{ kind: .spawn_terminal, target: vim.workspace[0].id, terminal: [terminal] })!
		runtime.tasks << Continuation{ kind: .terminal_status, host: vim.host.clone(), target: downgrade_lease(&vim.entity[0]), pending: pending_from_reply(reply)! }
		return
	}
	if !vim.editor.available { return }
	mut start := Point{}
	mut end := Point{}
	mut newline_prefix := false
	if range := node.range {
		rows := command_buffer_range(range, &vim.editor) or {
			log_error(&vim.host, err.msg())!
			return
		}
		start = Point{ row: rows.start }
		end = clip_point(&vim.editor, Point{ row: saturating_u32_add(rows.end, 1) }, .right)
	} else {
		end = clip_point(&vim.editor, Point{ row: saturating_u32_add(newest_selection(&vim.editor).end.row, 1) }, .right)
		start = end
		newline_prefix = end == max_point(&vim.editor)
	}
	range := if node.flag {
		anchor := anchor_at(&vim.editor, end, .right)
		AnchorRange{ start: anchor, end: anchor }
	} else {
		AnchorRange{ start: anchor_at(&vim.editor, start, .left), end: anchor_at(&vim.editor, end, .right) }
	}
	vim.editor.highlighted = [range]
	mut snapshot := ''.to_owned()
	if !node.flag {
		snapshot = vim.editor.text[point_offset(&vim.editor, start)..point_offset(&vim.editor, end)].clone()
	}
	if vim.project.len == 0 { return error('shell command requires the workspace project owner') }
	reply := vim.host.request(vim.host.context_id, NativeRequest{ kind: .exec_in_shell, target: vim.project[0].id, text: command })!
	control := vim.host.request(vim.host.context_id, NativeRequest{ kind: .task_control })!
	if control.leases.len != 1 {
		return error('task executor must supply one cancel-on-final-release control owner')
	}
	task := Continuation{ kind: .shell_prepare, host: vim.host.clone(), target: downgrade_lease(&vim.entity[0]), pending: pending_from_reply(reply)!, range: range, snapshot: snapshot, flag: node.flag, second_flag: newline_prefix, control: [downgrade_lease(&control.leases[0])] }
	vim.running_command = [control.leases[0].clone()]
	runtime.tasks << task
}

fn finish_shell_prepare(task Continuation, reply &NativeReply, mut runtime Runtime, mut vim Vim) ! {
	if reply.state != .ready {
		// Factory errors only log and return: source does not clear the highlight.
		log_error(&task.host, reply.text.clone())!
		return
	}
	if reply.leases.len != 1 { return error('exec_in_shell must return an owning process builder') }
	spawned := task.host.request(task.host.context_id, NativeRequest{
		kind:    .spawn_process
		leases:  [reply.leases[0].clone()]
		options: [
			'piped',
			'piped',
			if task.flag { 'null' } else { 'piped' },
		]
	})!
	if spawned.state != .ready || spawned.leases.len == 0 {
		log_error(&task.host, spawned.text.clone())!
		if target_alive(&task, vim) { cancel_running_command(mut vim) }
		return
	}
	if !task.flag && spawned.leases.len > 1 {
		// This writer is independently detached, and keeps the snapshot and stdin
		// alive even if the Vim command receiver is cancelled meanwhile.
		first := task.host.request(task.host.context_id, NativeRequest{ kind: .write_stdin, target: spawned.leases[1].id, bytes: task.snapshot.bytes() })!
		runtime.tasks << Continuation{ kind: .stdin_write, host: task.host.clone(), target: task.target.clone(), pending: pending_from_reply(first)!, captures: [spawned.leases[1].clone()], snapshot: task.snapshot.clone() }
	}
	output := task.host.request(task.host.context_id, NativeRequest{ kind: .process_output, leases: [spawned.leases[0].clone()] })!
	runtime.tasks << Continuation{ kind: .shell_output, host: task.host.clone(), target: task.target.clone(), pending: pending_from_reply(output)!, captures: [spawned.leases[0].clone()], control: task.control.clone(), range: task.range, flag: task.flag, second_flag: task.second_flag }
}

fn finish_stdin_write(task Continuation, reply &NativeReply, mut runtime Runtime) ! {
	if reply.state != .ready {
		log_error(&task.host, reply.text.clone())!
		return
	}
	if task.flag { return }
	if task.captures.len != 1 { return error('detached stdin writer lost its owner') }
	flushed := task.host.request(task.host.context_id, NativeRequest{ kind: .flush_stdin, target: task.captures[0].id })!
	runtime.tasks << Continuation{ kind: .stdin_write, host: task.host.clone(), target: task.target.clone(), pending: pending_from_reply(flushed)!, captures: task.captures.clone(), snapshot: task.snapshot.clone(), flag: true }
}

pub fn utf8_lossy(bytes &[]u8) string {
	mut out := []u8{}
	mut i := 0
	for i < bytes.len {
		c := bytes[i]
		if c < 0x80 {
			out << c
			i++
			continue
		}
		width := if c >= 0xc2 && c <= 0xdf {
			2
		} else if c >= 0xe0 && c <= 0xef {
			3
		} else if c >= 0xf0 && c <= 0xf4 {
			4
		} else {
			0
		}
		if width == 0 {
			out << [u8(0xef), 0xbf, 0xbd]
			i++
			continue
		}
		mut valid := 1
		for valid < width && i + valid < bytes.len {
			b := bytes[i + valid]
			if b < 0x80 || b > 0xbf { break }
			if valid == 1 && ((c == 0xe0 && b < 0xa0) || (c == 0xed && b > 0x9f) || (c == 0xf0 && b < 0x90) || (c == 0xf4 && b > 0x8f)) {
				break
			}
			valid++
		}
		if valid == width {
			out << bytes[i..i + width]
			i += width
		} else {
			out << [u8(0xef), 0xbf, 0xbd]
			i += valid
		}
	}
	return out.bytestr()
}

fn finish_shell_output(task &Continuation, reply &NativeReply, mut vim Vim) ! {
	if reply.state != .ready {
		log_error(&task.host, reply.text.clone())!
		if target_alive(task, vim) { cancel_running_command(mut vim) }
		return
	}
	mut text := if task.second_flag { '\n'.to_owned() } else { ''.to_owned() }
	text += utf8_lossy(&reply.bytes)
	text += utf8_lossy(&reply.stderr)
	if text.len > 0 && !text.ends_with('\n') { text += '\n' }
	if !target_alive(task, vim) || !vim.editor.available { return }
	replace_text(mut vim.editor, task.range, &text)
	point := anchor_point(&vim.editor, if task.flag { task.range.end } else { task.range.start })
	set_selection(mut vim.editor, Point{
		row: if task.flag && point.row > 0 {
			point.row - 1
		} else {
			point.row
		}
	}, false)
	cancel_running_command(mut vim)
}

fn finish_terminal_status(reply &NativeReply, host &Host) ! {
	message := match reply.state {
		.cancelled { 'Vim shell exec got cancelled' }
		.failed { 'Vim shell exec failed: ${reply.text}' }
		.ready {
			if reply.accepted {
				'Vim shell exec succeeded'
			} else {
				'Vim shell exec failed, code: ${reply.number}'
			}
		}
		.pending { return }
	}
	discard_reply(host.request(host.context_id, NativeRequest{
		kind:   .log
		text:   message
		detail: if reply.state == .failed {
			'error'
		} else {
			'debug'
		}
	})!)
}
