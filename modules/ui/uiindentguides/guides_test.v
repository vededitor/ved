module uiindentguides

import sync.arc

struct EventLog {
mut:
	values []string
}

fn add_event(log &arc.Arc[EventLog], event string) {
	mut value := unsafe { &EventLog(log.get()) }
	value.values << event
}

fn clear_events(log &arc.Arc[EventLog]) {
	mut value := unsafe { &EventLog(log.get()) }
	value.values.clear()
}

struct Painted {
	bounds Bounds
	color  Hsla
}

struct WindowRecord {
	log arc.Arc[EventLog]
mut:
	hovered      []u64
	inserted     []Bounds
	painted      []Painted
	down         MouseDownHandler
	movement     MouseMoveHandler
	has_down     bool
	has_movement bool
}

struct RecordingWindow {
	record arc.Arc[WindowRecord]
}

fn (backend &RecordingWindow) request_layout(request LayoutRequest) u64 {
	assert request.default_style && request.children.len == 0
	add_event(&backend.record.get().log, 'layout')
	return 55
}

fn (backend &RecordingWindow) insert_hitbox(bounds Bounds, behavior HitboxBehavior) Hitbox {
	assert behavior == .normal
	mut record := unsafe { &WindowRecord(backend.record.get()) }
	record.inserted << bounds
	add_event(&record.log, 'insert:${record.inserted.len}')
	return Hitbox{u64(record.inserted.len)}
}

fn (backend &RecordingWindow) current_view() u64 {
	add_event(&backend.record.get().log, 'current_view')
	return 71
}

fn (backend &RecordingWindow) is_hovered(id u64) bool {
	add_event(&backend.record.get().log, 'hover:${id}')
	return id in backend.record.get().hovered
}

fn (backend &RecordingWindow) pixel_snap_bounds(bounds Bounds) Bounds {
	add_event(&backend.record.get().log, 'snap')
	// A native adapter test sentinel: the paint call must use this returned value.
	return Bounds{Point{bounds.origin.x + 0.25, bounds.origin.y + 0.5}, bounds.size}
}

fn (backend &RecordingWindow) paint_quad(bounds Bounds, color Hsla) {
	mut record := unsafe { &WindowRecord(backend.record.get()) }
	record.painted << Painted{bounds, color}
	add_event(&record.log, 'paint')
}

fn (backend &RecordingWindow) set_cursor_style(cursor CursorStyle, hitbox Hitbox) {
	assert cursor == .pointing_hand
	add_event(&backend.record.get().log, 'cursor:${hitbox.id}')
}

fn (backend &RecordingWindow) on_mouse_down(handler MouseDownHandler) {
	mut record := unsafe { &WindowRecord(backend.record.get()) }
	record.down = handler
	record.has_down = true
	add_event(&record.log, 'register_down')
}

fn (backend &RecordingWindow) on_mouse_move(handler MouseMoveHandler) {
	mut record := unsafe { &WindowRecord(backend.record.get()) }
	record.movement = handler
	record.has_movement = true
	add_event(&record.log, 'register_move')
}

fn (backend &RecordingWindow) stop_propagation() {
	add_event(&backend.record.get().log, 'stop')
}

fn (backend &RecordingWindow) prevent_default() {
	add_event(&backend.record.get().log, 'prevent')
}

fn (backend &RecordingWindow) notify(view u64) {
	add_event(&backend.record.get().log, 'notify:${view}')
}

struct ClickRecorder {
	log arc.Arc[EventLog]
}

fn (callback &ClickRecorder) click(layout &IndentGuideLayout, _window &Window) {
	add_event(&callback.log, 'click:${layout.offset.x}:${layout.offset.y}:${layout.length}')
}

struct TreeModel {
mut:
	indents           []u64
	ranges            []IndexRange
	render_dimensions []Point
}

struct ComputeTree {}

fn (callback &ComputeTree) compute(mut value TreeModel, range IndexRange, _window &Window) []u64 {
	value.ranges << range
	return value.indents[int(range.start)..int(range.end)].clone()
}

struct RenderTree {}

fn (callback &RenderTree) render(mut value TreeModel, params RenderIndentGuideParams, _window &Window) []RenderedIndentGuide {
	value.render_dimensions << Point{params.indent_size, params.item_height}
	mut rendered := []RenderedIndentGuide{}
	for index, layout in params.indent_guides {
		rendered << RenderedIndentGuide{
			layout:    layout
			bounds:    Bounds{Point{2 + f32(index), 3}, Size{4, 5}}
			hitbox:    if index == 0 { ?Bounds(Bounds{Point{6, 7}, Size{8, 9}}) } else { none }
			is_active: index == 0
		}
	}
	return rendered
}

fn colors() IndentGuideColors {
	return panel(&ThemeColors{
		panel_indent_guide:        Hsla{ l: 0.1 }
		panel_indent_guide_hover:  Hsla{ l: 0.2 }
		panel_indent_guide_active: Hsla{ l: 0.3 }
	})
}

fn test_layout_algorithm_order_offsets_empty_and_trailing_rows() {
	assert compute_indent_guides(&[]u64{}, 3, false).len == 0
	assert compute_indent_guides(&[u64(4)], 3, true).len == 0
	assert compute_indent_guides(&[u64(0), 1, 2, 2, 1, 0], 0, false) == [
		IndentGuideLayout{ offset: IndexPoint{1, 2}, length: 2 },
		IndentGuideLayout{ offset: IndexPoint{0, 1}, length: 4 },
	]
	assert compute_indent_guides(&[u64(2), 2, 2, 1, 1], 4, false) == [
		IndentGuideLayout{ offset: IndexPoint{1, 4}, length: 3 },
		IndentGuideLayout{ offset: IndexPoint{0, 4}, length: 5 },
	]
	assert compute_indent_guides(&[u64(1), 2, 3, 2, 1], 0, false) == [
		IndentGuideLayout{ offset: IndexPoint{2, 2}, length: 1 },
		IndentGuideLayout{ offset: IndexPoint{1, 1}, length: 3 },
		IndentGuideLayout{ offset: IndexPoint{0, 0}, length: 5 },
	]
	assert compute_indent_guides(&[u64(1), 2, 1], 8, true) == [
		IndentGuideLayout{ offset: IndexPoint{0, 8}, length: 2, continues_offscreen: true },
		IndentGuideLayout{ offset: IndexPoint{1, 9}, length: 1 },
	]
	for last in [u64(0), 1, 2] {
		guides := compute_indent_guides(&[u64(0), 1, last], 0, true)
		assert guides == [IndentGuideLayout{
			offset:              IndexPoint{0, 1}
			length:              1
			continues_offscreen: last > 0
		}]
	}
}

fn test_default_geometry_layout_and_static_paint() {
	log := arc.new(EventLog{})
	record := arc.new(WindowRecord{ log: log.clone() })
	window := new_window(RecordingWindow{record.clone()})
	guides := indent_guides(12, colors()).with_left_offset(list_item_indent_guide_left_offset)
	element := guides.render_from_layout([
		IndentGuideLayout{ offset: IndexPoint{2, 3}, length: 4 },
	], Bounds{Point{100, 200}, Size{400, 500}}, 20, &window)
	rendered := element.guides()
	assert element.id() == none && element.source_location() == none
	assert (*rendered)[0].bounds == Bounds{Point{139, 260}, Size{1, 80}}
	assert (*rendered)[0].hitbox == none && !(*rendered)[0].is_active
	assert element.request_layout(&window) == 55
	prepaint := element.prepaint(&window)
	assert !prepaint.interactive && prepaint.hitbox_count() == 0
	element.paint(&prepaint, &window)
	assert log.get().values == ['layout', 'current_view', 'snap', 'paint']
	assert record.get().painted[0].bounds == Bounds{Point{139.25, 260.5}, Size{1, 80}}
	assert record.get().painted[0].color == colors().default
	assert !record.get().has_down && !record.get().has_movement
}

fn test_uniform_sticky_custom_geometry_and_entity_mutation() {
	window := new_window(MissingWindowServices{})
	model := new_entity(TreeModel{ indents: [u64(0), 1, 2, 2, 1] })
	guides := indent_guides(10, colors())
		.with_left_offset(999)
		.with_compute_indents_fn(model.clone(), ComputeTree{})
		.with_render_fn(model.clone(), RenderTree{})
	element := guides.compute_uniform(IndexRange{1, 3}, Bounds{Point{100, 200}, Size{}},
		Point{999, 999}, 20, 5, &window)
	rendered := element.guides()
	assert model.read().ranges == [IndexRange{1, 4}]
	assert model.read().render_dimensions == [Point{10, 20}]
	assert element.guides().len == 2
	assert (*rendered)[0].layout == IndentGuideLayout{ offset: IndexPoint{0, 1}, length: 2, continues_offscreen: true }
	assert (*rendered)[0].bounds == Bounds{Point{102, 203}, Size{4, 5}}
	assert (*rendered)[0].hitbox == ?Bounds(Bounds{Point{106, 207}, Size{8, 9}})
	assert (*rendered)[0].is_active
	assert (*rendered)[1].bounds.origin == Point{103, 203}
	assert (*rendered)[1].hitbox == none
	last := guides.compute_uniform(IndexRange{3, 5}, Bounds{}, Point{}, 20, 5, &window)
	assert model.read().ranges[1] == IndexRange{3, 5}
	last_rendered := last.guides()
	assert !(*last_rendered)[0].layout.continues_offscreen
	sticky := guides.compute_sticky(&[u64(0), 1, 1], Bounds{}, Point{50, 50}, 15, &window)
	sticky_rendered := sticky.guides()
	assert (*sticky_rendered)[0].layout == IndentGuideLayout{ offset: IndexPoint{0, 1}, length: 2 }
	assert model.read().render_dimensions[2] == Point{10, 15}
}

fn install_interactive(window &Window, log &arc.Arc[EventLog]) arc.Weak[GuideStorage] {
	model := new_entity(TreeModel{})
	guides := indent_guides(10, colors())
		.with_render_fn(model, RenderTree{})
		.on_click(ClickRecorder{log.clone()})
	element := guides.render_from_layout([
		IndentGuideLayout{ offset: IndexPoint{0, 5}, length: 2 },
		IndentGuideLayout{ offset: IndexPoint{1, 6}, length: 1 },
	], Bounds{Point{100, 200}, Size{}}, 20, window)
	prepaint := element.prepaint(window)
	assert prepaint.hitbox_count() == 2
	element.paint(&prepaint, window)
	return element.storage.downgrade()
}

fn test_interactive_registration_paint_click_and_hover_order() {
	log := arc.new(EventLog{})
	record := arc.new(WindowRecord{ log: log.clone(), hovered: [u64(2)] })
	window := new_window(RecordingWindow{record.clone()})
	retained_guides := install_interactive(&window, &log)
	assert record.get().inserted == [Bounds{Point{106, 207}, Size{8, 9}},
		Bounds{Point{103, 203}, Size{4, 5}}]
	assert log.get().values == ['insert:1', 'insert:2', 'current_view', 'register_down', 'cursor:1',
		'hover:1', 'snap', 'paint', 'cursor:2', 'hover:2', 'snap', 'paint', 'register_move']
	assert record.get().painted[0].color == colors().active
	assert record.get().painted[1].color == colors().hover
	if mut held := retained_guides.upgrade() {
		assert held.strong_count() == 2
		held.drop()
	} else {
		assert false
	}
	clear_events(&log)
	record.get().down.dispatch(MouseDownEvent{ button: .left }, .capture, &window)
	record.get().down.dispatch(MouseDownEvent{ button: .right }, .bubble, &window)
	assert log.get().values.len == 0
	record.get().down.dispatch(MouseDownEvent{ button: .left }, .bubble, &window)
	assert log.get().values == ['hover:1', 'hover:2', 'click:1:6:1', 'stop', 'prevent']
	clear_events(&log)
	record.get().movement.dispatch(MouseMoveEvent{}, .capture, &window)
	assert log.get().values == ['hover:1', 'hover:2']
	mut state := unsafe { &WindowRecord(record.get()) }
	state.hovered = [u64(1), 2]
	clear_events(&log)
	record.get().movement.dispatch(MouseMoveEvent{}, .capture, &window)
	assert log.get().values == ['hover:1', 'notify:71']
	clear_events(&log)
	record.get().down.dispatch(MouseDownEvent{ button: .left }, .bubble, &window)
	assert log.get().values == ['hover:1', 'click:0:5:2', 'stop', 'prevent']
	state.hovered = []u64{}
	clear_events(&log)
	record.get().movement.dispatch(MouseMoveEvent{}, .bubble, &window)
	assert log.get().values == ['hover:1', 'hover:2']
	clear_events(&log)
	record.get().movement.dispatch(MouseMoveEvent{}, .capture, &window)
	assert log.get().values == ['hover:1', 'hover:2', 'notify:71']
	clear_events(&log)
	record.get().down.dispatch(MouseDownEvent{ button: .left }, .bubble, &window)
	assert log.get().values == ['hover:1', 'hover:2']
}

fn registered_owners_after_scope(log &arc.Arc[EventLog]) arc.Weak[GuideStorage] {
	record := arc.new(WindowRecord{ log: log.clone() })
	window := new_window(RecordingWindow{record.clone()})
	return install_interactive(&window, log)
}

fn callback_entity_after_scope() arc.Weak[TreeModel] {
	model := new_entity(TreeModel{ indents: [u64(0), 1] })
	weak := model.state.downgrade()
	guides := indent_guides(10, colors()).with_compute_indents_fn(model, ComputeTree{})
	window := new_window(MissingWindowServices{})
	element := guides.compute_uniform(IndexRange{0, 2}, Bounds{}, Point{}, 10, 2, &window)
	assert element.guides().len == 1
	return weak
}

fn test_callback_and_registered_handler_owners_release() {
	log := arc.new(EventLog{})
	released := registered_owners_after_scope(&log)
	assert released.upgrade() == none
	assert log.strong_count() == 1
	model := callback_entity_after_scope()
	assert model.upgrade() == none
}

fn test_hover_none_transition_and_overlapping_hitboxes() {
	log := arc.new(EventLog{})
	record := arc.new(WindowRecord{ log: log.clone() })
	window := new_window(RecordingWindow{record.clone()})
	install_interactive(&window, &log)
	clear_events(&log)
	record.get().movement.dispatch(MouseMoveEvent{}, .capture, &window)
	assert log.get().values == ['hover:1', 'hover:2']
	mut state := unsafe { &WindowRecord(record.get()) }
	state.hovered = [u64(1), 2]
	clear_events(&log)
	record.get().movement.dispatch(MouseMoveEvent{}, .capture, &window)
	assert log.get().values == ['hover:1', 'notify:71']
	// A repaint records the last hovered hitbox, whereas event lookup uses the first.
	state.inserted.clear()
	install_interactive(&window, &log)
	clear_events(&log)
	record.get().movement.dispatch(MouseMoveEvent{}, .capture, &window)
	assert log.get().values == ['hover:1', 'notify:71']
}
