// SPDX-License-Identifier: GPL-3.0-or-later
module vimcommand

pub enum TaskKind {
	write_prompt
	save_as_prompt
	read
	normal
	restore_selection
	global_match
	global_finish
	shell_prepare
	shell_output
	terminal_status
	stdin_write
}

pub struct Pending implements Owned, IClone {
pub mut:
	receivers []Lease
	ready     []NativeReply
}

pub struct Continuation implements Owned, IClone {
pub mut:
	kind TaskKind

	target             WeakLease
	pending            Pending
	captures           []Lease
	control            []WeakLease
	text               string
	filename           string
	separator          string = '/'
	line_ending        string
	encoding           string
	has_bom            bool
	range              AnchorRange
	row_range          RowRange
	flag               bool
	second_flag        bool
	action             Action
	saved_selections   []AnchorRange
	rows               []Anchor
	regexes            []Lease
	regex_expectations []bool
	snapshot           string
	write_chunks       []string
	write_index        int
	// The executor context outlives every captured native receiver and payload.
	host Host
}

pub struct Runtime implements Owned {
pub mut:
	tasks []Continuation
}

pub fn pending_from_reply(reply NativeReply) !Pending {
	if reply.state == .pending {
		if reply.leases.len != 1 {
			return error('pending native task must supply one owning receiver')
		}
		return Pending{ receivers: [reply.leases[0].clone()] }
	}
	return Pending{ ready: [reply.clone()] }
}

fn pending_poll(mut pending Pending, host &Host) !NativeReply {
	if pending.ready.len > 0 { return pending.ready.pop() }
	if pending.receivers.len != 1 { return error('native continuation has no pending receiver') }
	return host.poll(host.context_id, pending.receivers[0].id)
}

fn queued_deferred(kind TaskKind, vim &Vim) Continuation {
	return Continuation{ kind: kind, host: vim.host.clone(), target: downgrade_lease(&vim.entity[0]) }
}

fn target_alive(task &Continuation, vim &Vim) bool {
	if (vim.entity.len == 0 || task.target.id != vim.entity[0].id) && (vim.editor.entity.len == 0 || task.target.id != vim.editor.entity[0].id) {
		return false
	}
	owners := upgrade_lease(&task.target)
	return owners.values.len == 1
}

fn task_cancelled(task &Continuation) bool {
	if task.control.len == 0 { return false }
	owners := upgrade_lease(&task.control[0])
	return owners.values.len == 0
}

// Call once per UI executor turn. Tasks added by a completion run on a later
// turn; this preserves defer_in ordering relative to dispatch and transactions.
pub fn poll_runtime(mut runtime Runtime, mut vim Vim) ! {
	mut old := runtime.tasks.clone()
	runtime.tasks.clear()
	for old.len > 0 {
		task := old.pop_left()
		poll_one(task, mut runtime, mut vim)!
	}
}

fn retain_pending(task Continuation, mut runtime Runtime) { runtime.tasks << task }

fn poll_one(mut_task Continuation, mut runtime Runtime, mut vim Vim) ! {
	mut task := mut_task.clone()
	if task_cancelled(&task) {
		consume_continuation(task)
		return
	}
	if task.kind in [.restore_selection, .global_finish] {
		finish_deferred(&task, mut vim)
		consume_continuation(task)
		return
	}
	if task.kind == .global_match {
		finish_global_match(task, mut runtime, mut vim)!
		return
	}
	reply := pending_poll(mut task.pending, &task.host)!
	if reply.state == .pending {
		retain_pending(task, mut runtime)
		return
	}
	match task.kind {
		.write_prompt, .save_as_prompt {
			finish_save(&task, &reply)!
			consume_continuation(task)
		}
		.read {
			finish_read(&task, &reply, mut vim)!
			consume_continuation(task)
		}
		.normal {
			finish_normal(&task, &reply, mut vim)!
			consume_continuation(task)
		}
		.shell_prepare { finish_shell_prepare(task, &reply, mut runtime, mut vim)! }
		.shell_output {
			finish_shell_output(&task, &reply, mut vim)!
			consume_continuation(task)
		}
		.terminal_status {
			finish_terminal_status(&reply, &task.host)!
			consume_continuation(task)
		}
		.stdin_write { finish_stdin_write(task, &reply, mut runtime)! }
		else { consume_continuation(task) }
	}
}

fn finish_deferred(task &Continuation, mut vim Vim) {
	if !target_alive(task, vim) || !vim.editor.available { return }
	if task.kind == .global_finish {
		newest := newest_selection(&vim.editor)
		vim.editor.selections = [newest]
		vim.editor.selection_no_scroll = true
		vim.editor.transaction_open = false
		return
	}
	if task.flag {
		mut selections := []Selection{}
		for i, range in task.saved_selections {
			a := anchor_point(&vim.editor, range.start)
			b := anchor_point(&vim.editor, range.end)
			selections << Selection{ start: a, end: b, id: u64(i) }
		}
		vim.editor.selections = selections
		vim.editor.selection_no_scroll = true
	} else {
		set_selection(mut vim.editor, Point{ row: task.row_range.start }, true)
	}
}

pub fn poll_detached(mut runtime Runtime) ! {
	mut absent := Vim{ editor: Editor{ available: false } }
	poll_runtime(mut runtime, mut absent)!
}

fn require_host_owner(host &Host) ! {
	if host.owners.len == 0 {
		return error('asynchronous command adapters require an owning host executor lease')
	}
}

fn editor_target(vim &Vim) !WeakLease {
	if vim.editor.entity.len != 1 {
		return error('asynchronous editor continuation requires one editor entity owner')
	}
	return downgrade_lease(&vim.editor.entity[0])
}

fn consume_continuation(task Continuation) { _ = task.kind }
