// SPDX-License-Identifier: GPL-3.0-or-later
module editorcore

import math

__global (
	event_active_action_subscriptions = map[string]bool{}
)

fn event_subscription_key(editor_id u64, id u64) string { return '${editor_id}:${id}' }

// Rust Subscription owns the cancellation closure. V ownership mode invokes
// this destructor on a moved subscription's final owner, including early exits.
fn (mut subscription EventActionSubscription) drop() {
	if subscription.active {
		event_active_action_subscriptions.delete(event_subscription_key(subscription.editor_id, subscription.id))
	}
	subscription.active = false
}

pub fn (editor &Editor) is_focused(window &EditorWindow) bool {
	return (window.focused_handle or { 0 }) == editor.focus_handle
}

pub fn (mut editor Editor) handle_focus(mut window EditorWindow, mut cx EditorContext) {
	editor.events.cursor_animations.clear()
	editor.event_emit('focused', 0, mut cx)
	descendant := editor.events.last_focused_descendant
	editor.events.last_focused_descendant = none
	if id := descendant {
		if cx.events_host.alive_focus_handles[id] or { false } {
			window.focused_handle = id
			mut request := EventHostRequest{ operation: .focus_handle, ids: [id] }
			editor.event_request(mut request, mut cx)
			return
		}
	}
	if editor.state.blame_present || cx.events_host.git_blame_present {
		editor.event_external(.git_blame_focus, 0, mut cx)
	}
	editor.event_external(.blink_enable, 0, mut cx)
	editor.state.cursor_blink_enabled = true
	editor.state.cursor_visible = true
	editor.show_cursor_names(mut cx)
	editor.buffer.finalize_last_transaction()
	if editor.state.leader_id == none {
		mut request := EventHostRequest{
			operation:  .set_active_selections
			selections: editor.selections.clone()
			properties: {
				'line_mode':    editor.state.line_mode.str()
				'cursor_shape': editor.state.cursor_shape.str()
			}
		}
		editor.event_request(mut request, mut cx)
	}
	if cx.events_host.cursor_visible && cx.events_host.last_position_map_available {
		mut request := EventHostRequest{
			operation:  .mouse_moved
			properties: {
				'x':              window.mouse_position.x.str()
				'y':              window.mouse_position.y.str()
				'pressed_button': 'none'
				'shift':          window.modifiers.shift.str()
				'control':        window.modifiers.control.str()
				'alt':            window.modifiers.alt.str()
				'platform':       window.modifiers.platform.str()
			}
		}
		editor.event_request(mut request, mut cx)
	}
}

pub fn (editor &Editor) handle_focus_in(mut cx EditorContext) {
	editor.event_emit('focused_in', 0, mut cx)
}

pub fn (mut editor Editor) handle_focus_out(blurred u64, mut cx EditorContext) {
	if blurred != editor.focus_handle { editor.events.last_focused_descendant = blurred }
	editor.state.selection_drag_active = false
	mut request := EventHostRequest{
		operation:  .refresh_inlay_hints
		flag:       false
		properties: {
			'reason': 'modifiers_changed'
		}
	}
	editor.event_request(mut request, mut cx)
}

pub fn (mut editor Editor) handle_blur(mut window EditorWindow, mut cx EditorContext) {
	editor.events.cursor_animations.clear()
	editor.event_external(.blink_disable, 0, mut cx)
	editor.state.cursor_blink_enabled = false
	editor.state.cursor_visible = false
	editor.event_external(.remove_active_selections, 0, mut cx)
	if editor.state.blame_present || cx.events_host.git_blame_present {
		editor.event_external(.git_blame_blur, 0, mut cx)
	}
	if !cx.events_host.hover_focused {
		editor.state.hover_visible = false
		editor.event_external(.hide_hover, 0, mut cx)
	}
	if !cx.events_host.context_menu_focused { editor.hide_context_menu(mut window, mut cx) }
	editor.state.active_edit_prediction = false
	mut request := EventHostRequest{ operation: .discard_prediction, flag: true }
	editor.event_request(mut request, mut cx)
	editor.event_emit('blurred', 0, mut cx)
	cx.notify(editor.id)
}

pub fn (mut editor Editor) register_action_renderer(renderer_id u64) EventActionSubscription {
	id := editor.events.next_action_id
	editor.events.next_action_id++
	editor.events.action_listeners[id] = EventActionRegistration{ id: id, renderer_id: renderer_id }
	editor.events.action_listener_order << id
	event_active_action_subscriptions[event_subscription_key(editor.id, id)] = true
	return EventActionSubscription{ editor_id: editor.id, id: id, active: true }
}

pub fn (mut editor Editor) register_action(type_id string, listener_id u64) EventActionSubscription {
	return editor.register_action_erased(type_id, listener_id)
}

pub fn (mut editor Editor) register_action_erased(action_type string, listener_id u64) EventActionSubscription {
	id := editor.events.next_action_id
	editor.events.next_action_id++
	editor.events.action_listeners[id] = EventActionRegistration{ id: id, type_id: action_type.clone(), listener_id: listener_id, erased: true }
	editor.events.action_listener_order << id
	event_active_action_subscriptions[event_subscription_key(editor.id, id)] = true
	return EventActionSubscription{ editor_id: editor.id, id: id, active: true }
}

pub fn (mut editor Editor) render_registered_actions(mut cx EditorContext) {
	for id in editor.events.action_listener_order.clone() {
		if !(event_active_action_subscriptions[event_subscription_key(editor.id, id)] or { false }) {
			editor.events.action_listeners.delete(id)
			editor.events.action_listener_order = editor.events.action_listener_order.filter(it != id)
			continue
		}
		listener := editor.events.action_listeners[id]
		mut request := EventHostRequest{
			operation:  .render_action_listener
			ids:        [id, listener.renderer_id, listener.listener_id]
			properties: {
				'action_type': listener.type_id.clone()
				'erased':      listener.erased.str()
				'phase':       'bubble'
			}
		}
		editor.event_request(mut request, mut cx)
	}
}

pub fn (mut editor Editor) dispatch_registered_action(id u64, action EventAction, phase EventDispatchPhase, mut cx EditorContext) {
	if phase != .bubble || !(event_active_action_subscriptions[event_subscription_key(editor.id, id)] or { false }) {
		return
	}
	listener := editor.events.action_listeners[id] or { return }
	if !listener.erased || listener.type_id != action.type_id { return }
	mut request := EventHostRequest{ operation: .invoke_action_listener, ids: [listener.listener_id], text: action.type_id.clone(), properties: action.payload.clone() }
	editor.event_request(mut request, mut cx)
}

pub fn (mut subscription EventActionSubscription) unsubscribe(mut editor Editor) {
	if !subscription.active || subscription.editor_id != editor.id { return }
	event_active_action_subscriptions.delete(event_subscription_key(editor.id, subscription.id))
	editor.events.action_listeners.delete(subscription.id)
	id := subscription.id
	editor.events.action_listener_order = editor.events.action_listener_order.filter(it != id)
	subscription.active = false
}

pub fn (editor &Editor) file_header_size() int { return file_header_height }

pub fn (mut editor Editor) restore(revert_changes []EventBufferChanges, mut window EditorWindow, mut cx EditorContext) {
	for entry in revert_changes {
		info := editor.event_buffer_info(entry.buffer_id) or { continue }
		mut buffer := if snapshot := cx.buffers[entry.buffer_id] {
			snapshot.clone()
		} else {
			BufferSnapshot{ id: info.id, text: info.text.clone(), version: info.version, file: info.file, language: info.language.clone() }
		}
		if editor.buffer.singleton && entry.buffer_id == editor.buffer.id {
			buffer = editor.buffer.clone()
		}
		old_version := buffer.version
		mut edits := []TextEdit{cap: entry.changes.len}
		for change in entry.changes {
			edits << TextEdit{ range: OffsetRange{ start: buffer.resolve_anchor(change.range.start), end: buffer.resolve_anchor(change.range.end) }, text: change.text.clone() }
		}
		buffer.apply_edits(edits) or {
			cx.errors << err.msg()
			continue
		}
		if editor.buffer.singleton && entry.buffer_id == editor.buffer.id {
			editor.buffer = buffer.clone()
		} else {
			mut global_edits := []TextEdit{}
			mut mapped_ranges := map[u64]OffsetRange{}
			for excerpt in editor.buffer.excerpts {
				if excerpt.buffer_id != entry.buffer_id { continue }
				start := buffer.resolve_anchor(Anchor{ offset: excerpt.buffer_range.start, version: old_version, bias: .left })
				end := buffer.resolve_anchor(Anchor{ offset: excerpt.buffer_range.end, version: old_version, bias: .right })
				mapped_ranges[excerpt.id] = OffsetRange{ start: start, end: end }
				global_edits << TextEdit{ range: excerpt.range, text: buffer.slice(OffsetRange{ start: start, end: end }) }
			}
			editor.buffer.apply_edits(global_edits) or {
				cx.errors << err.msg()
				continue
			}
			for i, excerpt in editor.buffer.excerpts {
				if range := mapped_ranges[excerpt.id] {
					editor.buffer.excerpts[i].buffer_range = range
				}
			}
			mut updated := info.clone()
			updated.text = buffer.text.clone()
			updated.version = buffer.version
			editor.buffer.buffers[entry.buffer_id] = updated
		}
		cx.buffers[entry.buffer_id] = buffer.clone()
		mut request := EventHostRequest{ operation: .apply_buffer_edits, buffer_id: entry.buffer_id, changes: entry.changes.clone() }
		editor.event_request(mut request, mut cx)
	}
	editor.display.buffer = editor.buffer.clone()
	mut selections := []Selection{cap: editor.selections.len}
	for selection in editor.selections {
		range := selection.offsets(&editor.buffer)
		selections << Selection{ ...selection, start: editor.buffer.anchor_before(range.start), end: editor.buffer.anchor_after(range.end) }
	}
	editor.selections = selections
	cx.emit(EditorEvent{ editor_id: editor.id, kind: 'selections_changed', local: true })
	_ = window
}

pub fn (editor &Editor) to_pixel_point(source Anchor, snapshot &EditorSnapshot, window &EditorWindow, cx &EditorContext) ?PixelPoint {
	point := snapshot.display_snapshot.display_point_for_anchor(source)
	return editor.display_to_pixel_point(point, snapshot, window, cx)
}

pub fn (editor &Editor) display_to_pixel_point(source DisplayPoint, snapshot &EditorSnapshot, window &EditorWindow, cx &EditorContext) ?PixelPoint {
	style := editor.style or { editor.create_style(cx) }
	line_height := style.text.line_height
	mut scroll_top := snapshot.scroll_anchor.y
	if line_height != 0 {
		ratio := if cx.events_host.pixel_ratio > 0 { cx.events_host.pixel_ratio } else { f64(1) }
		scroll_top = math.round(scroll_top * f64(line_height) * ratio) / ratio / f64(line_height)
	}
	if f64(source.row) < math.floor(scroll_top) { return none }
	x := snapshot.display_snapshot.x_for_display_point(source, window.font_metrics.em_advance)
	return PixelPoint{ x: x, y: line_height * f32(f64(source.row) - scroll_top) }
}

pub fn (mut editor Editor) register_addon(instance EventAddon) {
	if editor.mode.kind == .minimap { return }
	editor.events.addons[instance.type_id] = instance.clone()
}

pub fn (mut editor Editor) unregister_addon(type_id string) { editor.events.addons.delete(type_id) }

pub fn (editor &Editor) addon(type_id string) ?EventAddon {
	return editor.events.addons[type_id] or { return none }
}

pub fn (mut editor Editor) addon_mut(type_id string, update fn (mut EventAddon)) bool {
	mut addon := editor.events.addons[type_id] or { return false }
	if !addon.mutable { return false }
	update(mut addon)
	editor.events.addons[type_id] = addon
	return true
}

pub fn (editor &Editor) character_dimensions(window &EditorWindow, cx &EditorContext) CharacterDimensions {
	style := editor.style or { editor.create_style(cx) }
	metrics := if window.font_metrics.available { window.font_metrics } else { cx.font_metrics }
	assert metrics.available, 'font metrics must be supplied by the text-system adapter'
	return CharacterDimensions{ em_width: metrics.em_width, em_advance: metrics.em_advance, line_height: style.text.line_height }
}

pub fn (editor &Editor) wait_for_diff_to_load() ?u64 { return editor.state.load_diff_task }

pub fn (editor &Editor) create_style(cx &EditorContext) EditorStyle {
	ui := editor.mode.kind == .single_line || editor.mode.kind == .auto_height
	font_size := if ui {
		f32(0.875) * cx.events_host.settings.rem_size
	} else {
		cx.settings.buffer_font_size
	}
	mut text := TextStyle{
		color:          cx.theme.colors['editor_foreground'] or { Color{} }
		font_family:    if ui {
			cx.events_host.settings.ui_font_family.clone()
		} else {
			cx.settings.buffer_font_family.clone()
		}
		font_features:  if ui {
			cx.events_host.settings.ui_font_features.clone()
		} else {
			cx.settings.buffer_font_features.clone()
		}
		font_fallbacks: if ui {
			cx.events_host.settings.ui_font_fallbacks.clone()
		} else {
			cx.settings.buffer_font_fallbacks.clone()
		}
		font_size:      font_size
		font_weight:    if ui {
			cx.events_host.settings.ui_font_weight
		} else {
			cx.events_host.settings.buffer_font_weight
		}
		line_height:    font_size * cx.settings.buffer_line_height
	}
	if refinement := editor.events.text_style_refinement {
		if value := refinement.font_family { text.font_family = value.clone() }
		if value := refinement.font_size {
			text.font_size = value
			text.line_height = value * cx.settings.buffer_line_height
		}
		if value := refinement.font_weight { text.font_weight = value }
		if value := refinement.line_height { text.line_height = value }
		if value := refinement.italic { text.italic = value }
		if value := refinement.color { text.color = value }
		if value := refinement.font_features { text.font_features = value.clone() }
		if value := refinement.font_fallbacks { text.font_fallbacks = value.clone() }
	}
	mut background := if ui { Color{} } else { cx.theme.colors['editor_background'] or { Color{} } }
	if editor.mode.kind == .minimap { background.a *= f32(0.7) }
	local_player := if cx.theme.players.len > 0 { cx.theme.players[0] } else { PlayerColor{} }
	return EditorStyle{
		background:             background
		border:                 cx.theme.colors['border'] or { Color{} }
		local_player:           local_player
		text:                   text
		scrollbar_width:        cx.settings.scrollbar_width
		syntax:                 cx.theme.syntax.clone()
		status:                 cx.theme.status
		inlay_hints_style:      make_inlay_hints_style(cx)
		edit_prediction_styles: cx.events_host.suggestion_styles.clone()
		unnecessary_code_fade:  cx.settings.unnecessary_code_fade
		show_underlines:        editor.mode.kind != .minimap
	}
}

pub fn (editor &Editor) breadcrumbs_inner(cx &EditorContext) ?[]EventBreadcrumb {
	mut breadcrumbs := []EventBreadcrumb{}
	if editor.buffer.singleton {
		mut title := cx.events_host.title.clone()
		if header := editor.events.breadcrumb_header {
			title = header.clone()
		} else if file := editor.buffer.file {
			title = if editor.project_id != none && cx.events_host.project_visible_worktrees > 1 {
				cx.events_host.resolved_file_paths_with_root[editor.buffer.id] or { file.path.clone() }
			} else {
				cx.events_host.resolved_file_paths[editor.buffer.id] or { file.path.clone() }
			}
		}
		breadcrumbs << EventBreadcrumb{ text: title }
	}
	if outline := cx.events_host.outline_at_cursor {
		if editor.event_buffer_info(outline.buffer_id) != none {
			breadcrumbs << outline.symbols.clone()
		}
	}
	if breadcrumbs.len == 0 { return none }
	return breadcrumbs
}
