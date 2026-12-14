// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/go_to_line/src/cursor_position.rs.
module cursorposition

import sync.arc
import modules.ui.uiicon

pub struct Point implements Copy {
pub:
	row    u32
	column u32
}

pub struct Selection implements Copy {
pub:
	id       u64
	start    Point
	end      Point
	reversed bool
}

pub fn (selection Selection) head() Point {
	return if selection.reversed { selection.start } else { selection.end }
}

pub struct SelectionStats implements Copy {
pub:
	lines      u64
	characters u64
	selections u64
}

pub struct UserCaretPosition implements Copy {
pub:
	line      u32
	character u32
}

// Snapshot adapters retain the actual UTF-8 text and translated buffer points.
// An excerpt-boundary position absent from mappings uses the multi-buffer text.
pub struct BufferPoint implements IClone {
pub:
	display     Point
	point       Point
	line_prefix string
}

pub struct MultiBufferSnapshot {
pub:
	text          string
	mapped_points []BufferPoint
}

fn offset_at(text &string, point Point) int {
	mut row := u32(0)
	mut line_start := 0
	for index, byte in *text {
		if row == point.row { break }
		if byte == `\n` {
			row++
			line_start = index + 1
		}
	}
	assert row == point.row
	offset := line_start + int(point.column)
	assert offset >= line_start && offset <= text.len
	assert offset == text.len || ((*text)[offset] & 0xc0) != 0x80
	return offset
}

fn scalar_count(text &string, first int, last int) u64 {
	assert 0 <= first && first <= last && last <= text.len
	mut count := u64(0)
	for i in first .. last { if ((*text)[i] & 0xc0) != 0x80 { count++ } }
	return count
}

pub fn (snapshot &MultiBufferSnapshot) text_summary(start Point, end Point) u64 {
	return scalar_count(&snapshot.text, offset_at(&snapshot.text, start), offset_at(&snapshot.text, end))
}

pub fn at_selection_end(selection Selection, snapshot &MultiBufferSnapshot) UserCaretPosition {
	end := selection.head()
	mut row := end.row
	mut character := u64(0)
	mut mapped := false
	for point in snapshot.mapped_points {
		if point.display == end {
			row = point.point.row
			character = scalar_count(&point.line_prefix, 0, point.line_prefix.len)
			mapped = true
			break
		}
	}
	if !mapped { character = snapshot.text_summary(Point{ row: end.row }, end) }
	assert row < u32(0xffffffff) && character < u64(0xffffffff)
	return UserCaretPosition{ line: row + 1, character: u32(character) + 1 }
}

pub enum EditorMode {
	full
	auto_height
	single_line
	minimap
}

pub struct EditorSnapshot {
pub:
	mode            EditorMode
	selection_count u64
	selections      []Selection
	excerpt_count   u64
	buffer          MultiBufferSnapshot
}

pub struct Resource implements Owned, Drop {
pub:
	token   u64
	release fn (u64) = no_release
}

fn no_release(_ u64) {}

pub fn (mut resource Resource) drop() { resource.release(resource.token) }

pub fn resource(token u64, release fn (u64)) arc.Arc[Resource] {
	return arc.new(Resource{ token: token, release: release })
}

// GPUI's event loop calls poll() for a spawned task, then timer_elapsed() when
// its exact Duration timer fires. Task IDs reject stale wakeups after replacement.
pub struct Host implements Copy {
pub:
	is_singleton  fn (u64) !bool                     = missing_singleton
	snapshot      fn (u64) !EditorSnapshot           = missing_snapshot
	focus         fn (u64) !Resource                 = missing_resource
	subscribe     fn (u64) !Resource                 = missing_resource
	spawn         fn (u64)                           = no_release
	timer         fn (u64, uiicon.Duration)          = missing_timer
	cancel_task   fn (u64)                           = no_release
	notify        fn ()                              = no_notify
	active_editor fn (u64) ?arc.Arc[Resource]        = missing_active_editor
	active_buffer fn (u64) ?Resource                 = missing_buffer
	toggle_modal  fn (arc.Arc[Resource], Resource) ! = missing_modal
}

fn missing_singleton(_ u64) !bool { return error('Editor singleton adapter is unavailable') }

fn missing_snapshot(_ u64) !EditorSnapshot {
	return error('Editor snapshot adapter is unavailable')
}

fn missing_resource(_ u64) !Resource {
	return error('GPUI focus/subscription adapter is unavailable')
}

fn missing_timer(_ u64, _ uiicon.Duration) { panic('GPUI background timer adapter is unavailable') }

fn no_notify() {}

fn missing_active_editor(_ u64) ?arc.Arc[Resource] { return none }

fn missing_buffer(_ u64) ?Resource { return none }

fn missing_modal(_ arc.Arc[Resource], _ Resource) ! {
	return error('GoToLine modal adapter is unavailable')
}

pub struct CursorLifetime implements Copy {
	marker bool
}

struct UpdateTask implements Owned, Drop {
mut:
	id        u64
	editor    arc.Weak[Resource]
	debounce  ?uiicon.Duration
	started   bool
	waiting   bool
	completed bool
	cancel    fn (u64) = no_release
}

fn (mut task UpdateTask) drop() { if !task.completed { task.cancel(task.id) } }

pub struct CursorPosition implements Owned {
mut:
	position_value ?UserCaretPosition
	selected_count SelectionStats
	context        []arc.Arc[Resource]
	workspace      arc.Weak[Resource]
	lifetime       arc.Arc[CursorLifetime]
	updates        []UpdateTask
	observation    []Resource
	generation     u64
}

pub fn new_cursor(workspace &arc.Arc[Resource]) CursorPosition {
	return CursorPosition{ workspace: workspace.downgrade(), lifetime: arc.new(CursorLifetime{}) }
}

pub fn (cursor &CursorPosition) position() ?UserCaretPosition { return cursor.position_value }

pub fn (cursor &CursorPosition) selection_stats() SelectionStats { return cursor.selected_count }

pub fn (cursor &CursorPosition) pending_id() ?u64 {
	if cursor.updates.len == 0 { return none }
	return cursor.updates[0].id
}

pub fn (mut cursor CursorPosition) update_position(editor &arc.Arc[Resource], debounce ?uiicon.Duration, host &Host) {
	cursor.updates.clear()
	cursor.generation++
	cursor.updates << UpdateTask{ id: cursor.generation, editor: editor.downgrade(), debounce: debounce, cancel: host.cancel_task }
	host.spawn(cursor.generation)
}

fn (mut cursor CursorPosition) finish_task() {
	if cursor.updates.len > 0 { cursor.updates[0].completed = true }
	cursor.updates.clear()
}

pub fn (mut cursor CursorPosition) timer_elapsed(id u64, host &Host) {
	if cursor.updates.len == 0 || cursor.updates[0].id != id { return }
	cursor.updates[0].waiting = false
	cursor.poll(id, host)
}

pub fn (mut cursor CursorPosition) poll(id u64, host &Host) {
	if cursor.updates.len == 0 || cursor.updates[0].id != id || cursor.updates[0].waiting { return }
	editor := cursor.updates[0].editor.upgrade() or {
		cursor.finish_task()
		return
	}
	if !cursor.updates[0].started {
		cursor.updates[0].started = true
		is_singleton := host.is_singleton(editor.get().token) or { true }
		if !is_singleton {
			if debounce := cursor.updates[0].debounce {
				cursor.updates[0].waiting = true
				host.timer(id, debounce)
				return
			}
		}
	}
	snapshot := host.snapshot(editor.get().token) or {
		cursor.finish_task()
		return
	}
	focus := if snapshot.mode == .full {
		host.focus(editor.get().token) or {
			cursor.finish_task()
			return
		}
	} else {
		Resource{}
	}
	apply_snapshot(mut cursor, &snapshot, focus)
	cursor.finish_task()
	host.notify()
}

fn apply_snapshot(mut cursor CursorPosition, snapshot &EditorSnapshot, focus Resource) {
	mut characters := u64(0)
	mut lines := u64(0)
	mut last := ?Selection(none)
	if snapshot.mode == .full {
		if snapshot.excerpt_count > 0 {
			for selection in snapshot.selections {
				characters += snapshot.buffer.text_summary(selection.start, selection.end)
				if selection.start != selection.end {
					lines += u64(selection.end.row - selection.start.row)
					if selection.end.column != 0 { lines++ }
				}
				if previous := last {
					if selection.id > previous.id { last = selection }
				} else {
					last = selection
				}
			}
		}
		cursor.position_value = if selection := last {
			?UserCaretPosition(at_selection_end(selection, &snapshot.buffer))
		} else {
			?UserCaretPosition(none)
		}
		cursor.context.clear()
		cursor.context << arc.new(focus)
	} else {
		cursor.position_value = none
		cursor.context.clear()
	}
	cursor.selected_count = SelectionStats{ lines: lines, characters: characters, selections: snapshot.selection_count }
}

pub enum LineIndicatorFormat {
	short
	long
}

pub enum SettingsLineIndicatorFormat {
	short
	long
}

pub fn from_format(format SettingsLineIndicatorFormat) LineIndicatorFormat {
	return if format == .short { .short } else { .long }
}

pub struct SettingsContent {
pub mut:
	line_indicator_format ?SettingsLineIndicatorFormat
	status_bar            []StatusBarSettings
}

pub struct StatusBarSettings implements Copy {
pub mut:
	cursor_position_button bool = true
}

pub fn from_settings(content &SettingsContent) LineIndicatorFormat {
	format := content.line_indicator_format or { panic('line_indicator_format must be resolved before reading settings') }
	return from_format(format)
}

pub fn (cursor &CursorPosition) hide_setting(mut settings SettingsContent) {
	if settings.status_bar.len == 0 { settings.status_bar << StatusBarSettings{} }
	settings.status_bar[0].cursor_position_button = false
}

pub fn (cursor &CursorPosition) write_position(initial string, format LineIndicatorFormat) string {
	mut text := initial
	stats := cursor.selected_count
	if stats.lines == 0 && stats.characters == 0 && stats.selections <= 1 { return text }
	mut counts := []u64{}
	mut names := []string{}
	if stats.selections > 1 {
		counts << stats.selections
		names << 'selection'
	}
	if stats.lines > 1 {
		counts << stats.lines
		names << 'line'
	}
	if stats.characters > 0 {
		counts << stats.characters
		names << 'character'
	}
	if counts.len == 0 { return text }
	text += ' ('
	for i, count in counts {
		if i > 0 { text += ', ' }
		name := if format == .short { names[i][..1].clone() } else { names[i].clone() }
		suffix := if count > 1 && format == .long { 's' } else { '' }
		text += '${count} ${name}${suffix}'
	}
	text += ')'
	return text
}

pub struct CursorButton implements Owned {
pub:
	id          string = 'go-to-line-column'
	text        string
	aria_label  string
	small_label bool = true
	tab_index   int
	tooltip     string = 'Go to Line/Column'
	action      string = 'ToggleGoToLine'
	context     []arc.Arc[Resource]
mut:
	workspace arc.Weak[Resource]
	owner     arc.Weak[CursorLifetime]
}

pub struct RenderedCursor implements Owned {
pub:
	hidden  bool
	buttons []CursorButton
}

pub fn (cursor &CursorPosition) render(show_button bool, format LineIndicatorFormat, delimiter &string) RenderedCursor {
	return render_cursor(cursor, show_button, format, delimiter)
}

fn render_cursor(cursor &CursorPosition, show_button bool, format LineIndicatorFormat, delimiter &string) RenderedCursor {
	if !show_button { return RenderedCursor{ hidden: true } }
	position := cursor.position_value or { return RenderedCursor{} }
	text := cursor.write_position('${position.line}${*delimiter}${position.character}', format)
	mut context := []arc.Arc[Resource]{}
	for focus in cursor.context { context << focus.clone() }
	button := CursorButton{
		text:       text
		aria_label: 'Line ${position.line}, column ${position.character}'
		context:    context
		workspace:  cursor.workspace.clone()
		owner:      cursor.lifetime.downgrade()
	}
	return RenderedCursor{ buttons: [button] }
}

pub fn (button &CursorButton) click(host &Host) ! {
	click_button(button, host)!
}

fn click_button(button &CursorButton, host &Host) ! {
	owner := button.owner.upgrade() or { return }
	defer { drop_owned(owner) }
	workspace := button.workspace.upgrade() or { return }
	defer { drop_owned(workspace) }
	editor := host.active_editor(workspace.get().token) or { return }
	buffer := host.active_buffer(editor.get().token) or { return }
	host.toggle_modal(editor, buffer)!
}

pub enum EditorEvent {
	selections_changed
	other
}

pub fn (mut cursor CursorPosition) editor_event(editor &arc.Arc[Resource], event EditorEvent, host &Host) {
	if event == .selections_changed {
		cursor.update_position(editor, uiicon.milliseconds(50), host)
	}
}

pub fn (mut cursor CursorPosition) set_active_pane_item(editors &[]arc.Arc[Resource], host &Host) ! {
	if editors.len > 0 {
		editor := (*editors)[0].clone()
		subscription := host.subscribe(editor.get().token)!
		cursor.observation.clear()
		cursor.observation << subscription
		cursor.update_position(&editor, none, host)
	} else {
		cursor.position_value = none
		cursor.observation.clear()
	}
	host.notify()
}
