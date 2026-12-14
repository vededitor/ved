// SPDX-License-Identifier: GPL-3.0-or-later
module inlayhints

pub fn (e &Editor) can_accept_inlay_hint() bool {
	s := e.host.snapshot(e.id)
	return s.lsp_data_enabled && !s.read_only && s.project_present && e.has_cache && e.cache.should_show()
}

pub fn (mut e Editor) accept_inlay_hint() {
	if !e.can_accept_inlay_hint() { return }
	if e.has_cache {
		e.cache.pending_text_edit.clear()
		e.cache.pending_refresh_acceptance.clear()
	}
	e.refresh_inlay_hints(InlayHintRefreshReason{ kind: .new_lines_shown })
	if e.accept_inlay_hint_after_refresh(none) { return }
	s := e.host.snapshot(e.id)
	targets := e.inlay_hints_at_selections(&s)
	e.apply_inlay_hint_text_edits(targets, none)
}

pub fn (mut e Editor) inlay_hint_visibility_changed() {
	if !e.has_cache || e.cache.pending_text_edit.len == 0 { return }
	s := e.host.snapshot(e.id)
	target := e.cache.pending_text_edit[0].target
	if !e.host.visible(&s, target.hint_id, target.position) { e.cache.pending_text_edit.clear() }
}

pub fn (e &Editor) is_inlay_hint_resolved(buffer u64, id u64) bool {
	s := e.host.snapshot(e.id)
	if !s.project_present { return false }
	hint := e.host.cached(buffer, id) or { return false }
	return hint.resolve_state == .resolved
}

pub fn (e &Editor) is_buffer_read_only(id u64) bool {
	s := e.host.snapshot(e.id)
	b := s.buffer(id) or { return true }
	return b.read_only
}

pub fn (mut e Editor) apply_inlay_hint_text_edits(targets []HintTarget, clicked_label_offset ?u64) bool {
	if !e.has_cache { return false }
	e.cache.pending_text_edit.clear()
	e.cache.pending_refresh_acceptance.clear()
	mut host := e.host.clone()
	defer { host.drop() }
	s := host.snapshot(e.id)
	if !s.lsp_data_enabled || s.read_only || !s.project_present { return false }
	for index, target in targets {
		if e.is_buffer_read_only(target.buffer_id) { continue }
		hint := host.cached(target.buffer_id, target.hint_id) or {
			mut clicked := ?ClickedHint(none)
			if offset := clicked_label_offset {
				clicked = ClickedHint{ target: target, offset: offset }
			}
			if e.accept_inlay_hint_after_refresh(clicked) { return true }
			continue
		}
		has_edits := hint.has_text_edits()
		resolved := hint.resolve_state == .resolved
		needs_resolve := !has_edits || (clicked_label_offset != none && !resolved)
		if needs_resolve {
			reply := host.resolve(target.buffer_id, target.hint_id) or { continue }
			if reply.resolving {
				if !e.has_cache { return false }
				e.cache.pending_text_edit << PendingHintTextEdit{ target: target, remaining: targets[index + 1..].clone(), clicked_label_offset: clicked_label_offset, resolve: task_lease(&host, reply.task) }
				return true
			}
			if !has_edits { continue }
		}
		if e.apply_inlay_hint_text_edit(target, clicked_label_offset) { return true }
	}
	return false
}

fn (mut e Editor) poll_pending_edit() {
	if !e.has_cache || e.cache.pending_text_edit.len == 0 { return }
	mut host := e.host.clone()
	defer { host.drop() }
	c := host.core.get()
	answer := c.api.poll_resolve(c.id, e.cache.pending_text_edit[0].resolve.native.id)
	if !answer.ready { return }
	mut pending := e.cache.pending_text_edit.pop()
	pending.resolve.complete = true
	pending.resolve.drop()
	if answer.hint != none && !e.apply_inlay_hint_text_edit(pending.target, pending.clicked_label_offset) {
		e.apply_inlay_hint_text_edits(pending.remaining.clone(), pending.clicked_label_offset)
	}
}

pub fn (mut e Editor) apply_inlay_hint_text_edit(target HintTarget, clicked_offset ?u64) bool {
	mut host := e.host.clone()
	defer { host.drop() }
	c := host.core.get()
	s := host.snapshot(e.id)
	if !s.lsp_data_enabled || s.read_only { return false }
	if !e.has_cache || target.hint_id !in e.cache.added_hints || !host.visible(&s, target.hint_id, target.position) {
		return false
	}
	b := s.buffer(target.buffer_id) or { return false }
	hint := host.cached(target.buffer_id, target.hint_id) or { return false }
	if offset := clicked_offset {
		if hint.resolve_state != .resolved || label_part_has_command(&hint, offset) { return false }
	}
	edits := hint.text_edits or { return false }
	if edits.edits.len == 0 || b.read_only || !b.version.observed_all(&edits.buffer_version) {
		return false
	}
	c.api.finalize_transaction(c.id, e.id)
	c.api.transact_edits(c.id, e.id, target.buffer_id, &edits.edits)
	c.api.finalize_transaction(c.id, e.id)
	e.splice_inlays(&[target.hint_id], &[]Inlay{})
	return true
}

// Pending refresh acceptance owns selection anchors, clicked text, target IDs
// and cloned shared completion receivers. No snapshot borrow survives an await.
fn (mut e Editor) accept_inlay_hint_after_refresh(clicked ?ClickedHint) bool {
	mut host := e.host.clone()
	defer { host.drop() }
	c := host.core.get()
	s := host.snapshot(e.id)
	mut click := ?ClickedHint(none)
	mut ids := []u64{}
	if selected := clicked {
		if !host.visible(&s, selected.target.hint_id, selected.target.position) { return false }
		mut text := ?string(none)
		for hint in s.inlays {
			if hint.is_hint && hint.id == selected.target.hint_id {
				text = hint.text.clone()
				break
			}
		}
		label := text or { return false }
		click = ClickedHint{ target: selected.target, offset: selected.offset, text: label }
		ids << selected.target.buffer_id
	} else {
		for selection in s.selections {
			buffers := c.api.selection_buffers(c.id, &s, selection)
			for id in buffers { push_unique(mut ids, id) }
		}
	}
	if !e.has_cache { return false }
	refreshes := e.cache.pending_refreshes(&ids)
	if refreshes.len == 0 { return false }
	e.cache.pending_refresh_acceptance.clear()
	e.cache.pending_refresh_acceptance << PendingRefreshAcceptance{ buffer_ids: ids, edit_count: s.edit_count, selections: s.selections.clone(), line_mode: s.line_mode, clicked_hint: click, refreshes: refreshes }
	return true
}

fn (mut e Editor) poll_refresh_acceptance() {
	if !e.has_cache || e.cache.pending_refresh_acceptance.len == 0 { return }
	mut pending := e.cache.pending_refresh_acceptance.pop()
	mut ready := true
	mut failed := false
	for index in 0 .. pending.refreshes.len {
		status := pending.refreshes[index].status()
		if status == 0 { ready = false }
		if status < 0 { failed = true }
	}
	// join_all waits for every receiver, including successful ones after another
	// was cancelled, before inspecting the combined Result list.
	if !ready {
		e.cache.pending_refresh_acceptance << pending
		return
	}
	if failed {
		pending.refreshes.clear()
		return
	}
	new_refreshes := e.cache.pending_refreshes(&pending.buffer_ids)
	if new_refreshes.len > 0 {
		pending.refreshes = new_refreshes
		e.cache.pending_refresh_acceptance << pending
		return
	}
	pending.refreshes.clear()
	if !e.can_accept_inlay_hint() { return }
	mut host := e.host.clone()
	defer { host.drop() }
	s := host.snapshot(e.id)
	if s.edit_count != pending.edit_count { return }
	mut targets := []HintTarget{}
	mut clicked_offset := ?u64(none)
	if clicked := pending.clicked_hint {
		_ := host.resolve_anchor(&s, clicked.target.position) or { return }
		position := host.bias_right(&s, clicked.target.position)
		mut matches := []Inlay{}
		for hint in s.inlays {
			if !hint.is_hint { continue }
			if host.compare(&s, host.bias_right(&s, hint.position), position) == 0 && hint.text == clicked.text && host.visible(&s, hint.id, hint.position) {
				matches << hint.clone()
			}
		}
		if matches.len != 1 { return }
		targets << HintTarget{ buffer_id: clicked.target.buffer_id, hint_id: matches[0].id, position: matches[0].position }
		clicked_offset = clicked.offset
	} else {
		if s.selections != pending.selections || s.line_mode != pending.line_mode { return }
		targets = e.inlay_hints_at_selections(&s)
	}
	e.apply_inlay_hint_text_edits(targets, clicked_offset)
}

pub fn (e &Editor) inlay_hints_at_selections(snapshot &Snapshot) []HintTarget {
	c := e.host.core.get()
	mut targets := []HintTarget{}
	for selection in snapshot.selections {
		start := c.api.anchor_at(c.id, snapshot, 0, selection.start, .left)
		end := c.api.anchor_at(c.id, snapshot, 0, selection.end, .right)
		for hint in snapshot.inlays {
			if e.host.compare(snapshot, hint.position, start) < 0 { continue }
			if e.host.compare(snapshot, hint.position, end) > 0 { break }
			if !hint.is_hint || !e.host.visible(snapshot, hint.id, hint.position) || hint.position.buffer_id == 0 {
				continue
			}
			targets << HintTarget{ buffer_id: hint.position.buffer_id, hint_id: hint.id, position: hint.position }
		}
	}
	return targets
}

pub fn label_part_has_command(hint &InlayHint, offset u64) bool {
	if !hint.has_label_parts { return false }
	text := hint.text()
	padding := if hint.padding_left && !text.starts_with(' ') { u64(1) } else { u64(0) }
	if offset < padding { return false }
	label_offset := offset - padding
	mut start := u64(0)
	for part in hint.label_parts {
		end := start + u64(part.value.len)
		if label_offset >= start && label_offset < end { return part.command != none }
		start = end
	}
	return false
}
