module cursorposition

import sync.arc
import modules.ui.uiicon

#include "@VMODROOT/modules/editor/cursorposition/ownership_checks/counters.h"

fn C.cursor_reset()
fn C.cursor_release(u64)
fn C.cursor_released(u64) int
fn C.cursor_notify()
fn C.cursor_cancel(u64)
fn C.cursor_spawn(u64)
fn C.cursor_timer(u64, u64, u32)
fn C.cursor_modal()
fn C.cursor_count(int) int
fn C.cursor_nanos() u32

fn release(token u64) { C.cursor_release(token) }

fn notify() { C.cursor_notify() }

fn cancel(token u64) { C.cursor_cancel(token) }

fn spawn_task(token u64) { C.cursor_spawn(token) }

fn timer(token u64, period uiicon.Duration) {
	C.cursor_timer(token, period.secs(), period.subsec_nanos())
}

fn singleton(token u64) !bool { return token != 2 }

fn snapshot(token u64) !EditorSnapshot {
	return EditorSnapshot{
		mode:            if token == 3 { .minimap } else { .full }
		selection_count: 2
		excerpt_count:   if token == 4 { u64(0) } else { u64(1) }
		selections:      [
			Selection{ id: 4, start: Point{ row: 1 }, end: Point{ row: 1, column: 1 } },
			Selection{ id: 1, start: Point{}, end: Point{ row: 1 } },
		]
		buffer:          MultiBufferSnapshot{ text: 'aé\nz'.clone() }
	}
}

fn focus(token u64) !Resource { return Resource{ token: 200 + token, release: release } }

fn subscribe(token u64) !Resource { return Resource{ token: 100 + token, release: release } }

fn active_editor(_ u64) ?arc.Arc[Resource] { return resource(1, release) }

fn active_buffer(_ u64) ?Resource { return Resource{ token: 300, release: release } }

fn modal(editor arc.Arc[Resource], buffer Resource) ! {
	assert editor.get().token == 1 && buffer.token == 300
	C.cursor_modal()
}

fn host() Host {
	return Host{
		is_singleton:  singleton
		snapshot:      snapshot
		focus:         focus
		subscribe:     subscribe
		spawn:         spawn_task
		timer:         timer
		cancel_task:   cancel
		notify:        notify
		active_editor: active_editor
		active_buffer: active_buffer
		toggle_modal:  modal
	}
}

fn test_unicode_caret_mapping_and_reversed_selection() {
	snapshot := MultiBufferSnapshot{ text: 'aé🙂\nz'.clone(), mapped_points: [BufferPoint{ display: Point{ row: 1, column: 1 }, point: Point{ row: 17, column: 2 }, line_prefix: 'é'.clone() }] }
	assert at_selection_end(Selection{ end: Point{ column: 7 } }, &snapshot) == UserCaretPosition{ line: 1, character: 4 }
	assert at_selection_end(Selection{ end: Point{ row: 1, column: 1 } }, &snapshot) == UserCaretPosition{ line: 18, character: 2 }
	assert at_selection_end(Selection{ start: Point{ column: 1 }, end: Point{ row: 1, column: 1 }, reversed: true }, &snapshot) == UserCaretPosition{ line: 1, character: 2 }
}

fn test_selection_statistics_latest_id_and_mode_rules() {
	C.cursor_reset()
	workspace := resource(50, release)
	editor := resource(1, release)
	mut cursor := new_cursor(&workspace)
	host := host()
	cursor.update_position(&editor, none, &host)
	cursor.poll(cursor.pending_id() or { panic('missing task') }, &host)
	assert cursor.selection_stats() == SelectionStats{ lines: 2, characters: 4, selections: 2 }
	assert cursor.position() or { panic('missing position') } == UserCaretPosition{ line: 2, character: 2 }
	assert C.cursor_count(0) == 1 && C.cursor_count(1) == 0
	assert cursor.context.len == 1
	minimap := resource(3, release)
	cursor.update_position(&minimap, none, &host)
	cursor.poll(cursor.pending_id() or { panic('missing task') }, &host)
	assert cursor.position() == none && cursor.context.len == 0
	assert cursor.selection_stats() == SelectionStats{ selections: 2 }
	assert C.cursor_released(201) == 1
	empty := resource(4, release)
	cursor.update_position(&empty, none, &host)
	cursor.poll(cursor.pending_id() or { panic('missing task') }, &host)
	assert cursor.position() == none && cursor.context.len == 1
}

fn test_debounce_uses_live_editor_and_replaces_pending_tasks() {
	C.cursor_reset()
	workspace := resource(50, release)
	editor := resource(2, release)
	mut cursor := new_cursor(&workspace)
	host := host()
	cursor.editor_event(&editor, .other, &host)
	assert cursor.pending_id() == none
	cursor.editor_event(&editor, .selections_changed, &host)
	old_id := cursor.pending_id() or { panic('missing task') }
	cursor.poll(old_id, &host)
	assert C.cursor_count(2) == 1 && C.cursor_nanos() == 50000000
	assert cursor.position() == none
	cursor.editor_event(&editor, .selections_changed, &host)
	new_id := cursor.pending_id() or { panic('missing task') }
	assert new_id != old_id && C.cursor_count(1) == 1
	cursor.timer_elapsed(old_id, &host)
	assert cursor.position() == none
	cursor.poll(new_id, &host)
	cursor.timer_elapsed(new_id, &host)
	assert cursor.position() != none && cursor.pending_id() == none
	assert C.cursor_count(1) == 1
}

fn queue_doomed_editor(mut cursor CursorPosition, host &Host) {
	editor := resource(2, release)
	cursor.update_position(&editor, uiicon.milliseconds(50), host)
}

fn test_expired_editor_noops_and_singleton_skips_timer() {
	C.cursor_reset()
	workspace := resource(50, release)
	mut cursor := new_cursor(&workspace)
	host := host()
	queue_doomed_editor(mut cursor, &host)
	cursor.poll(cursor.pending_id() or { panic('missing task') }, &host)
	assert cursor.pending_id() == none && cursor.position() == none
	assert C.cursor_count(2) == 0
	editor := resource(1, release)
	cursor.update_position(&editor, uiicon.milliseconds(50), &host)
	cursor.poll(cursor.pending_id() or { panic('missing task') }, &host)
	assert cursor.position() != none && C.cursor_count(2) == 0
}

fn test_long_short_text_hidden_button_and_click() {
	C.cursor_reset()
	workspace := resource(50, release)
	editor := resource(1, release)
	mut cursor := new_cursor(&workspace)
	host := host()
	cursor.update_position(&editor, none, &host)
	cursor.poll(cursor.pending_id() or { panic('missing task') }, &host)
	delimiter := ':'
	long := cursor.render(true, .long, &delimiter)
	assert long.buttons[0].text == '2:2 (2 selections, 2 lines, 4 characters)'
	assert long.buttons[0].aria_label == 'Line 2, column 2'
	assert long.buttons[0].context.len == 1 && long.buttons[0].tab_index == 0
	long.buttons[0].click(&host) or { panic(err) }
	assert cursor.lifetime.strong_count() == 1
	assert workspace.strong_count() == 1
	assert C.cursor_count(3) == 1 && C.cursor_released(300) == 1
	short := cursor.render(true, .short, &delimiter)
	assert short.buttons[0].text == '2:2 (2 s, 2 l, 4 c)'
	hidden := cursor.render(false, .long, &delimiter)
	assert hidden.hidden && hidden.buttons.len == 0
	mut settings := SettingsContent{ line_indicator_format: .short }
	assert from_settings(&settings) == .short
	cursor.hide_setting(mut settings)
	assert !settings.status_bar[0].cursor_position_button
}

fn dead_cursor_button(workspace &arc.Arc[Resource], editor &arc.Arc[Resource], host &Host) RenderedCursor {
	mut cursor := new_cursor(workspace)
	cursor.set_active_pane_item(&[editor.clone()], host) or { panic(err) }
	cursor.poll(cursor.pending_id() or { panic('missing task') }, host)
	delimiter := ':'
	return cursor.render(true, .long, &delimiter)
}

fn test_subscription_lifecycle_and_dead_listener() {
	C.cursor_reset()
	workspace := resource(50, release)
	editor := resource(1, release)
	host := host()
	rendered := dead_cursor_button(&workspace, &editor, &host)
	assert C.cursor_released(101) == 1
	rendered.buttons[0].click(&host) or { panic(err) }
	assert C.cursor_count(3) == 0
	assert C.cursor_released(201) == 0
	assert rendered.buttons[0].context[0].strong_count() == 1
	drop_owned(rendered)
	assert C.cursor_released(201) == 1
	mut cursor := new_cursor(&workspace)
	cursor.set_active_pane_item(&[editor.clone()], &host) or { panic(err) }
	id := cursor.pending_id() or { panic('missing task') }
	cursor.set_active_pane_item(&[]arc.Arc[Resource]{}, &host) or { panic(err) }
	assert cursor.position() == none
	// The Rust non-editor branch drops the subscription, but does not cancel
	// an already spawned update for a still-live editor.
	assert cursor.pending_id() or { panic('missing retained task') } == id
	cursor.poll(id, &host)
	assert cursor.position() != none
}
