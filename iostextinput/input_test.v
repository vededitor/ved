// vtest vflags: -ownership -gc none
module iostextinput

import sync.arc

struct TestHost {
mut:
	accepts           bool = true
	handler_available bool = true
	responder         bool
	selection         ?Range = Range{ start: 0, end: 0 }
	marked            ?Range
	editable          ?Range
	text              string = 'hello'
	adjusted          ?Range
	events            []string
	replacements      []string
	last_range        ?Range
	marked_selection  ?Range
	defer_count       int
	reload_count      int
	warns             int
	hit               ?u64 = u64(2)
	last_point        Point
	native_sequence   ?NativeRange
	primitive_calls   int
}

fn (mut h TestHost) assert_main_thread() {}

fn (mut h TestHost) create_view(_ Rect) arc.Arc[NativeObject] {
	return native_object(1, no_release)
}

fn (mut h TestHost) is_first_responder(_ u64) bool { return h.responder }

fn (mut h TestHost) resign_first_responder(_ u64) bool {
	h.responder = false
	h.events << 'resign'
	return true
}

fn (mut h TestHost) become_first_responder(_ u64) bool {
	h.responder = true
	h.events << 'become'
	return true
}

fn (mut h TestHost) reload_input_views(_ u64) { h.reload_count++ }

fn (mut h TestHost) defer_reconcile(_ arc.Arc[NativeObject]) { h.defer_count++ }

fn (mut h TestHost) text_will_change(_ u64, _ u64) { h.events << 'text-will' }

fn (mut h TestHost) selection_will_change(_ u64, _ u64) { h.events << 'selection-will' }

fn (mut h TestHost) selection_did_change(_ u64, _ u64) { h.events << 'selection-did' }

fn (mut h TestHost) text_did_change(_ u64, _ u64) { h.events << 'text-did' }

fn (mut h TestHost) superview(_ u64) ?arc.Arc[NativeObject] { return native_object(99, no_release) }

fn (mut h TestHost) create_tokenizer(_ u64) arc.Arc[NativeObject] {
	return native_object(7, no_release)
}

fn (mut h TestHost) copy_marked_style(_ u64) arc.Arc[NativeObject] {
	return native_object(8, no_release)
}

fn (mut h TestHost) handler_for_window(_ u64) ?u64 {
	if !h.handler_available { return none }
	return 10
}

fn (mut h TestHost) accepts_focused_text_input(_ u64) bool { return h.accepts }

fn (mut h TestHost) selected_text_range(_ u64) ?Range { return h.selection }

fn (mut h TestHost) marked_text_range(_ u64) ?Range { return h.marked }

fn (mut h TestHost) editable_range(_ u64) ?Range { return h.editable }

fn (mut h TestHost) text_length_utf16(_ u64) ?u64 { return utf16_length(&h.text) }

fn (mut h TestHost) text_for_range(_ u64, r Range) ?ReadResult {
	if r.start > r.end || r.end > u64(h.text.len) { return none }
	return ReadResult{ text: h.text[int(r.start)..int(r.end)].clone(), adjusted: h.adjusted }
}

fn (mut h TestHost) replace_text(_ u64, r ?Range, s &string) {
	h.replacements << s.clone()
	h.last_range = r
}

fn (mut h TestHost) set_selected_text_range(_ u64, r Range) { h.selection = r }

fn (mut h TestHost) replace_and_mark_text(_ u64, s &string, r ?Range) {
	h.replacements << s.clone()
	h.marked_selection = r
}

fn (mut h TestHost) unmark_text(_ u64) { h.marked = none }

fn (mut h TestHost) bounds_for_range(_ u64, _ Range) ?PixelBounds {
	return PixelBounds{ x: 12, y: 20, width: 0, height: 30 }
}

fn (mut h TestHost) selection_bounds_for_range(_ u64, _ Range) []PixelBounds {
	return [PixelBounds{ x: 0, width: 5 }, PixelBounds{ x: 5, width: 5 }]
}

fn (mut h TestHost) character_index_for_point(_ u64, p Point) ?u64 {
	h.last_point = p
	return h.hit
}

fn (mut h TestHost) composed_sequence_at_utf16(_ &string, offset u64) NativeRange {
	h.primitive_calls++
	if sequence := h.native_sequence { return sequence }
	return NativeRange{ location: offset, length: 1 }
}

fn (mut h TestHost) warn(_ &string) { h.warns++ }

fn make_window() arc.Arc[NativeObject] { return native_object(2, no_release) }

fn make_view(window &arc.Arc[NativeObject], mut host TestHost) TextInputView {
	mut view := new_view(Rect{}, mut host)
	view.set_window(window.downgrade())
	return view
}

fn test_checked_offsets_ranges_and_utf16() {
	assert checked_range(~u64(0), 1, ~u64(0)) == none
	assert checked_range(4, 2, 5) == none
	assert checked_range(5, 0, 5) or { panic('end') } == Range{ start: 5, end: 5 }
	assert checked_offset(0, -1, 5) == none
	assert checked_offset(1, min_i64, ~u64(0)) == none
	assert checked_offset(~u64(0), 1, ~u64(0)) == none
	assert checked_offset(5, -2, 5) or { panic('offset') } == 3
	unicode := 'a😀é'
	assert utf16_length(&unicode) == 4
	assert contains_range(Range{ start: 2, end: 4 }, Range{ start: 4, end: 4 })
	assert !contains_range(Range{ start: 2, end: 4 }, Range{ start: 3, end: 2 })
}

fn test_session_identity_retained_across_focus_changes() {
	mut host := TestHost{}
	window := make_window()
	mut view := make_view(&window, mut host)
	view.set_input_field(10, mut host)
	position := view.new_position(2)
	range := view.new_range(Range{ start: 1, end: 4 })
	assert view.validated_offset(&position) or { panic('valid') } == 2
	view.set_input_field(10, mut host)
	assert view.validated_range(&range) != none
	view.set_input_field(11, mut host)
	assert view.validated_offset(&position) == none
	assert position.session.strong_count() == 2
	new_position := view.new_position(2)
	assert !arc.ptr_eq(&position.session, &new_position.session)
	view.state_changed(.focus_lost, mut host)
	assert view.validated_offset(&new_position) == none
}

fn test_deferred_reconcile_and_delegate_order() {
	mut host := TestHost{}
	window := make_window()
	mut view := make_view(&window, mut host)
	delegate := native_object(3, no_release)
	view.set_input_delegate(&delegate)
	view.state_changed(.focus_gained, mut host)
	view.refresh_keyboard(mut host)
	assert host.defer_count == 1 && !host.responder
	view.reconcile_text_input(mut host)
	assert host.responder && view.can_become_first_responder()
	assert delegate.strong_count() == 1
	assert window.strong_count() == 1
	assert host.events == ['become', 'text-will', 'selection-will', 'selection-did', 'text-did']
	view.set_configuration(Configuration{ autocorrect: true, suggestions: true, autocapitalize: .words, input_action: .send }, mut host)
	view.reconcile_text_input(mut host)
	assert host.reload_count == 1
	assert view.autocorrection_type() && view.spell_checking_type() && view.inline_prediction_type()
	assert view.autocapitalization_type() == .words && view.return_key_type() == .send
	view.resign_first_responder(mut host)
	view.refresh_keyboard(mut host)
	view.reconcile_text_input(mut host)
	assert !host.responder && !view.keyboard_desired
}

fn test_invalid_selection_refuses_keyboard_and_edits() {
	mut host := TestHost{ editable: Range{ start: 1, end: 4 }, selection: Range{ start: 0, end: 0 } }
	window := make_window()
	mut view := make_view(&window, mut host)
	view.set_keyboard_visible(true, mut host)
	view.reconcile_text_input(mut host)
	assert !view.keyboard_eligible
	text := 'x'
	view.insert_text(&text, mut host)
	assert host.replacements.len == 0
	host.selection = Range{ start: 2, end: 2 }
	host.marked = Range{ start: 0, end: 5 }
	view.insert_text(&text, mut host)
	assert host.replacements.len == 0
	host.marked = none
	view.insert_text(&text, mut host)
	assert host.replacements == ['x'] && !view.native_edit
	host.accepts = false
	view.delete_backward(mut host)
	assert host.replacements.len == 1
}

fn test_read_adjustment_and_grapheme_delete() {
	mut host := TestHost{ selection: Range{ start: 3, end: 3 } }
	window := make_window()
	mut view := make_view(&window, mut host)
	range := view.new_range(Range{ start: 1, end: 3 })
	assert view.text_in_range(&range, mut host) or { panic('text') } == 'el'
	host.adjusted = Range{ start: 0, end: 3 }
	assert view.text_in_range(&range, mut host) == none
	host.adjusted = none
	host.native_sequence = NativeRange{ location: 1, length: 2 }
	view.delete_backward(mut host)
	assert host.last_range or { panic('range') } == Range{ start: 1, end: 3 }
	host.selection = Range{ start: 0, end: 0 }
	view.delete_backward(mut host)
	assert host.replacements.len == 1
	text := 'x'
	before := host.primitive_calls
	assert composed_character_range(&text, 1, mut host) == none
	assert host.primitive_calls == before
}

fn test_geometry_navigation_and_selection_flags() {
	mut host := TestHost{}
	window := make_window()
	view := make_view(&window, mut host)
	a := view.new_position(1)
	b := view.new_position(4)
	range := view.text_range(&b, &a) or { panic('range') }
	assert range.range == Range{ start: 1, end: 4 }
	assert view.compare_position(&a, &b) == .ascending && view.offset_from_position(&a, &b) == 3
	rect := view.caret_rect(&a, mut host)
	assert rect.width == 1 && rect.height == 30
	rects := view.selection_rects(&range, mut host)
	assert rects.len == 2 && rects[0].contains_start() && !rects[0].contains_end() && rects[1].contains_end()
	assert !rects[0].is_vertical() && rects[0].writing_direction() == .natural
	assert view.position_direction(&a, .left, min_i64, mut host) == none
	position := view.position_direction(&a, .down, 2, mut host) or { panic('position') }
	assert position.offset == 2 && host.last_point.y == 95
	first := view.beginning_of_document(mut host)
	last := view.end_of_document(mut host)
	assert first.offset == 0 && last.offset == 5
	parent := view.text_input_view(mut host)
	assert parent.get().id == 99
}

fn test_marked_text_and_native_edit_invalidation() {
	mut host := TestHost{}
	window := make_window()
	mut view := make_view(&window, mut host)
	view.set_marked_text('😀', NativeRange{ location: 1, length: 1 }, mut host)
	assert host.marked_selection or { panic('utf16 selection') } == Range{ start: 1, end: 2 }
	view.set_marked_text('x', NativeRange{ location: 2, length: 1 }, mut host)
	assert host.marked_selection == none
	view.native_edit = true
	view.state_changed(.content_changed, mut host)
	assert !view.update_pending
	view.native_edit = false
	view.state_changed(.selection_changed, mut host)
	assert view.selection_changed && !view.content_changed
	style := native_object(9, no_release)
	view.set_marked_text_style(&style, mut host)
	saved := view.marked_text_style() or { panic('style') }
	assert saved.get().id == 8
	view.set_marked_text_style(none, mut host)
	assert view.marked_text_style() == none
}

fn weak_delegate(mut view TextInputView) {
	delegate := native_object(6, no_release)
	view.set_input_delegate(&delegate)
}

fn test_weak_delegate_and_window_lifetimes() {
	mut host := TestHost{}
	window := make_window()
	mut view := make_view(&window, mut host)
	weak_delegate(mut view)
	assert view.input_delegate() == none
	p := view.new_position(2)
	assert p.session.strong_count() == 2
	assert view.with_handler(mut host) != none
	host.handler_available = false
	assert view.with_handler(mut host) == none
}

fn test_handler_leases_release_native_windows() {
	mut host := TestHost{}
	window := make_window()
	mut view := make_view(&window, mut host)
	assert view.has_text(mut host)
	view.set_selected_text_range(none, mut host)
	assert host.selection or { panic('selection') } == Range{}
	assert window.strong_count() == 1
	text := 'x'
	view.insert_text(&text, mut host)
	assert window.strong_count() == 1
	host.handler_available = false
	assert view.document_range(mut host) == none
	assert window.strong_count() == 1
}
