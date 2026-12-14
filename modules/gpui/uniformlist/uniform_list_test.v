// vtest vflags: -ownership
module uniformlist

struct FixtureRenderer {
	width  f32 = 200
	height f32 = 10
	empty  bool
}

fn (renderer &FixtureRenderer) render_range(range IndexRange, mut _host Host) []Element {
	mut items := []Element{}
	if renderer.empty { return items }
	for i in range.start .. range.end {
		items << Element{ id: u64(i), payload: 'item ${i}', measured: Size{ width: renderer.width, height: renderer.height } }
	}
	return items
}

struct FixtureHost {
mut:
	painted []u64
	masks   int
	layouts []Size
}

fn (mut host FixtureHost) layout(mut element Element, width AvailableSpace, height AvailableSpace) Size {
	mut measured := element.measured
	if width.kind == .definite { measured = Size{ width: width.value, height: measured.height } }
	if height.kind == .definite { measured = Size{ width: measured.width, height: height.value } }
	element.measured = measured
	host.layouts << measured
	return measured
}

fn (mut host FixtureHost) prepaint_element(mut element Element, origin Point) {
	element.origin = origin
}

fn (mut host FixtureHost) paint_element(mut element Element) { host.painted << element.id }

fn (mut host FixtureHost) request_layout(_ &Style, _ Size, _ SizingBehavior) u64 { return 7 }

fn (mut host FixtureHost) prepaint_interactivity(_ Bounds, _ Size) ?u64 { return 8 }

fn (mut host FixtureHost) paint_interactivity(_ Bounds, _ ?u64) {}

fn (mut host FixtureHost) begin_mask(_ Bounds) { host.masks++ }

fn (mut host FixtureHost) end_mask() { host.masks-- }

struct FixtureDecoration {}

fn (_ &FixtureDecoration) compute(_ IndexRange, _ Bounds, _ Point, _ f32, _ int, mut _host Host) Element {
	return Element{ id: 999, payload: 'decoration' }
}

fn viewport() Bounds { return Bounds{ size: Size{ width: 100, height: 30 } } }

fn test_layout_measurement_and_infer_available_space() {
	mut host := FixtureHost{}
	list := uniform_list('list', 100, FixtureRenderer{})
	layout := list.request_layout(none, AvailableSpace{ kind: .definite, value: 150 }, AvailableSpace{ kind: .definite, value: 45 }, mut host)
	assert layout.size == Size{ width: 150, height: 45 }
	assert list.measure_item(90, mut host) == Size{ width: 90, height: 10 }
	assert layout.id == 7
}

fn test_virtualization_only_renders_visible_rows() {
	mut host := FixtureHost{}
	handle := new_scroll_handle()
	handle.set_offset(Point{ y: -15 })
	mut list := uniform_list('list', 100, FixtureRenderer{}).track_scroll(&handle)
	mut frame := UniformListFrameState{}
	list.prepaint(viewport(), mut frame, mut host)
	assert frame.items.map(it.id) == [u64(1), 2, 3, 4]
	assert frame.items[0].origin.y == -5
	assert frame.items[3].origin.y == 25
	assert host.masks == 0
	assert handle.is_scrollable()
}

fn test_strict_and_nonstrict_scroll_strategies() {
	mut host := FixtureHost{}
	handle := new_scroll_handle()
	mut list := uniform_list('list', 10, FixtureRenderer{}).track_scroll(&handle)
	handle.scroll_to_item(1, .top)
	mut frame := UniformListFrameState{}
	list.prepaint(viewport(), mut frame, mut host)
	assert handle.snapshot().offset.y == 0
	handle.scroll_to_item_strict(1, .top)
	mut second := UniformListFrameState{}
	list.prepaint(viewport(), mut second, mut host)
	assert handle.snapshot().offset.y == -10
	handle.scroll_to_item_strict(5, .center)
	mut third := UniformListFrameState{}
	list.prepaint(viewport(), mut third, mut host)
	assert handle.snapshot().offset.y == -40
	handle.scroll_to_item(9, .nearest)
	mut fourth := UniformListFrameState{}
	list.prepaint(viewport(), mut fourth, mut host)
	assert handle.snapshot().offset.y == -70
	assert handle.is_scrolled_to_end() or { false }
}

fn test_offset_top_and_center_and_bottom_match_source() {
	mut host := FixtureHost{}
	handle := new_scroll_handle()
	mut list := uniform_list('list', 20, FixtureRenderer{}).track_scroll(&handle)
	handle.scroll_to_item_strict_with_offset(8, .top, 2)
	mut one := UniformListFrameState{}
	list.prepaint(viewport(), mut one, mut host)
	assert handle.snapshot().offset.y == -60
	handle.scroll_to_item_strict_with_offset(8, .center, 1)
	mut two := UniformListFrameState{}
	list.prepaint(viewport(), mut two, mut host)
	assert handle.snapshot().offset.y == -65
	handle.scroll_to_item_strict_with_offset(8, .bottom, 2)
	mut three := UniformListFrameState{}
	list.prepaint(viewport(), mut three, mut host)
	assert handle.snapshot().offset.y == -60
}

fn test_flipped_rows_and_bottom_request() {
	mut host := FixtureHost{}
	handle := new_scroll_handle()
	mut list := uniform_list('list', 10, FixtureRenderer{}).track_scroll(&handle).y_flipped(true)
	mut frame := UniformListFrameState{}
	list.prepaint(viewport(), mut frame, mut host)
	assert handle.y_flipped()
	assert handle.snapshot().offset.y == -70
	assert frame.items.map(it.id) == [u64(2), 1, 0]
	handle.scroll_to_item_strict(9, .top)
	mut next := UniformListFrameState{}
	list.prepaint(viewport(), mut next, mut host)
	assert handle.snapshot().offset.y == 0
	assert next.items.map(it.id) == [u64(9), 8, 7]
}

fn test_horizontal_unconstrained_width_and_decoration_paint_order() {
	mut host := FixtureHost{}
	handle := new_scroll_handle()
	handle.set_offset(Point{ x: -25 })
	mut list := uniform_list('list', 10, FixtureRenderer{}).track_scroll(&handle).with_horizontal_sizing_behavior(.unconstrained).with_decoration(FixtureDecoration{})
	mut frame := UniformListFrameState{}
	hitbox := list.prepaint(viewport(), mut frame, mut host)
	assert frame.items[0].measured.width == 125
	assert frame.items[0].origin.x == -25
	assert frame.decorations.len == 1
	list.paint(viewport(), mut frame, hitbox, mut host)
	assert host.painted == [u64(0), 1, 2, 999]
}

fn test_empty_renderer_zero_items_and_shared_handle_clones() {
	mut host := FixtureHost{}
	handle := new_scroll_handle()
	other := handle.clone()
	assert handle.strong_count() == 2
	other.set_offset(Point{ y: -20 })
	assert handle.snapshot().offset.y == -20
	assert handle.is_scrolled_to_end() == none
	mut list := uniform_list('empty', 0, FixtureRenderer{})
	mut frame := UniformListFrameState{}
	assert list.measure_item(none, mut host) == Size{}
	list.prepaint(viewport(), mut frame, mut host)
	assert frame.items.len == 0
	missing := uniform_list('missing', 10, FixtureRenderer{ empty: true })
	assert missing.measure_item(none, mut host) == Size{}
}

fn test_initially_flipped_then_unflipped_preserves_visual_position() {
	mut host := FixtureHost{}
	handle := new_scroll_handle()
	mut list := uniform_list('list', 10, FixtureRenderer{}).track_scroll(&handle)
	mut frame := UniformListFrameState{}
	list.prepaint(viewport(), mut frame, mut host)
	handle.set_offset(Point{ y: -20 })
	flipped := list.y_flipped(true)
	assert handle.snapshot().offset.y == -50
	unflipped := flipped.y_flipped(false)
	assert handle.snapshot().offset.y == -20
	assert unflipped.id() or { '' } == 'list'
}

fn test_visible_range_preserves_f32_pixel_rounding_before_f64_conversion() {
	mut host := FixtureHost{}
	mut list := uniform_list('fractional', 10, FixtureRenderer{ height: f32(0.1) })
	mut frame := UniformListFrameState{}
	list.prepaint(Bounds{ size: Size{ width: 100, height: f32(0.3) } }, mut frame, mut host)
	// Upstream Pixels stores f32. Converted to f64, 0.3f32 / 0.1f32 is
	// slightly greater than three, so ceil includes the fourth boundary row.
	assert frame.items.len == 4
	assert frame.items[3].origin.y == f32(0.3)
}
