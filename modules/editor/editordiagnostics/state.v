// SPDX-License-Identifier: GPL-3.0-or-later
module editordiagnostics

import sync.arc

pub struct EditorState implements Drop {
pub:
	id u64
pub mut:
	diagnostics_allowed      bool     = true
	lsp_data_allowed         bool     = true
	inline_allowed           bool     = true
	show_inline              bool     = true
	diagnostics_max_severity Severity = .hint
	inline_diagnostics       []InlineEntry
	scrollbar_dirty          bool
mut:
	entity         arc.Weak[NativeHandle]
	active         ActiveKind
	groups         []ActiveDiagnosticGroup
	inline_updates []InlineCancellation
	dropped        bool
}

pub fn editor_state(entity &arc.Arc[NativeHandle]) EditorState {
	return EditorState{ id: entity.get().id, entity: entity.downgrade() }
}

fn (mut editor EditorState) cancel_inline() {
	for editor.inline_updates.len > 0 {
		update := editor.inline_updates.pop()
		drop_owned(update)
	}
}

fn (mut editor EditorState) clear_groups() {
	for editor.groups.len > 0 {
		group := editor.groups.pop()
		drop_owned(group)
	}
}

fn (mut editor EditorState) take_group() ActiveDiagnosticGroup { return editor.groups.pop() }

@[markused]
fn (mut editor EditorState) drop() {
	if editor.dropped { return }
	editor.dropped = true
	editor.cancel_inline()
	editor.clear_groups()
	editor.entity.drop()
	unsafe {
		editor.inline_updates.free()
		editor.groups.free()
		editor.inline_diagnostics.free()
	}
}

pub fn (mut editor EditorState) set_all_diagnostics_active(mut host Host) {
	if !editor.diagnostics_enabled() { return }
	editor.dismiss_diagnostics(mut host)
	editor.clear_groups()
	editor.active = .all
}

/// Disable inline diagnostics rendering for this editor.
pub fn (mut editor EditorState) disable_inline_diagnostics() {
	editor.inline_allowed = false
	editor.cancel_inline()
	editor.inline_diagnostics.clear()
}

pub fn (mut editor EditorState) disable_diagnostics(mut host Host) {
	editor.diagnostics_allowed = false
	editor.set_max_diagnostics_severity(.off, mut host)
	editor.dismiss_diagnostics(mut host)
	editor.cancel_inline()
	editor.inline_diagnostics.clear()
}

pub fn (editor &EditorState) diagnostics_enabled() bool {
	return editor.diagnostics_allowed && editor.lsp_data_allowed
}

pub fn (editor &EditorState) inline_diagnostics_enabled() bool {
	return editor.inline_allowed && editor.diagnostics_enabled()
}

pub fn (editor &EditorState) show_inline_diagnostics() bool { return editor.show_inline }

pub fn (mut editor EditorState) toggle_inline_diagnostics(mut host Host) {
	editor.show_inline = !editor.show_inline
	editor.refresh_inline_diagnostics(false, mut host)
}

pub fn (mut editor EditorState) set_max_diagnostics_severity(severity Severity, mut host Host) {
	editor.diagnostics_max_severity = if editor.diagnostics_enabled() {
		severity
	} else {
		Severity.off
	}
	host.set_display_max_severity(editor.id, editor.diagnostics_max_severity)
}

pub fn (mut editor EditorState) toggle_diagnostics(mut host Host) {
	enabled := editor.diagnostics_enabled() && editor.diagnostics_max_severity != .off
	editor.diagnostics_allowed = !enabled
	mut severity := Severity.off
	if editor.diagnostics_allowed {
		configured := host.global_max_severity() or { Severity.hint }
		severity = if configured == .off { Severity.hint } else { configured }
	}
	editor.set_max_diagnostics_severity(severity, mut host)
	if editor.diagnostics_allowed {
		editor.clear_groups()
		editor.active = .none
		editor.refresh_inline_diagnostics(false, mut host)
	} else {
		editor.cancel_inline()
		editor.inline_diagnostics.clear()
		host.notify(editor.id)
	}
}

pub fn (editor &EditorState) all_diagnostics_active() bool { return editor.active == .all }

pub fn (editor &EditorState) active_diagnostic_group_id() ?u64 {
	if editor.active == .group { return editor.groups[0].group_id }
	return none
}

pub fn (editor &EditorState) has_active_diagnostic_group() bool { return editor.active == .group }

pub fn (mut editor EditorState) refresh_active_diagnostics(mut host Host) {
	if !editor.diagnostics_enabled() || editor.active != .group { return }
	valid := active_group_valid(&editor, mut host)
	if !valid { editor.dismiss_diagnostics(mut host) }
}

fn active_group_valid(editor &EditorState, mut host Host) bool {
	buffer := host.buffer_snapshot(editor.id)
	group := &editor.groups[0]
	start := host.anchor_to_offset(buffer.id(), group.active_range.start)
	end := host.anchor_to_offset(buffer.id(), group.active_range.end)
	mut source := host.diagnostic_source(&buffer, OffsetRange{ start: start, end: end })
	defer { drop_owned(source) }
	for {
		index := source.next() or { break }
		entry := buffer.entry(index)
		if entry.diagnostic.is_primary && entry.range.start != entry.range.end && entry.range.start == start && host.message_rendered_eq(&entry.diagnostic.message, &group.active_message) {
			return true
		}
	}
	return false
}

pub fn (mut editor EditorState) activate_diagnostics(buffer_id u64, diagnostic &DiagnosticEntry, mut host Host) {
	if !editor.diagnostics_enabled() || editor.active == .all { return }
	editor.dismiss_diagnostics(mut host)
	mut buffer := host.buffer_snapshot(editor.id)
	defer { buffer.drop() }
	mut blocks := []u64{}
	if mut renderer := global(mut host) {
		defer { renderer.drop() }
		snapshot := host.editor_snapshot(editor.id)
		entries := host.diagnostic_group(&buffer, buffer_id, diagnostic.diagnostic.group_id)
		registry := if language := host.language_registry(editor.id) {
			[language]
		} else {
			[]arc.Arc[NativeHandle]{}
		}
		group := DiagnosticGroup{ snapshot: buffer.clone(), entries: entries }
		properties := renderer.get().render_group(group, buffer_id, snapshot, editor.entity.clone(), registry, mut host)
		inserted := host.insert_blocks(editor.id, properties)
		for block in inserted { if block !in blocks { blocks << block } }
	} else {
		// Ensure that, even if there's no global renderer set, we still use
		// an empty set of blocks, such that we can record the active group
		// below instead of bailing out.
	}
	editor.groups << ActiveDiagnosticGroup{
		active_range:   AnchorRange{ start: host.anchor_before(buffer.id(), diagnostic.range.start), end: host.anchor_after(buffer.id(), diagnostic.range.end) }
		active_message: diagnostic.diagnostic.message.clone()
		group_id:       diagnostic.diagnostic.group_id
		blocks:         blocks
	}
	editor.active = .group
	host.notify(editor.id)
}

pub fn (mut editor EditorState) dismiss_diagnostics(mut host Host) {
	if editor.active == .all { return }
	previous := editor.active
	editor.active = .none
	if previous == .group {
		mut group := editor.take_group()
		defer { group.drop() }
		host.remove_blocks(editor.id, group.blocks.clone())
		host.notify(editor.id)
	}
}

pub fn (mut editor EditorState) refresh_inline_diagnostics(debounce bool, mut host Host) {
	settings := host.inline_settings()
	max_severity := settings.max_severity or { editor.diagnostics_max_severity }
	if !editor.inline_diagnostics_enabled() || !editor.diagnostics_enabled() || !editor.show_inline || max_severity == .off {
		editor.cancel_inline()
		editor.inline_diagnostics.clear()
		host.notify(editor.id)
		return
	}
	delay := if debounce && settings.update_debounce_ms > 0 {
		?u64(settings.update_debounce_ms)
	} else {
		?u64(none)
	}
	cancelled := arc.new_atomic(false)
	task := InlineTask{ editor: editor.entity.clone(), debounce: delay, cancelled: cancelled.clone() }
	native := host.spawn_inline(task)
	editor.cancel_inline()
	editor.inline_updates << InlineCancellation{ cancelled: cancelled, native: native }
}

pub fn (mut editor EditorState) remove_invalid_inline_diagnostics(buffer_ids &[]u64, buffers_removed bool, snapshot &BufferSnapshot, mut host Host) {
	if editor.inline_diagnostics.len == 0 { return }
	previous_len := editor.inline_diagnostics.len
	mut retained := []InlineEntry{}
	for index in 0 .. previous_len {
		anchor := editor.inline_diagnostics[index].anchor
		unaffected := if id := anchor.buffer_id { id !in *buffer_ids } else { true }
		valid_excerpt := if !unaffected && !buffers_removed {
			if raw := anchor.raw_text_anchor {
				host.anchor_in_excerpt(snapshot.id(), raw)
			} else {
				true
			}
		} else {
			false
		}
		if unaffected || valid_excerpt { retained << editor.inline_diagnostics[index].clone() }
	}
	editor.inline_diagnostics = retained
	if editor.inline_diagnostics.len != previous_len { host.notify(editor.id) }
}

pub fn (mut editor EditorState) update_diagnostics_state(mut host Host) {
	if !editor.diagnostics_enabled() { return }
	editor.refresh_active_diagnostics(mut host)
	editor.refresh_inline_diagnostics(true, mut host)
	editor.scrollbar_dirty = true
	host.notify(editor.id)
}

pub fn (editor &EditorState) any_active_diagnostics() bool { return editor.active != .none }
