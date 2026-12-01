// SPDX-License-Identifier: GPL-3.0-or-later
module editorgit

pub fn git_blame_inline_enabled(editor &Editor) bool { return editor.inline_blame_enabled }

pub fn blame(editor &Editor) Natives { return Natives{ values: editor.blame.clone() } }

pub fn show_git_blame_gutter(editor &Editor) bool { return editor.show_gutter_blame }

pub fn has_blame_entries(editor &Editor) bool {
	if editor.blame.len == 0 { return false }
	reply := query(&editor.host, Query{ kind: .blame_generated, target: editor.blame[0].id })
	return reply.flag
}

pub fn newest_selection_head_on_empty_line(editor &Editor) bool {
	snapshot := editor_snapshot(editor)
	point := anchor_point(&editor.host, &snapshot, snapshot.newest_head)
	return line_len(&editor.host, &snapshot, point.row) == 0
}

pub fn active_git_blame_entry(editor &Editor) Reply {
	if !editor.show_inline_blame || newest_selection_head_on_empty_line(editor) || !has_blame_entries(editor) {
		return Reply{}
	}
	snapshot := editor_snapshot(editor)
	underlying := query(&editor.host, Query{ kind: .underlying_point, target: snapshot.owner.id, point: snapshot.newest_cursor })
	if !underlying.present { return Reply{} }
	entries := query(&editor.host, Query{ kind: .blame_for_row, target: editor.blame[0].id, auxiliary: underlying.number, point: underlying.point })
	if entries.blames.len == 0 { return Reply{} }
	return Reply{ present: true, number: underlying.number, blames: [entries.blames[0].clone()] }
}

pub fn toggle_git_blame(mut editor Editor) {
	editor.show_gutter_blame = !editor.show_gutter_blame
	if editor.show_gutter_blame && !has_blame_entries(editor) { start_git_blame(mut editor, true) }
	notify(editor)
}

pub fn toggle_git_blame_inline(mut editor Editor) {
	toggle_git_blame_inline_internal(mut editor, true)
}

pub fn toggle_git_blame_inline_internal(mut editor Editor, user_triggered bool) {
	if editor.inline_blame_enabled {
		editor.inline_blame_enabled = false
		editor.show_inline_blame = false
		editor.inline_delay_task.clear()
	} else {
		editor.inline_blame_enabled = true
		start_git_blame_inline(mut editor, user_triggered)
	}
	notify(editor)
}

pub fn start_git_blame_inline(mut editor Editor, user_triggered bool) {
	start_git_blame(mut editor, user_triggered)
	snapshot := editor_snapshot(editor)
	if snapshot.settings.has_inline_delay {
		start_inline_blame_timer(mut editor)
	} else {
		editor.show_inline_blame = true
	}
}

pub fn render_git_blame_gutter(editor &Editor) bool {
	snapshot := editor_snapshot(editor)
	return !snapshot.minimap && editor.show_gutter_blame && has_blame_entries(editor)
}

pub fn render_git_blame_inline(editor &Editor) bool {
	snapshot := editor_snapshot(editor)
	return snapshot.settings.inline_blame_location && editor.show_inline_blame && (snapshot.focused || editor.popover.len > 0) && !newest_selection_head_on_empty_line(editor) && has_blame_entries(editor)
}

pub fn set_blame(mut editor Editor, value Native) {
	subscription := subscribe(&editor.host, Callback{ kind: .blame_notify, weak_editor: [weak_editor(editor)], natives: [clone_native(&value)], host: editor.host.clone() })
	editor.blame_subscription = [clone_native(&subscription)]
	editor.blame = [clone_native(&value)]
	editor.show_gutter_blame = true
	notify(editor)
}

pub fn start_git_blame(mut editor Editor, user_triggered bool) {
	if editor.blame.len > 0 {
		current := query(&editor.host, Query{ kind: .blame_static, target: editor.blame[0].id })
		if current.flag { return }
	}
	if editor.project.len == 0 { return }
	snapshot := editor_snapshot(editor)
	if snapshot.singleton {
		if snapshot.buffers.len == 0 || !snapshot.buffers[0].has_file || snapshot.buffers[0].file_historic {
			return
		}
	}
	focused := query(&editor.host, Query{ kind: .contains_focused, target: editor.focus.id })
	value := create(&editor.host, CreateRequest{
		kind:       .blame
		natives:    [
			clone_native(&editor.buffer),
			clone_native(&editor.project[0]),
		]
		flag:       user_triggered
		other_flag: focused.flag
	})
	assert value.natives.len == 1
	subscription := subscribe(&editor.host, Callback{ kind: .blame_notify, weak_editor: [weak_editor(editor)], natives: [clone_native(&value.natives[0])], host: editor.host.clone() })
	editor.blame_subscription = [clone_native(&subscription)]
	editor.blame = [clone_native(&value.natives[0])]
}

pub fn blame_hover(mut editor Editor) {
	just_started := editor.blame.len == 0
	if just_started { start_git_blame(mut editor, true) }
	if editor.blame.len == 0 { return }
	generated := query(&editor.host, Query{ kind: .blame_generated, target: editor.blame[0].id })
	if just_started && !generated.flag {
		subscription := subscribe(&editor.host, Callback{ kind: .blame_ready, weak_editor: [weak_editor(editor)], natives: [clone_native(&editor.blame[0])], host: editor.host.clone() })
		editor.pending_blame_observation = [clone_native(&subscription)]
		return
	}
	show_blame_hover_popover(mut editor)
}

pub fn show_blame_hover_popover(mut editor Editor) {
	if editor.blame.len == 0 { return }
	snapshot := editor_snapshot(editor)
	underlying := query(&editor.host, Query{ kind: .underlying_point, target: snapshot.owner.id, point: snapshot.newest_cursor })
	if !underlying.present { return }
	entries := query(&editor.host, Query{ kind: .blame_for_row, target: editor.blame[0].id, auxiliary: underlying.number, point: underlying.point })
	if entries.blames.len == 0 { return }
	pixel := query(&editor.host, Query{ kind: .pixel_for_position, target: editor.entity.id, anchor: snapshot.newest_head })
	if !pixel.present { return }
	if bounds := editor.last_bounds {
		position := PixelPoint{ x: pixel.pixel.x + bounds.origin.x, y: pixel.pixel.y + bounds.origin.y }
		show_blame_popover(mut editor, underlying.number, &entries.blames[0], position, true)
	}
}

pub fn start_inline_blame_timer(mut editor Editor) {
	snapshot := editor_snapshot(editor)
	if !snapshot.settings.has_inline_delay { return }
	editor.show_inline_blame = false
	task := Task{ kind: .inline_delay, weak_editor: [weak_editor(editor)], host: editor.host.clone(), delay_ms: snapshot.settings.inline_delay_ms }
	editor.inline_delay_task = [spawn_task(&editor.host, task)]
}

pub fn show_blame_popover(mut editor Editor, buffer_id u64, entry &BlameEntry, position PixelPoint, ignore_timeout bool) {
	if editor.popover.len > 0 {
		editor.popover[0].hide_task.clear()
		return
	}
	snapshot := editor_snapshot(editor)
	task := Task{ kind: .show_popover, weak_editor: [weak_editor(editor)], blames: [entry.clone()], host: editor.host.clone(), delay_ms: snapshot.settings.hover_delay_ms, buffer_id: buffer_id, position: position, ignore_timeout: ignore_timeout }
	editor.show_popover_task = [spawn_task(&editor.host, task)]
}

// git.rs:L449:C027 translated
// Hides the inline blame popover element, in case it's already visible, or
// git.rs:L450:C028 translated
// interrupts the task meant to show it, in case the task is running.
// git.rs:L451:C029 translated
//
// git.rs:L452:C030 translated
// When `ignore_timeout` is set to `true`, the popover is hidden
// git.rs:L453:C031 translated
// immediately, otherwise it'll be hidden after a short delay.
// git.rs:L454:C032 translated
//
// git.rs:L455:C033 translated
// Returns `true` if the popover was visible and was hidden, `false`
// git.rs:L456:C034 translated
// otherwise.
pub fn hide_blame_popover(mut editor Editor, ignore_timeout bool) bool {
	editor.show_popover_task.clear()
	if editor.popover.len == 0 { return false }
	if ignore_timeout {
		editor.popover.clear()
		notify(editor)
	} else {
		task := Task{ kind: .hide_popover, weak_editor: [weak_editor(editor)], host: editor.host.clone(), delay_ms: 100 }
		editor.popover[0].hide_task = [spawn_task(&editor.host, task)]
	}
	return true
}

fn finish_show_popover(mut editor Editor, task &Task) {
	editor.show_popover_task.clear()
	if editor.blame.len == 0 { return }
	assert task.blames.len == 1
	details := query(&editor.host, Query{ kind: .blame_details, target: editor.blame[0].id, auxiliary: task.buffer_id, natives: [clone_native(&task.blames[0].owner)] })
	mut message := ''
	if details.details.len > 0 { message = details.details[0].message.clone() }
	markdown := create(&editor.host, CreateRequest{ kind: .markdown, text: message.clone() })
	scroll := create(&editor.host, CreateRequest{ kind: .scroll_handle })
	assert markdown.natives.len == 1 && scroll.natives.len == 1
	editor.popover = [InlineBlamePopover{ position: task.position, state: InlineBlamePopoverState{ scroll_handle: clone_native(&scroll.natives[0]), commit_details: details.details.clone(), markdown: clone_native(&markdown.natives[0]) }, keyboard_grace: task.ignore_timeout }]
	notify(editor)
}

pub fn blame_entry_at_cursor(editor &Editor) Reply {
	if editor.blame.len == 0 { return Reply{} }
	snapshot := editor_snapshot(editor)
	underlying := query(&editor.host, Query{ kind: .underlying_point, target: snapshot.owner.id, point: snapshot.newest_cursor })
	if !underlying.present { return Reply{} }
	entries := query(&editor.host, Query{ kind: .blame_for_row, target: editor.blame[0].id, auxiliary: underlying.number, point: underlying.point })
	if entries.blames.len == 0 { return Reply{} }
	repository := query(&editor.host, Query{ kind: .blame_repository, target: editor.blame[0].id, auxiliary: underlying.number })
	if repository.natives.len == 0 { return Reply{} }
	return Reply{ present: true, blames: [entries.blames[0].clone()], natives: [clone_native(&repository.natives[0])] }
}

pub fn blame_revision_target(editor &Editor) Reply {
	entry := blame_entry_at_cursor(editor)
	if !entry.present { return Reply{} }
	mut highlighted := ''
	if editor.blame.len > 0 {
		value := query(&editor.host, Query{ kind: .highlighted_sha, target: editor.blame[0].id })
		highlighted = value.text.clone()
	}
	revision := query(&editor.host, Query{ kind: .revision_target, target: entry.blames[0].owner.id, text: highlighted.clone() })
	if !revision.present { return Reply{} }
	return Reply{ present: true, text: revision.text.clone(), secondary_text: revision.secondary_text.clone(), natives: entry.natives.clone() }
}

pub fn blame_previous_revision_target(editor &Editor) Reply {
	entry := blame_entry_at_cursor(editor)
	if !entry.present { return Reply{} }
	revision := query(&editor.host, Query{ kind: .previous_revision_target, target: entry.blames[0].owner.id })
	if !revision.present { return Reply{} }
	return Reply{ present: true, text: revision.text.clone(), secondary_text: revision.secondary_text.clone(), natives: entry.natives.clone() }
}

pub fn open_git_blame_commit(editor &Editor) { open_git_blame_commit_internal(editor) }

pub fn open_git_blame_commit_internal(editor &Editor) bool {
	entry := blame_entry_at_cursor(editor)
	if !entry.present || editor.workspace.len == 0 { return false }
	renderer := query(&editor.host, Query{ kind: .global_blame_renderer })
	assert renderer.natives.len == 1
	command(&editor.host, Command{
		kind:         .open_blame_commit
		natives:      [
			clone_native(&entry.blames[0].owner),
			clone_native(&entry.natives[0]),
			clone_native(&renderer.natives[0]),
		]
		weak_natives: [downgrade_native(&editor.workspace[0])]
	})
	// The Rust helper intentionally returns None after executing the action.
	return false
}

pub fn blame_revision(editor &Editor) {
	target := blame_revision_target(editor)
	if target.present { open_blame_revision(editor, &target) }
}

pub fn blame_previous_revision(editor &Editor) {
	target := blame_previous_revision_target(editor)
	if target.present { open_blame_revision(editor, &target) }
}

pub fn open_blame_revision(editor &Editor, target &Reply) {
	if editor.workspace.len == 0 { return }
	renderer := query(&editor.host, Query{ kind: .global_blame_renderer })
	assert renderer.natives.len == 1 && target.natives.len == 1
	command(&editor.host, Command{
		kind:           .open_blame_revision
		text:           target.text.clone()
		secondary_text: target.secondary_text.clone()
		natives:        [
			clone_native(&target.natives[0]),
			clone_native(&renderer.natives[0]),
		]
		weak_natives:   [downgrade_native(&editor.workspace[0])]
	})
}

pub fn set_blame_renderer(host &Host, renderer Native) {
	command(host, Command{ kind: .set_blame_renderer, natives: [clone_native(&renderer)] })
}
