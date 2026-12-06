// SPDX-License-Identifier: GPL-3.0-or-later
module panegroup

import sync.arc
import math

struct UiFixture {
mut:
	created        []u64
	released       map[u64]int
	participants   []Participant
	remote_id      ?u64
	settings       Settings
	focused        bool = true
	hovered        bool = true
	fades          []f32
	joined         []u64
	prompts        []string
	requested      []LayoutStyle
	drag_ids       []u64
	drag_states    []arc.Arc[DragState]
	hitboxes       []Bounds
	sizes          []Size
	origins        []Point
	painted        []ElementKind
	quads          []Quad
	window_cursors []Cursor
	hitbox_cursors []Cursor
	down           []MouseDownHandler
	moves          []MouseMoveHandler
	up             []MouseUpHandler
	serializations int
	stops          int
	refreshes      int
	fail_serialize bool
	errors         []string
	next_hitbox    u64 = 1000
}

__global pane_ui_fixture = UiFixture{}

struct UiHost {}

struct UiSerializationError implements Drop {
mut:
	owner arc.Arc[Native] @[required]
}

fn (_ &UiSerializationError) msg() string { return 'save failed' }

fn (_ &UiSerializationError) code() int { return 0 }

@[markused]
fn (mut failure UiSerializationError) drop() { failure.owner.drop() }

fn ui_release(_ NativeKind, id u64) { pane_ui_fixture.released[id]++ }

fn ui_native(id u64, kind NativeKind) arc.Arc[Native] {
	assert id !in pane_ui_fixture.created
	pane_ui_fixture.created << id
	return own_native(id, kind, ui_release)
}

fn ui_reset() {
	pane_ui_fixture.created = []u64{}
	pane_ui_fixture.released = map[u64]int{}
	pane_ui_fixture.participants = []Participant{}
	pane_ui_fixture.remote_id = none
	pane_ui_fixture.settings = Settings{}
	pane_ui_fixture.focused = true
	pane_ui_fixture.hovered = true
	pane_ui_fixture.fades = []f32{}
	pane_ui_fixture.joined = []u64{}
	pane_ui_fixture.prompts = []string{}
	pane_ui_fixture.requested = []LayoutStyle{}
	pane_ui_fixture.drag_ids = []u64{}
	pane_ui_fixture.drag_states = []arc.Arc[DragState]{}
	pane_ui_fixture.hitboxes = []Bounds{}
	pane_ui_fixture.sizes = []Size{}
	pane_ui_fixture.origins = []Point{}
	pane_ui_fixture.painted = []ElementKind{}
	pane_ui_fixture.quads = []Quad{}
	pane_ui_fixture.window_cursors = []Cursor{}
	pane_ui_fixture.hitbox_cursors = []Cursor{}
	pane_ui_fixture.down = []MouseDownHandler{}
	pane_ui_fixture.moves = []MouseMoveHandler{}
	pane_ui_fixture.up = []MouseUpHandler{}
	pane_ui_fixture.serializations = 0
	pane_ui_fixture.stops = 0
	pane_ui_fixture.refreshes = 0
	pane_ui_fixture.fail_serialize = false
	pane_ui_fixture.errors = []string{}
	pane_ui_fixture.next_hitbox = 1000
}

fn ui_clear_handlers() {
	pane_ui_fixture.down = []MouseDownHandler{}
	pane_ui_fixture.moves = []MouseMoveHandler{}
	pane_ui_fixture.up = []MouseUpHandler{}
}

fn ui_finish() {
	ui_clear_handlers()
	pane_ui_fixture.drag_states = []arc.Arc[DragState]{}
	pane_ui_fixture.participants = []Participant{}
	mut missing := []u64{}
	for id in pane_ui_fixture.created { if pane_ui_fixture.released[id] != 1 { missing << id } }
	assert missing.len == 0, 'native pane/UI owners not released exactly once: ${missing}'
}

fn (_ UiHost) cursor_position(_ &arc.Arc[Native]) ?Point { return none }

fn (_ UiHost) has_focus(_ &arc.Arc[Native]) bool { return pane_ui_fixture.focused }

fn (_ UiHost) settings() Settings { return pane_ui_fixture.settings }

fn (_ UiHost) theme() Theme {
	return Theme{ background: Color{ h: 1 }, border: Color{ h: 2 }, editor_background: Color{ h: 3 }, border_selected: Color{ h: 4 }, pane_group_border: Color{ h: 5 } }
}

fn (_ UiHost) project_remote_id(_ &arc.Arc[Native]) ?u64 { return pane_ui_fixture.remote_id }

fn (_ UiHost) participant(_ &arc.Arc[Native], peer u64) []Participant {
	assert peer == 77
	return pane_ui_fixture.participants.clone()
}

fn (_ UiHost) participant_color(index int) Color {
	assert index == 4
	return Color{ h: 42 }
}

fn (_ UiHost) agent_color() Color { return Color{ h: 21 } }

fn (_ UiHost) fade_color(color Color, amount f32) Color {
	pane_ui_fixture.fades << amount
	return Color{ h: color.h, s: color.s, l: color.l, a: color.a * (1 - amount) }
}

fn (_ UiHost) join_project(project u64, user u64, app_state arc.Arc[Native], prompt string) {
	pane_ui_fixture.joined << [project, user, app_state.get().id]
	pane_ui_fixture.prompts << prompt
	mut captured := app_state
	captured.drop()
}

fn (_ UiHost) request_layout(style LayoutStyle) u64 {
	pane_ui_fixture.requested << style
	return 55
}

fn (_ UiHost) drag_state(id u64) arc.Arc[DragState] {
	for i, value in pane_ui_fixture.drag_ids {
		if value == id { return pane_ui_fixture.drag_states[i].clone() }
	}
	state := new_drag_state()
	pane_ui_fixture.drag_ids << id
	pane_ui_fixture.drag_states << state.clone()
	return state
}

fn (_ UiHost) insert_hitbox(bounds Bounds, block_mouse bool) arc.Arc[Native] {
	assert block_mouse
	pane_ui_fixture.hitboxes << bounds
	id := pane_ui_fixture.next_hitbox
	pane_ui_fixture.next_hitbox++
	return ui_native(id, .hitbox)
}

fn (_ UiHost) layout_as_root(_ &Element, size Size) { pane_ui_fixture.sizes << size }

fn (_ UiHost) prepaint_at(_ &Element, origin Point) { pane_ui_fixture.origins << origin }

fn (_ UiHost) paint_element(element &Element) { pane_ui_fixture.painted << element.kind }

fn (_ UiHost) paint_quad(quad Quad) { pane_ui_fixture.quads << quad }

fn (_ UiHost) set_window_cursor(cursor Cursor) { pane_ui_fixture.window_cursors << cursor }

fn (_ UiHost) set_hitbox_cursor(cursor Cursor, _ &arc.Arc[Native]) {
	pane_ui_fixture.hitbox_cursors << cursor
}

fn (_ UiHost) hitbox_hovered(_ &arc.Arc[Native]) bool { return pane_ui_fixture.hovered }

fn (_ UiHost) on_mouse_down(handler MouseDownHandler) { pane_ui_fixture.down << handler }

fn (_ UiHost) on_mouse_move(handler MouseMoveHandler) { pane_ui_fixture.moves << handler }

fn (_ UiHost) on_mouse_up(handler MouseUpHandler) { pane_ui_fixture.up << handler }

fn (_ UiHost) serialize_workspace(_ &arc.Arc[Native]) ! {
	if pane_ui_fixture.fail_serialize {
		return UiSerializationError{ owner: ui_native(81, .workspace) }
	}
	pane_ui_fixture.serializations++
}

fn (_ UiHost) stop_propagation() { pane_ui_fixture.stops++ }

fn (_ UiHost) refresh() { pane_ui_fixture.refreshes++ }

fn (_ UiHost) log_error(message &string) { pane_ui_fixture.errors << message.clone() }

fn close_enough(left f32, right f32) bool { return math.abs(left - right) < 0.00001 }

fn flex_alive(weak &arc.Weak[Flexes]) bool {
	mut owner := weak.upgrade() or { return false }
	owner.drop()
	return true
}

fn drag_alive(weak &arc.Weak[DragState]) bool {
	mut owner := weak.upgrade() or { return false }
	owner.drop()
	return true
}

fn test_active_decorator_borrows_and_render_retains_panes() {
	ui_reset()
	active_case()
	ui_finish()
}

fn active_case() {
	api := Host(UiHost{})
	mut pane := ui_native(1, .pane)
	workspace := ui_native(2, .workspace)
	weak_workspace := workspace.downgrade()
	mut group := new(pane.clone())
	mut decorator := new_active_decorator(&pane, &weak_workspace).into_decorator()
	mut empty := decorator.decorate(&pane, &api)
	assert empty.border == none && empty.status_box.len == 0
	empty.drop()
	no_panes := []arc.Weak[Native]{}
	mut rendered := group.render(&no_panes, &no_panes, &decorator, &api)
	weak := pane.downgrade()
	group.drop()
	pane.drop()
	assert rendered.children[0].children[0].owners[0].get().id == 1
	assert pane_ui_fixture.released[1] == 0
	rendered.drop()
	assert pane_ui_fixture.released[1] == 0
	decorator.drop()
	assert weak.upgrade() == none && pane_ui_fixture.released[1] == 1
}

fn test_peer_decoration_status_and_join_capture_lifetime() {
	ui_reset()
	peer_case()
	ui_finish()
}

fn peer_case() {
	api := Host(UiHost{})
	pane := ui_native(10, .pane)
	project := ui_native(11, .project)
	workspace := ui_native(12, .workspace)
	weak_workspace := workspace.downgrade()
	mut app := ui_native(13, .app_state)
	call := [ui_native(14, .active_call)]
	followers := [FollowerState{ leader: CollaboratorId{ kind: .peer, peer_id: 77 }, center_pane: pane.clone(), active_view: u64(8), shared_views: [u64(7)] }]
	pane_ui_fixture.participants = [Participant{ username: 'alice', legacy_id: 9, index: 4, location: .shared_project, project_id: 50 }]
	pane_ui_fixture.remote_id = u64(50)
	mut other := LeaderDecoration{}
	{
		context := new_pane_render_context(&project, &followers, &call, &pane, &app, &weak_workspace)
		mut same_project := context.decorate(&pane, &api)
		assert same_project.status_box[0].label == 'alice is in an unshared pane'
		assert close_enough((same_project.border or { panic('border') }).a, 0.7)
		same_project.drop()
		pane_ui_fixture.remote_id = u64(51)
		other = context.decorate(&pane, &api)
	}
	assert other.status_box[0].label == 'Follow alice to their active project'
	assert other.status_box[0].joins.len == 1
	weak_app := app.downgrade()
	app.drop()
	assert pane_ui_fixture.released[13] == 0
	other.status_box[0].joins[0].activate(&api)
	assert pane_ui_fixture.joined == [u64(50), 9, 13] && pane_ui_fixture.prompts == ['Failed to join project']
	other.drop()
	assert weak_app.upgrade() == none
}

fn test_agent_and_missing_peer_decoration() {
	ui_reset()
	decoration_case()
	ui_finish()
}

fn decoration_case() {
	api := Host(UiHost{})
	pane := ui_native(20, .pane)
	project := ui_native(21, .project)
	workspace := ui_native(22, .workspace)
	weak_workspace := workspace.downgrade()
	app := ui_native(23, .app_state)
	call := []arc.Arc[Native]{}
	followers := [FollowerState{ leader: CollaboratorId{ kind: .agent }, center_pane: pane.clone(), dock_panes: [pane.clone()] }]
	context := new_pane_render_context(&project, &followers, &call, &pane, &app, &weak_workspace)
	mut decorated := context.decorate(&pane, &api)
	assert decorated.status_box.len == 0 && (decorated.border or { panic('border') }).h == 21
	assert pane_ui_fixture.fades == [f32(0.75)]
	decorated.drop()
	decorator := context.as_decorator()
	mut group := new(pane.clone())
	no_panes := []arc.Weak[Native]{}
	mut rendered := group.render(&no_panes, &no_panes, &decorator, &api)
	{
		outline := &rendered.children[0].children[1]
		assert outline.kind == .border && outline.color == none
		assert (outline.border_color or { panic('follower outline') }).h == 21
	}
	rendered.drop()
	group.drop()
	peer_followers := [FollowerState{ leader: CollaboratorId{ kind: .peer, peer_id: 77 }, center_pane: pane.clone() }]
	peer_context := new_pane_render_context(&project, &peer_followers, &call, &pane, &app, &weak_workspace)
	mut missing := peer_context.decorate(&pane, &api)
	assert missing.border == none && missing.status_box.len == 0
	missing.drop()
}

fn test_zoom_maximized_and_expired_weak_rendering() {
	ui_reset()
	maximize_case()
	ui_finish()
}

fn maximize_case() {
	api := Host(UiHost{})
	first := ui_native(30, .pane)
	second := ui_native(31, .pane)
	workspace := ui_native(32, .workspace)
	weak_workspace := workspace.downgrade()
	decorator := new_active_decorator(&first, &weak_workspace).into_decorator()
	mut group := with_root(axis_member(new_axis(.horizontal, [
		pane_member(first.clone()),
		pane_member(second.clone()),
	])))
	no_panes := []arc.Weak[Native]{}
	zoomed_panes := [first.downgrade()]
	maximized_panes := [second.downgrade()]
	mut rendered := group.root().render(0, &no_panes, &no_panes, &decorator, &api)
	assert rendered.contains_active_pane && rendered.decorated_pane_ix == ?int(0)
	assert rendered.elements[0].axes[0].basis == 1
	rendered.drop()
	mut zoomed := group.root().render(0, &zoomed_panes, &no_panes, &decorator, &api)
	assert zoomed.elements[0].axes[0].children[0].kind == .empty && zoomed.contains_active_pane
	zoomed.drop()
	mut maximized := group.root().render(0, &no_panes, &maximized_panes, &decorator, &api)
	assert maximized.elements[0].styles.contains('p-2') && !maximized.contains_active_pane
	assert (maximized.elements[0].children[0].border_color or { panic('border') }).h == 2
	maximized.drop()
	mut dead := ui_native(33, .pane)
	weak_dead := dead.downgrade()
	dead.drop()
	expired_panes := [weak_dead.clone()]
	mut expired_axis := group.root().render(0, &no_panes, &expired_panes, &decorator, &api)
	assert expired_axis.elements[0].kind == .axis
	expired_axis.drop()
	mut leaf := pane_member(first.clone())
	mut expired_leaf := leaf.render(0, &no_panes, &expired_panes, &decorator, &api)
	assert expired_leaf.elements[0].kind == .empty
	expired_leaf.drop()
	leaf.drop()
	group.drop()
}

fn ui_axis(workspace &arc.Arc[Native], count int) PaneAxisElement {
	mut element := pane_axis(.horizontal, 17, new_flexes([]f32{len: count, init: 1.0}), new_boxes(count), workspace.downgrade())
	for i in 0 .. count {
		element.extend([Element{ kind: .pane, owners: [ui_native(u64(100 + i), .pane)] }])
	}
	return element
}

fn test_layout_rounding_boxes_hitboxes_and_consumed_children() {
	ui_reset()
	layout_case()
	ui_finish()
}

fn layout_case() {
	api := Host(UiHost{})
	workspace := ui_native(40, .workspace)
	mut element := ui_axis(&workspace, 3)
	assert element.id() == ?int(17) && element.source_location() == none
	assert element.request_layout(&api) == 55
	assert pane_ui_fixture.requested[0].basis_relative == 0 && pane_ui_fixture.requested[0].grow == 1
	mut layout := element.prepaint(u64(17), Bounds{ origin: Point{ x: 5, y: 7 }, size: Size{ width: 101.5, height: 202.5 } }, &api)
	assert element.children.len == 0 && layout.children.len == 3
	assert pane_ui_fixture.sizes == [Size{ width: 34, height: 203 }, Size{ width: 34, height: 203 },
		Size{ width: 34, height: 203 }]
	assert pane_ui_fixture.origins == [Point{ x: 5, y: 7 }, Point{ x: 39, y: 7 }, Point{ x: 73, y: 7 }]
	assert pane_ui_fixture.hitboxes.len == 2
	assert pane_ui_fixture.hitboxes[0].origin.x == 37 && pane_ui_fixture.hitboxes[0].size.width == 4
	assert layout.children[0].handles[0].divider_bounds.origin.x == 39
	assert layout.children[0].handles[0].divider_bounds.size.width == 1
	assert element.bounding_boxes.get().snapshot()[2].value.origin.x == 73
	layout.drop()
	element.drop()
}

fn test_overlay_leaf_masks_active_border_and_cursors() {
	ui_reset()
	overlay_case()
	ui_finish()
}

fn overlay_case() {
	api := Host(UiHost{})
	workspace := ui_native(50, .workspace)
	mut element := ui_axis(&workspace, 3)
	element.with_is_leaf_pane_mask([true, false, true])
	element.with_active_pane(1)
	pane_ui_fixture.settings = Settings{ inactive_opacity: f32(0.5), border_size: f32(2) }
	bounds := Bounds{ size: Size{ width: 600, height: 300 } }
	mut layout := element.prepaint(u64(17), bounds, &api)
	layout.dragged_handle.get().set(0)
	element.paint(bounds, &layout, &api)
	assert pane_ui_fixture.painted.len == 3 && pane_ui_fixture.quads.len == 4
	assert pane_ui_fixture.quads[0].bounds.origin.x == 1 && pane_ui_fixture.quads[0].bounds.size.width == 199
	assert pane_ui_fixture.window_cursors == [Cursor.resize_column] && pane_ui_fixture.hitbox_cursors == [Cursor.resize_column]
	assert pane_ui_fixture.down.len == 2 && pane_ui_fixture.moves.len == 2 && pane_ui_fixture.up.len == 1
	pane_ui_fixture.quads = []Quad{}
	ui_clear_handlers()
	element.with_active_pane(0)
	element.paint(bounds, &layout, &api)
	assert pane_ui_fixture.quads[0].kind == .border && pane_ui_fixture.quads[0].border_width == 2
	assert pane_ui_fixture.quads[0].border.h == 4 && pane_ui_fixture.quads[0].background.a == 0
	layout.drop()
	element.drop()
}

fn test_event_captures_survive_frame_and_release_native_hitboxes() {
	ui_reset()
	callback_lifetime_case()
	ui_finish()
}

fn callback_lifetime_case() {
	api := Host(UiHost{})
	mut workspace := ui_native(60, .workspace)
	mut element := ui_axis(&workspace, 2)
	flex_weak := element.flexes.downgrade()
	bounds := Bounds{ size: Size{ width: 400, height: 300 } }
	mut layout := element.prepaint(u64(17), bounds, &api)
	drag_weak := layout.dragged_handle.downgrade()
	element.paint(bounds, &layout, &api)
	element.drop()
	layout.drop()
	pane_ui_fixture.drag_states = []arc.Arc[DragState]{}
	assert flex_alive(&flex_weak) && drag_alive(&drag_weak)
	assert pane_ui_fixture.released[1000] == 0
	workspace.drop()
	assert pane_ui_fixture.released[60] == 1
	pane_ui_fixture.down[0].dispatch(MouseDown{ bubble: true, click_count: 2 }, &api)
	assert pane_ui_fixture.serializations == 0 && pane_ui_fixture.errors.len == 1
	ui_clear_handlers()
	assert !flex_alive(&flex_weak) && !drag_alive(&drag_weak)
	assert pane_ui_fixture.released[1000] == 1
}

fn test_drag_click_phase_double_click_and_mouse_up() {
	ui_reset()
	mouse_case()
	ui_finish()
}

fn mouse_case() {
	api := Host(UiHost{})
	workspace := ui_native(70, .workspace)
	mut element := ui_axis(&workspace, 2)
	element.flexes.get().set([f32(1.25), 0.75])
	bounds := Bounds{ size: Size{ width: 400, height: 300 } }
	mut layout := element.prepaint(u64(17), bounds, &api)
	element.paint(bounds, &layout, &api)
	pane_ui_fixture.down[0].dispatch(MouseDown{ bubble: false, click_count: 2 }, &api)
	assert layout.dragged_handle.get().get() == none && pane_ui_fixture.stops == 0
	pane_ui_fixture.hovered = false
	pane_ui_fixture.down[0].dispatch(MouseDown{ bubble: true, click_count: 2 }, &api)
	assert pane_ui_fixture.stops == 0
	pane_ui_fixture.hovered = true
	pane_ui_fixture.down[0].dispatch(MouseDown{ bubble: true, click_count: 2 }, &api)
	assert layout.dragged_handle.get().get() == ?int(0)
	assert element.flexes.get().snapshot() == [f32(1), 1]
	assert pane_ui_fixture.serializations == 1 && pane_ui_fixture.refreshes == 1 && pane_ui_fixture.stops == 1
	pane_ui_fixture.moves[0].dispatch(MouseMove{ bubble: false, position: Point{ x: 250 } }, &api)
	assert element.flexes.get().snapshot() == [f32(1), 1]
	pane_ui_fixture.moves[0].dispatch(MouseMove{ bubble: true, position: Point{ x: 250 } }, &api)
	values := element.flexes.get().snapshot()
	assert close_enough(values[0], 1.125) && close_enough(values[1], 0.875)
	pane_ui_fixture.up[0].dispatch(MouseUp{ bubble: false })
	assert layout.dragged_handle.get().get() == ?int(0)
	pane_ui_fixture.up[0].dispatch(MouseUp{ bubble: true })
	assert layout.dragged_handle.get().get() == none
	layout.drop()
	element.drop()
}

fn test_drag_buckets_minimum_size_and_serialize_errors() {
	ui_reset()
	resize_case()
	ui_finish()
}

fn resize_case() {
	api := Host(UiHost{})
	workspace := ui_native(80, .workspace)
	flexes := new_flexes([f32(1), 1, 1])
	compute_resize(&flexes, Point{ x: 450 }, 0, .horizontal, Point{}, Size{ width: 600, height: 400 }, workspace.downgrade(), &api)
	values := flexes.get().snapshot()
	assert close_enough(values[0], 1.2) && close_enough(values[1], 1) && close_enough(values[2], 0.8)
	assert flex_values_in_bounds(&values)
	flexes.get().set([f32(1), 1, 1])
	compute_resize(&flexes, Point{ x: -20 }, 1, .horizontal, Point{ x: 200 }, Size{ width: 600, height: 400 }, workspace.downgrade(), &api)
	backward := flexes.get().snapshot()
	assert close_enough(backward[0], 0.8) && close_enough(backward[1], 1) && close_enough(backward[2], 1.2)
	before := pane_ui_fixture.serializations
	compute_resize(&flexes, Point{ x: 50 }, 0, .horizontal, Point{}, Size{ width: 100 }, workspace.downgrade(), &api)
	assert pane_ui_fixture.serializations == before
	pane_ui_fixture.fail_serialize = true
	compute_resize(&flexes, Point{ x: 200 }, 0, .horizontal, Point{}, Size{ width: 600 }, workspace.downgrade(), &api)
	assert pane_ui_fixture.errors == ['save failed']
	assert pane_ui_fixture.released[81] == 1
}

fn test_overlay_nan_negative_border_and_opacity_clamping() {
	ui_reset()
	opacity_case()
	ui_finish()
}

fn test_pointer_drag_uses_pixel_total_order_for_nan() {
	ui_reset()
	nan_drag_case()
	ui_finish()
}

fn nan_drag_case() {
	api := Host(UiHost{})
	workspace := ui_native(99, .workspace)
	flexes := new_flexes([f32(1), 1])
	compute_resize(&flexes, Point{ x: f32(math.nan()) }, 0, .horizontal, Point{},
		Size{ width: 400 }, workspace.downgrade(), &api)
	values := flexes.get().snapshot()
	assert math.is_nan(values[0]) && math.is_nan(values[1])
	assert pane_ui_fixture.serializations == 1
	assert pane_ui_fixture.stops == 1 && pane_ui_fixture.refreshes == 1
}

fn opacity_case() {
	api := Host(UiHost{})
	workspace := ui_native(90, .workspace)
	mut element := ui_axis(&workspace, 2)
	bounds := Bounds{ size: Size{ width: 400, height: 300 } }
	mut layout := element.prepaint(u64(17), bounds, &api)
	pane_ui_fixture.settings = Settings{ inactive_opacity: f32(math.nan()), border_size: f32(-1) }
	element.paint(bounds, &layout, &api)
	assert pane_ui_fixture.quads.len == 1 && pane_ui_fixture.fades.len == 0
	ui_clear_handlers()
	pane_ui_fixture.quads = []Quad{}
	pane_ui_fixture.settings = Settings{ inactive_opacity: f32(8) }
	element.paint(bounds, &layout, &api)
	assert pane_ui_fixture.quads.len == 3 && pane_ui_fixture.fades == [f32(1)]
	layout.drop()
	element.drop()
}

fn test_peer_external_unshared_and_shared_view_statuses() {
	ui_reset()
	peer_locations_case()
	ui_finish()
}

fn peer_locations_case() {
	api := Host(UiHost{})
	pane := ui_native(200, .pane)
	project := ui_native(201, .project)
	workspace := ui_native(202, .workspace)
	weak_workspace := workspace.downgrade()
	app := ui_native(203, .app_state)
	call := [ui_native(204, .active_call)]
	followers := [FollowerState{ leader: CollaboratorId{ kind: .peer, peer_id: 77 }, center_pane: pane.clone(), active_view: u64(8), shared_views: [u64(8)] }]
	context := new_pane_render_context(&project, &followers, &call, &pane, &app, &weak_workspace)
	pane_ui_fixture.remote_id = u64(50)
	pane_ui_fixture.participants = [Participant{ username: 'alice', legacy_id: 9, index: 4, location: .shared_project, project_id: 50 }]
	mut shared_view := context.decorate(&pane, &api)
	assert shared_view.status_box.len == 0 && shared_view.border != none
	shared_view.drop()
	pane_ui_fixture.participants = [Participant{ username: 'alice', index: 4, location: .unshared_project }]
	mut unshared := context.decorate(&pane, &api)
	assert unshared.status_box[0].label == 'alice is viewing an unshared Zed project'
	assert unshared.status_box[0].joins.len == 0
	unshared.drop()
	pane_ui_fixture.participants = [Participant{ username: 'alice', index: 4, location: .external }]
	mut external := context.decorate(&pane, &api)
	assert external.status_box[0].label == 'alice is viewing a window outside of Zed'
	external.drop()
	pane_ui_fixture.participants = []Participant{}
	mut missing := context.decorate(&pane, &api)
	assert missing.border == none && missing.status_box.len == 0
	missing.drop()
}
