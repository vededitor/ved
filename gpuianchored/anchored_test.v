module gpuianchored

struct TestWindow {
mut:
	children []int
	offsets []Point
	current Point
	requests int
}
fn (mut window TestWindow) request_layout(style Style, children &[]int, mut app App) int {
	assert style.absolute && style.flex
	window.children = children.clone()
	window.requests++
	return 100
}
fn (mut window TestWindow) layout_bounds(id int) Bounds {
	return Bounds{Point{f64(id), 0}, Size{10, 10}}
}
fn (mut window TestWindow) viewport_size() Size { return Size{100, 100} }
fn (mut window TestWindow) client_inset() ?f64 { return none }
fn (mut window TestWindow) element_offset() Point { return window.current }
fn (mut window TestWindow) set_element_offset(value Point) {
	window.current = value
	window.offsets << value
}
struct TestChild { id int }
fn (mut child TestChild) request_layout(mut window Window, mut app App) int { return child.id }
fn (mut child TestChild) prepaint(mut window Window, mut app App) { window.set_element_offset(window.element_offset()) }
fn (mut child TestChild) paint(mut window Window, mut app App) { window.set_element_offset(window.element_offset()) }

fn test_switch_anchor_and_snap_margins() {
	child := Bounds{size: Size{20, 30}}
	element := position(anchored(), Point{95, 95})
	fit := element.fitted_bounds(child, Bounds{}, Size{100, 100}, 0)
	assert fit.origin == Point{75, 65}
	snapped := snap_to_window_with_margin(position(anchored(), Point{95, 95}), Edges{top: 3, right: 5, bottom: 7, left: 11})
	assert snapped.fitted_bounds(child, Bounds{}, Size{100, 100}, 2).origin == Point{73, 61}
	assert snapped.fitted_bounds(Bounds{size: Size{200, 200}}, Bounds{}, Size{100, 100}, 2).origin == Point{13, 5}
}

fn test_attached_flip_and_local_coordinates() {
	target := Bounds{Point{80, 20}, Size{10, 10}}
	element := offset(attach(anchored(), target, .top_right), Point{2, 0})
	fit := element.fitted_bounds(Bounds{size: Size{20, 10}}, Bounds{}, Size{100, 100}, 0)
	assert fit.origin == Point{58, 20}
	local := position_mode(position(anchored(), Point{5, 6}), .local)
	assert local.fitted_bounds(Bounds{size: Size{10, 10}}, Bounds{origin: Point{20, 30}}, Size{100, 100}, 0).origin == Point{25, 36}
	assert side_along(.top_center, .horizontal) == 0
	assert side_along(.right_center, .vertical) == 0
	assert side_along(.bottom_left, .horizontal) == -1
	assert side_along(.bottom_left, .vertical) == 1
}

fn test_layout_children_union_offset_rounding_and_restore() {
	mut element := position(anchored(), Point{80.6, 70.3})
	element.extend([Child(TestChild{1}), Child(TestChild{11})])
	mut window := TestWindow{current: Point{2, 3}}
	mut app := App{}
	layout, state := element.request_layout(mut window, mut app)
	assert layout == 100
	assert state.child_layout_ids == [1, 11]
	assert window.children == [1, 11]
	element.prepaint(Bounds{origin: Point{10, 20}}, &state, mut window, mut app)
	assert window.offsets == [Point{53, 53}, Point{53, 53}, Point{53, 53}, Point{2, 3}]
	element.paint(mut window, mut app)
	assert window.offsets.len == 6
	assert window.current == Point{2, 3}
	assert element.id() == none
	assert element.source_location() == none
	mut empty := anchored()
	empty_state := AnchoredState{}
	empty.prepaint(Bounds{}, &empty_state, mut window, mut app)
	assert window.offsets.len == 6
}
