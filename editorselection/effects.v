// SPDX-License-Identifier: GPL-3.0-or-later
module editorselection

import sync.arc

fn (e &Editor) all_selections(snapshot &Snapshot) []Selection {
	values := e.selections.all()
	return snapshot.resolve_all(&values)
}

fn equivalent_selection(a Selection, b Selection) bool {
	if a.id != b.id || a.reversed != b.reversed || a.goal != b.goal { return false }
	if a.anchored && b.anchored {
		return a.start_anchor == b.start_anchor && a.end_anchor == b.end_anchor
	}
	return a.start == b.start && a.end == b.end
}

fn equivalent_collections(a &SelectionCollection, b &SelectionCollection) bool {
	if a.values.len != b.values.len || a.mode != b.mode || a.is_extending != b.is_extending || a.pending_mode != b.pending_mode {
		return false
	}
	for i, s in a.values { if !equivalent_selection(s, b.values[i]) { return false } }
	if p := a.pending {
		if q := b.pending { return equivalent_selection(p, q) }
		return false
	}
	return b.pending == none
}

fn (mut c SelectionCollection) resolve_and_anchor(snapshot &Snapshot) {
	c.values = snapshot.resolve_all(&c.values)
	for mut s in c.values { if !s.anchored { s = snapshot.anchor_selection(s) } }
	if p := c.pending {
		resolved := snapshot.resolve_selection(p)
		c.pending = if resolved.anchored { resolved } else { snapshot.anchor_selection(resolved) }
	}
}

pub fn (e &Editor) selection_history_entry() HistoryEntry {
	return HistoryEntry{
		selections:      arc.new(SelectionSet{ values: e.selections.values.clone() })
		select_next:     clone_select_state(e.select_next_state)
		select_previous: clone_select_state(e.select_prev_state)
		add_state:       clone_add_state(e.add_selections_state)
	}
}

pub fn (state &DeferredState) clone() DeferredState {
	return DeferredState{ changed: state.changed, effects: state.effects, old_cursor_position: state.old_cursor_position, history_entry: state.history_entry.clone() }
}

pub fn (e &Editor) prepare_selection_effects(effects Effects, history ?HistoryEntry, snapshot &Snapshot) DeferredState {
	entry := if h := history { h.clone() } else { e.selection_history_entry() }
	return DeferredState{ effects: effects, old_cursor_position: snapshot.anchor(e.selections.newest().head(), .left), history_entry: entry }
}

// The callback is invoked exactly once, with an exclusive mutable borrow. Its
// generic result is returned to the caller, as with Rust's FnOnce<R>.
// selection.rs adapted L47-L49
// Apply the supplied mutation immediately to e.selections.
// Inside a transaction or with_selection_effects_deferred, apply the associated effects when the outer scope finishes.
// end selection.rs adapted L47-L49
pub fn (mut e Editor) change_selections[R](snapshot &Snapshot, effects Effects, mut host Host, change fn (mut SelectionCollection) R) R {
	return e.change_selections_with_history[R](snapshot, effects, none, mut host, change)
}

pub fn (mut e Editor) change_selections_without_effects[R](snapshot &Snapshot, change fn (mut SelectionCollection) R) (bool, R) {
	previous := e.selections.clone()
	e.selections.resolve_and_anchor(snapshot)
	result := change(mut e.selections)
	e.selections.resolve_and_anchor(snapshot)
	e.selections.normalize()
	changed := !equivalent_collections(&previous, &e.selections)
	if changed { e.reconcile_after_change(snapshot, &previous.values) }
	return changed, result
}

pub fn (mut e Editor) replace_without_effects(snapshot &Snapshot, values []Selection) bool {
	previous := e.selections.clone()
	e.selections.select(values)
	for mut s in e.selections.values { s = snapshot.anchor_selection(s) }
	changed := previous.values != e.selections.values || previous.pending != e.selections.pending
	if changed { e.reconcile_after_change(snapshot, &previous.values) }
	return changed
}

fn (mut e Editor) reconcile_after_change(snapshot &Snapshot, previous &[]Selection) {
	if state := e.add_selections_state {
		mut updated := state.clone()
		before := resolve_add_selection_anchors(previous, snapshot)
		after := resolve_add_selection_anchors(&e.selections.values, snapshot)
		reconcile_add_selection_groups(mut updated, &before, &after)
		e.add_selections_state = if updated.groups.len > 0 { ?AddState(updated) } else { none }
	}
}

// selection.rs adapted L2112-L2112
// Preserve buffer positions before unfolding; folded display coordinates would otherwise shift anchor-based jump targets.
// end selection.rs adapted L2112-L2112
pub fn (mut e Editor) change_selections_with_history[R](snapshot &Snapshot, effects Effects, history ?HistoryEntry, mut host Host, change fn (mut SelectionCollection) R) R {
	mut unfold := effects.unfold
	if state := e.deferred_selection_effects_state { unfold = unfold || state.effects.unfold }
	// Folded coordinates must not change anchor-based jump destinations.
	if unfold { e.selections.preserve_positions = true }
	if old := e.deferred_selection_effects_state {
		mut state := old.clone()
		changed, result := e.change_selections_without_effects[R](snapshot, change)
		if effects.scroll != .none { state.effects.scroll = effects.scroll }
		state.effects.completions = effects.completions
		if nav := effects.nav_history { state.effects.nav_history = nav }
		state.effects.unfold = state.effects.unfold || effects.unfold
		state.changed = state.changed || changed
		e.deferred_selection_effects_state = state
		return result
	}
	mut state := e.prepare_selection_effects(effects, history, snapshot)
	changed, result := e.change_selections_without_effects[R](snapshot, change)
	state.changed = state.changed || changed
	e.apply_selection_effects(state, snapshot, mut host)
	return result
}

// selection.rs adapted L78-L81
// Coalesce selection-change effects until the outer deferred scope finishes.
// Intermediate states must not enter history or spuriously update position-dependent popovers.
// end selection.rs adapted L78-L81
pub fn (mut e Editor) with_selection_effects_deferred[R](snapshot &Snapshot, mut host Host, update fn (mut Editor, &Snapshot, mut Host) R) R {
	already := e.defer_selection_effects
	e.defer_selection_effects = true
	result := update(mut e, snapshot, mut host)
	e.finish_deferred_selection_effects(already, snapshot, mut host)
	return result
}

pub fn (mut e Editor) finish_deferred_selection_effects(already bool, snapshot &Snapshot, mut host Host) {
	if !already {
		e.defer_selection_effects = false
		if old := e.deferred_selection_effects_state {
			state := old.clone()
			e.deferred_selection_effects_state = none
			e.apply_selection_effects(state, snapshot, mut host)
		}
	}
}

fn (mut e Editor) commit(snapshot &Snapshot, values []Selection, effects Effects, mut host Host) {
	e.change_selections[int](snapshot, effects, mut host, fn [values] (mut c SelectionCollection) int {
		c.select(values.clone())
		return 0
	})
}

fn (mut e Editor) request_scroll(scroll Scroll, mut host Host) {
	if scroll != .none { host.request(Effect{ kind: .request_scroll, scroll: scroll }) }
}

fn (mut e Editor) push_history(entry HistoryEntry) {
	match e.history_mode {
		.normal {
			e.undo_stack << entry
			e.redo_stack.clear()
		}
		.undoing { e.redo_stack << entry }
		.redoing { e.undo_stack << entry }
	}
}

pub fn (mut e Editor) apply_selection_effects(state DeferredState, snapshot &Snapshot, mut host Host) {
	if e.defer_selection_effects {
		e.deferred_selection_effects_state = state
		return
	}
	if state.effects.unfold {
		host.request(Effect{ kind: .unfold_buffers })
		all := e.selections.all()
		ranges := all.map(it.range())
		host.request(Effect{ kind: .unfold_ranges, ranges: ranges })
	}
	if state.changed { e.push_history(state.history_entry.clone()) }
	if state.changed || state.effects.unfold { e.request_scroll(state.effects.scroll, mut host) }
	if state.changed {
		e.selections_did_change(true, state.old_cursor_position, state.effects, snapshot, mut host)
		if host.should_open_signature_help {
			host.request(Effect{ kind: .show_signature_help, old_position: state.old_cursor_position })
		}
	}
}

// selection.rs adapted L1505-L1509
// Request publication of the current selections to collaborators immediately when a project becomes shared.
// Per-change broadcasting is disabled while unshared; publishing now restores the peer cursor without waiting for another selection change.
// end selection.rs adapted L1505-L1509
pub fn (mut e Editor) republish_active_selections(mut host Host) {
	if e.should_broadcast && e.focused && e.leader_id == none {
		host.request(Effect{ kind: .broadcast_selections, selections: e.selections.values.clone(), line_mode: e.selections.line_mode, cursor_shape: e.cursor_shape })
	}
}

// selection.rs adapted L1544-L1544
// Copy selected text to the platform primary-selection buffer when the host supports it.
// end selection.rs adapted L1544-L1544
// selection.rs adapted L1645-L1647
// Snippet choices may remain visible while the cursor is in whitespace.
// Invalidation regions handle dismissing choices after actions such as backspace.
// end selection.rs adapted L1645-L1647
pub fn (mut e Editor) selections_did_change(local bool, old_cursor Anchor, effects Effects, snapshot &Snapshot, mut host Host) {
	e.last_selection_from_search = effects.from_search
	host.request(Effect{ kind: .invalidate_character_coordinates })
	// Only Linux/FreeBSD hosts enable the primary selection capability.
	if local && host.primary_selection_supported {
		all := e.selections.all()
		mut texts := []string{}
		mut nonempty := false
		for s in all {
			texts << snapshot.text_for_range(s.range())
			nonempty = nonempty || s.start != s.end
		}
		if nonempty { host.request(Effect{ kind: .write_primary, text: texts.join('\n') }) }
	}
	e.republish_active_selections(mut host)
	e.select_next_state = none
	e.select_prev_state = none
	if !e.disable_syntax_history_clearing { e.syntax_history.clear() }
	host.request(Effect{ kind: .invalidate_autoclose, selections: e.selections.values.clone() })
	host.request(Effect{ kind: .invalidate_snippets, selections: e.selections.values.clone() })
	host.request(Effect{ kind: .take_rename })
	host.request(Effect{ kind: .take_inline_input })
	newest := e.selections.newest()
	new_cursor := newest.head()
	if effects.nav_history == none || effects.nav_history == ?bool(true) {
		host.request(Effect{ kind: .navigation_history, old_position: old_cursor, position: snapshot.point(new_cursor), force: effects.nav_history == ?bool(true) })
	}
	if local {
		host.request(Effect{ kind: .register_buffer, position: snapshot.point(new_cursor), peer_id: snapshot.buffer_id })
		if e.context_menu == .code_actions {
			e.context_menu = .none
			host.request(Effect{ kind: .hide_context_menu })
		}
		if e.context_menu == .completions && effects.completions {
			if position := e.completion_position {
				// Snippet choices remain valid in whitespace until invalidated.
				keep := snapshot.editable && newest.start == position && (e.snippet_active || snapshot.char_before_is_word(newest.start))
				if keep {
					host.request(Effect{ kind: .update_completions })
				} else {
					e.context_menu = .none
					host.request(Effect{ kind: .hide_context_menu })
				}
			}
		}
		for kind in [EffectKind.hide_hover, .refresh_code_actions, .refresh_document_highlights,
			.refresh_linked_ranges, .refresh_selected_text, .refresh_brackets, .refresh_outline,
			.update_edit_prediction, .hide_blame] {
			host.request(Effect{ kind: kind })
		}
		if e.git_blame_inline_enabled { host.request(Effect{ kind: .start_blame_timer }) }
	}
	host.request(Effect{ kind: .pause_blinking })
	if local && !e.suppress_selection_callback {
		host.request(Effect{ kind: .local_callback, position: snapshot.point(new_cursor) })
	}
	host.request(Effect{ kind: .selections_changed, local: local })
	if local && snapshot.singleton {
		mut points := []PointRange{}
		for selection in snapshot.resolve_all(&e.selections.values) {
			points << PointRange{snapshot.point(selection.start), snapshot.point(selection.end)}
		}
		host.request(Effect{ kind: .restoration_data, point_ranges: points })
		if e.restore_on_startup {
			if workspace_id := e.workspace_id {
				e.serialization_generation++
				// The request owns its snapshot-resolved payload. The host waits
				// SERIALIZATION_THROTTLE_TIME and saves it; replacing this generation
				// cancels the previous task, matching the Rust Task assignment.
				host.request(Effect{ kind: .request_persistence, selections: snapshot.resolve_all(&e.selections.values), workspace_id: workspace_id, editor_id: e.editor_id, generation: e.serialization_generation })
			}
		}
	}
	host.notify()
}

// selection.rs adapted L60-L69
// Resolve anchors onto live buffer fragments. A deleted CRDT fragment can remain as a tombstone:
// its anchor may resolve to the visible offset while still ordering a later insertion on the wrong side of the cursor.
// Round-trip all selections through their offsets to create live-fragment anchors.
// Replace pending selection state as well, without emitting selection effects.
// end selection.rs adapted L60-L69
pub fn (mut e Editor) refresh_selection_anchors(snapshot &Snapshot) {
	// Resolve tombstone anchors, then replace them with live-fragment anchors;
	// deliberately emit no selection effects.
	all := e.selections.all()
	mut values := snapshot.resolve_all(&all)
	for mut s in values { s = snapshot.anchor_selection(s) }
	e.replace_without_effects(snapshot, values)
}

// The executor borrows no editor state while waiting. It checks this generation
// before dispatching the delayed DB save, then reports its owned result here.
pub fn (e &Editor) persistence_request_is_current(generation u64) bool {
	return generation == e.serialization_generation
}

pub fn (e &Editor) finish_persistence(generation u64, workspace_id u64, error_message ?string, mut host Host) bool {
	if !e.persistence_request_is_current(generation) { return false }
	if message := error_message {
		host.request(Effect{ kind: .log_error, text: 'persisting editor selections for editor ${e.editor_id}, workspace ${workspace_id}: ${message}' })
		return false
	}
	return true
}

pub fn (e &Editor) has_non_empty_selection(snapshot &Snapshot) bool {
	for s in e.all_selections(snapshot) { if s.start != s.end { return true } }
	return false
}

// selection.rs adapted L118-L120
// A caret at the beginning of a fold must not mark the fold as selected.
// Only an intersecting non-empty selection satisfies this disjoint-selection check.
// end selection.rs adapted L118-L120
pub fn (e &Editor) is_range_selected(range Range) bool {
	if p := e.selections.pending {
		if p.start <= range.start && p.end >= range.end { return true }
	}
	for s in e.selections.values {
		// A caret at a fold's beginning does not mark that fold selected.
		if s.end > s.start && s.start < range.end && s.end > range.start { return true }
	}
	return false
}

pub fn (e &Editor) has_pending_nonempty_selection() bool {
	if p := e.selections.pending {
		if p.start != p.end { return true }
	}
	return e.columnar_selection_state != none && e.selections.values.len > 1
}

pub fn (e &Editor) has_pending_selection() bool {
	return e.selections.pending != none || e.columnar_selection_state != none
}

pub fn (mut e Editor) set_selections_from_remote(values []Selection, pending ?Selection, snapshot &Snapshot, mut host Host) {
	old := snapshot.anchor(e.selections.newest().head(), .left)
	e.replace_without_effects(snapshot, values)
	if p := pending {
		e.selections.set_pending(p, SelectMode{})
	} else {
		e.selections.clear_pending()
	}
	e.selections_did_change(false, old, Effects{}, snapshot, mut host)
}

pub fn (mut e Editor) undo_selection(snapshot &Snapshot, mut host Host) {
	if e.undo_stack.len == 0 { return }
	entry := e.undo_stack.pop()
	e.restore_history(&entry, .undoing, snapshot, mut host)
}

pub fn (mut e Editor) redo_selection(snapshot &Snapshot, mut host Host) {
	if e.redo_stack.len == 0 { return }
	entry := e.redo_stack.pop()
	e.restore_history(&entry, .redoing, snapshot, mut host)
}

fn (mut e Editor) restore_history(entry &HistoryEntry, mode HistoryMode, snapshot &Snapshot, mut host Host) {
	e.history_mode = mode
	already := e.defer_selection_effects
	e.defer_selection_effects = true
	e.end_selection(snapshot, mut host)
	e.commit(snapshot, entry.selections.get().values.clone(), scroll_effects(.newest), mut host)
	e.finish_deferred_selection_effects(already, snapshot, mut host)
	e.history_mode = .normal
	e.select_next_state = clone_select_state(entry.select_next)
	e.select_prev_state = clone_select_state(entry.select_previous)
	e.add_selections_state = clone_add_state(entry.add_state)
}
