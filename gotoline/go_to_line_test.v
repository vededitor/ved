// vtest vflags: -ownership
// SPDX-License-Identifier: GPL-3.0-or-later
module gotoline

import sync.arc

struct MockRelease implements Drop, NativeRelease {}

fn (mut release MockRelease) release(_ u64) {}

fn (mut release MockRelease) drop() {}

fn handle(id u64) arc.Arc[NativeHandle] { return native_handle(id, MockRelease{}) }

struct MockHost {
mut:
	query                string
	placeholder          ?arc.Arc[string]
	caret                UserCaretPosition = UserCaretPosition{ line: 4, character: 3 }
	max_row              u32               = 9
	excerpt_rows         []u32             = [u32(3), 9, 6]
	workspace_exists     bool              = true
	buffer_exists        bool              = true
	anchor_exists        bool              = true
	active               bool              = true
	empty_row            ?u32
	observed             []EditorObserver
	actions              []RegisteredToggle
	tabs                 []TabAction
	modals               []ModalRequest
	listeners            []LineEditorListener
	releases             []ReleaseListener
	subscription_weaks   []arc.Weak[NativeHandle]
	workspace_weaks      []arc.Weak[NativeHandle]
	snapshot_weaks       []arc.Weak[NativeHandle]
	multibuffer_weaks    []arc.Weak[NativeHandle]
	dismissed            int
	cleared              int
	restored             int
	centered             int
	focused              int
	editor_notifications int
	modal_notifications  int
	selected             ?Anchor
	highlight            ?AnchorRange
	requested            ?Point
	last_scroll          ?ScrollPosition
}

fn (mut h MockHost) observe_editors(observer EditorObserver) { h.observed << observer }

fn (mut h MockHost) register_toggle(_ u64, action RegisteredToggle) { h.actions << action }

fn (mut h MockHost) workspace_for_editor(_ u64) ?arc.Arc[NativeHandle] {
	if !h.workspace_exists { return none }
	lease := handle(10)
	h.workspace_weaks << lease.downgrade()
	return lease
}

fn (mut h MockHost) active_buffer(_ u64) ?arc.Arc[NativeHandle] {
	if !h.buffer_exists { return none }
	return handle(2)
}

fn (mut h MockHost) toggle_modal(_ u64, request ModalRequest) { h.modals << request }

fn (mut h MockHost) user_caret_at_selection_end(_ u64) UserCaretPosition { return h.caret }

fn (mut h MockHost) buffer_snapshot(id u64) BufferSnapshot {
	lease := handle(100)
	h.snapshot_weaks << lease.downgrade()
	return BufferSnapshot{ lease: lease, buffer_id: id, max_point: Point{ row: h.max_row, column: 20 } }
}

fn (mut h MockHost) editor_snapshot(_ u64) arc.Arc[NativeHandle] {
	lease := handle(101)
	h.multibuffer_weaks << lease.downgrade()
	return lease
}

fn (mut h MockHost) excerpts_for_buffer(_ u64, _ u64) []Excerpt {
	mut result := []Excerpt{}
	for row in h.excerpt_rows {
		result << Excerpt{ context_end: Anchor{ position: Point{ row: row } } }
	}
	return result
}

fn (mut h MockHost) text_point(_ u64, anchor Anchor) Point { return anchor.position }

fn (mut h MockHost) scroll_position(_ u64) ScrollPosition { return ScrollPosition{ x: 2, y: 8 } }

fn (mut h MockHost) create_single_line_editor() arc.Arc[NativeHandle] { return handle(5) }

fn (mut h MockHost) register_tab(_ u64, action TabAction) { h.tabs << action }

fn (mut h MockHost) set_placeholder(_ u64, text string) { h.placeholder = arc.new(text) }

fn (mut h MockHost) placeholder_text(_ u64) ?arc.Arc[string] {
	if h.placeholder != none { return h.placeholder.clone() }
	return none
}

fn (mut h MockHost) editor_text(_ u64) string { return h.query.clone() }

fn (mut h MockHost) set_text(_ u64, text arc.Arc[string]) { h.query = text.get().clone() }

fn (mut h MockHost) subscribe_line_editor(_ u64, listener LineEditorListener) arc.Arc[NativeHandle] {
	h.listeners << listener
	lease := handle(7)
	h.subscription_weaks << lease.downgrade()
	return lease
}

fn (mut h MockHost) subscribe_release(listener ReleaseListener) arc.Arc[NativeHandle] {
	h.releases << listener
	lease := handle(8)
	h.subscription_weaks << lease.downgrade()
	return lease
}

fn (mut h MockHost) editor_focus(_ u64) arc.Arc[NativeHandle] { return handle(55) }

fn (mut h MockHost) clear_row_highlights(_ u64) {
	h.cleared++
	h.highlight = none
}

fn (mut h MockHost) set_scroll_position(_ u64, position ScrollPosition) {
	h.restored++
	h.last_scroll = position
}

fn (mut h MockHost) notify_editor(_ u64) { h.editor_notifications++ }

fn (mut h MockHost) notify_modal() { h.modal_notifications++ }

fn (mut h MockHost) window_active() bool { return h.active }

fn (mut h MockHost) emit_dismiss() { h.dismissed++ }

fn (mut h MockHost) point_from_external_input(_ u64, row u32, character u32) Point {
	h.requested = Point{ row: row, column: character }
	return Point{ row: row, column: character }
}

fn (mut h MockHost) buffer_point_to_anchor(_ u64, buffer u64, point Point) ?Anchor {
	if !h.anchor_exists { return none }
	return Anchor{ buffer_id: buffer, position: point }
}

fn (mut h MockHost) clip_point_left(_ u64, point Point) Point {
	if point.row > h.max_row { return Point{ row: h.max_row } }
	if h.empty_row != none && point.row == h.empty_row { return Point{ row: point.row } }
	return point
}

fn (mut h MockHost) anchor_after(_ u64, point Point) Anchor {
	return Anchor{ buffer_id: 2, position: point }
}

fn (mut h MockHost) highlighted_line_color() Color { return Color{ a: 0.4 } }

fn (mut h MockHost) highlight_rows(_ u64, range AnchorRange, color Color, options RowHighlightOptions) {
	assert color.a == f32(0.4) && options.autoscroll
	h.highlight = range
}

fn (mut h MockHost) request_center_autoscroll(_ u64) { h.centered++ }

fn (mut h MockHost) select_cursor_center_unfold(_ u64, anchor Anchor) { h.selected = anchor }

fn (mut h MockHost) focus_editor(_ u64) { h.focused++ }

fn (mut h MockHost) border_variant_color() Color { return Color{ r: 0.7, a: 1 } }

fn test_relative_parser_last_direction_unicode_trim_and_integer_limits() {
	inputs := ['+12', '-3', 'f2', 'B4', '+-+fB5', '  ++ 7:99 ', '\u2003+8\u00a0', '+4294967295',
		'-4294967295', '-2147483648']
	expected := [12, -3, 2, -4, -5, 7, 8, -1, 1, int(-2147483647 - 1)]
	wide_expected := [i64(12), -3, 2, -4, -5, 7, 8, 4294967295, -4294967295, -2147483648]
	for i in 0 .. inputs.len {
		actual := relative_line_from_text(&inputs[i]) or { panic('invalid relative input') }
		assert actual == expected[i]
		wide := relative_line_offset_from_text(&inputs[i]) or { panic('invalid relative offset') }
		assert wide == wide_expected[i]
	}
	invalid := ['', '+', '12', 'f-  ', '+4294967296', 'x+2', '+1.5', '+-2x']
	for i in 0 .. invalid.len {
		assert relative_line_from_text(&invalid[i]) == none
		assert relative_line_offset_from_text(&invalid[i]) == none
	}
}

fn test_absolute_parser_retains_row_when_column_is_invalid() {
	text := '\u00a0+23 : +4\u3000'
	parsed := line_and_char_from_text(&text) or { panic('invalid') }
	column := parsed.character or { panic('missing column') }
	assert parsed.line == 23 && column == 4
	for input in ['12:', '12:x', '12:2:3'] {
		row := line_and_char_from_text(&input) or { panic('invalid row') }
		assert row.line == 12 && row.character == none
	}
	zero := '0:0'
	parsed_zero := line_and_char_from_text(&zero) or { panic('invalid zero') }
	assert parsed_zero.line == 0
	for invalid in ['-1', '', '4294967296', '1 2', ':3'] {
		assert line_and_char_from_text(&invalid) == none
	}
}

fn test_column_only_parser_accepts_positive_columns_and_unicode_whitespace() {
	input := '\u2003: 12\u3000'
	assert column_only_from_text(&input) or { panic('missing column') } == 12
	max := ':4294967295'
	assert column_only_from_text(&max) or { panic('missing maximum column') } == u32(0xffffffff)
	for invalid in ['', '12', '1:2', '+1:2', ':', ':0', ':x', ':-2', ':2:3', ':4294967296'] {
		assert column_only_from_text(&invalid) == none
	}
}

fn expired_action() RegisteredToggle {
	editor := handle(1)
	return RegisteredToggle{ editor: editor.downgrade() }
}

fn test_observer_installs_weak_toggle_and_missing_targets_return() {
	mut host := MockHost{}
	init(mut host)
	assert host.observed.len == 1
	observer := host.observed[0]
	editor := handle(1)
	observer.on_new(&editor, mut host)
	action := host.actions.pop()
	action.invoke(mut host)
	assert host.modals.len == 1
	assert editor.strong_count() == 2
	assert host.modals[0].active_editor.get().id == 1 && host.modals[0].active_buffer.get().id == 2
	host.workspace_exists = false
	action.invoke(mut host)
	assert editor.strong_count() == 2
	host.workspace_exists = true
	host.buffer_exists = false
	action.invoke(mut host)
	assert editor.strong_count() == 2
	for weak in host.workspace_weaks {
		assert weak.upgrade() == none
	}
	expired := expired_action()
	expired.invoke(mut host)
	assert host.modals.len == 1
}

fn consume_modal(modal GoToLine) {
	assert modal.subscriptions.len == 2
}

fn test_constructor_retains_subscriptions_and_uses_max_excerpt_row() {
	mut host := MockHost{}
	modal := new_modal(handle(1), handle(2), mut host)
	for weak in host.snapshot_weaks {
		assert weak.upgrade() == none
	}
	for weak in host.multibuffer_weaks {
		assert weak.upgrade() == none
	}
	assert *modal.current_text.get() == 'Current Line: 4 of 10 (column 3)'
	assert host.placeholder != none
	if host.placeholder != none {
		assert *host.placeholder.get() == '4:3'
	}
	focus := modal.focus_handle(mut host)
	assert focus.get().id == 55
	assert host.listeners.len == 1 && host.releases.len == 1
	consume_modal(modal)
	for i in 0 .. host.subscription_weaks.len {
		assert host.subscription_weaks[i].upgrade() == none
	}
}

fn test_tab_uses_placeholder_only_for_an_empty_live_editor() {
	mut host := MockHost{}
	modal := new_modal(handle(1), handle(2), mut host)
	tab := host.tabs.pop()
	tab.invoke(mut host)
	assert host.query == '4:3'
	assert modal.line_editor.strong_count() == 1
	host.query = '9'.to_owned()
	tab.invoke(mut host)
	assert host.query == '9'
	assert modal.line_editor.strong_count() == 1
	consume_modal(modal)
	host.query = ''.to_owned()
	tab.invoke(mut host)
	assert host.query == ''
}

fn test_anchor_mapping_saturates_and_converts_to_zero_based_coordinates() {
	mut host := MockHost{ query: '200:5' }
	modal := new_modal(handle(1), handle(2), mut host)
	anchor := modal.anchor_from_query(mut host) or { panic('no anchor') }
	assert anchor.position == Point{ row: 9, column: 4 }
	host.query = '-999'.to_owned()
	zero := modal.anchor_from_query(mut host) or { panic('no zero') }
	assert zero.position == Point{}
	host.query = '+2:99'.to_owned()
	next := modal.anchor_from_query(mut host) or { panic('no relative anchor') }
	assert next.position == Point{ row: 5, column: 0 }
	assert saturated_target(0xfffffffe, 12) == u32(0xffffffff)
	assert saturated_target(12, int(-2147483647 - 1)) == u32(0)
	host.anchor_exists = false
	assert modal.anchor_from_query(mut host) == none
}

fn test_highlight_empty_line_fallback_and_invalid_query_notification() {
	mut host := MockHost{ query: '4', empty_row: u32(3) }
	mut modal := new_modal(handle(1), handle(2), mut host)
	listener := host.listeners[0]
	listener.invoke(mut modal, .buffer_edited, mut host)
	assert host.highlight != none
	if host.highlight != none {
		assert host.highlight.start.position.row == 3
		assert host.highlight.end.position == Point{ row: 4, column: 0 }
	}
	assert host.centered == 1 && host.modal_notifications == 1
	host.query = 'invalid'.to_owned()
	modal.highlight_current_line(mut host)
	assert host.highlight == none
	assert host.centered == 1 && host.modal_notifications == 2
}

fn test_confirm_valid_and_invalid_queries_discard_saved_scroll() {
	mut host := MockHost{ query: '7:2' }
	mut modal := new_modal(handle(1), handle(2), mut host)
	modal.confirm(mut host)
	assert host.selected != none
	if host.selected != none {
		assert host.selected.position == Point{ row: 6, column: 1 }
	}
	assert host.focused == 1 && host.dismissed == 1
	modal.release(mut host)
	assert host.restored == 0
	mut invalid := new_modal(handle(1), handle(2), mut host)
	host.query = 'invalid'.to_owned()
	invalid.confirm(mut host)
	invalid.release(mut host)
	assert host.focused == 1 && host.dismissed == 2 && host.restored == 0
}

fn test_cancel_release_restores_scroll_once_and_before_dismiss_discards_it() {
	mut host := MockHost{}
	mut modal := new_modal(handle(1), handle(2), mut host)
	modal.cancel(mut host)
	assert host.dismissed == 1 && host.restored == 0
	release := host.releases[0]
	release.invoke(mut modal, mut host)
	release.invoke(mut modal, mut host)
	scroll := host.last_scroll or { panic('missing scroll') }
	assert host.restored == 1 && scroll == ScrollPosition{ x: 2, y: 8 }
	mut next := new_modal(handle(1), handle(2), mut host)
	assert next.on_before_dismiss()
	next.release(mut host)
	assert host.restored == 1
}

fn test_blur_only_dismisses_in_active_window_and_preserves_navigation() {
	mut host := MockHost{ active: false }
	mut modal := new_modal(handle(1), handle(2), mut host)
	modal.on_line_editor_event(.blurred, mut host)
	assert host.dismissed == 0 && modal.prev_scroll_position != none
	host.active = true
	modal.on_line_editor_event(.blurred, mut host)
	modal.release(mut host)
	assert host.dismissed == 1 && host.restored == 0
}

fn test_render_help_variants_share_fallback_and_retain_full_layout() {
	mut host := MockHost{}
	modal := new_modal(handle(1), handle(2), mut host)
	fallback := modal.render(mut host)
	assert arc.ptr_eq(&fallback.help_text, &modal.current_text)
	assert fallback.vertical && fallback.width_rems == 24 && fallback.elevation == 2
	assert fallback.key_context == 'GoToLine' && fallback.input_border_bottom == 1
	assert fallback.input_padding_x == 2 && fallback.input_padding_y == 1
	assert fallback.help_horizontal && fallback.help_padding_x == 2 && fallback.help_padding_y == 1
	assert fallback.help_gap == 1 && fallback.help_muted
	host.query = '+2'.to_owned()
	relative := modal.render(mut host)
	assert *relative.help_text.get() == 'Go to line 6 (+2 from current)'
	host.query = '12:3'.to_owned()
	position := modal.render(mut host)
	assert *position.help_text.get() == 'Go to line 12, character 3'
	host.query = '12'.to_owned()
	line := modal.render(mut host)
	assert *line.help_text.get() == 'Go to line 12'
}

struct CountingRelease implements Drop, NativeRelease {
mut:
	count   arc.Atomic[int]
	context arc.Arc[string]
}

fn (mut release CountingRelease) release(id u64) {
	assert id == 42 && *release.context.get() == 'captured'
	release.count.add(1)
}

fn (mut release CountingRelease) drop() {
	release.count.drop()
	release.context.drop()
}

fn released_context(count arc.Atomic[int]) (arc.Weak[NativeHandle], arc.Weak[string]) {
	context := arc.new('captured'.to_owned())
	weak_context := context.downgrade()
	lease := native_handle(42, CountingRelease{ count: count, context: context })
	shared_lease := lease.clone()
	assert shared_lease.strong_count() == 2
	return lease.downgrade(), weak_context
}

fn test_native_release_runs_once_and_destroys_its_owned_context() {
	count := arc.new_atomic(0)
	lease, context := released_context(count.clone())
	assert lease.upgrade() == none && context.upgrade() == none
	assert count.load() == 1
}
