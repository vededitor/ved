// vtest vflags: -ownership
module windowshadowexample

struct TestWindow {
mut:
	decorations Decorations = Decorations{kind: .client}
	inset f32
	size Size = Size{width: 100, height: 100}
	position Point
	hitbox Bounds
	cursors []Cursor
	resizes []ResizeEdge
	moves int
	menus []Point
	refreshes int
	stops int
}
fn (mut host TestWindow) window_decorations() !Decorations { return host.decorations }
fn (mut host TestWindow) set_client_inset(inset f32) ! { host.inset = inset }
fn (mut host TestWindow) window_size() !Size { return host.size }
fn (mut host TestWindow) mouse_position() !Point { return host.position }
fn (mut host TestWindow) insert_normal_hitbox(bounds Bounds) !u64 { host.hitbox = bounds; return 42 }
fn (mut host TestWindow) set_cursor_style(cursor Cursor, hitbox u64) ! { assert hitbox == 42; host.cursors << cursor }
fn (mut host TestWindow) start_window_resize(edge ResizeEdge) ! { host.resizes << edge }
fn (mut host TestWindow) start_window_move() ! { host.moves++ }
fn (mut host TestWindow) show_window_menu(position Point) ! { host.menus << position }
fn (mut host TestWindow) refresh() ! { host.refreshes++ }
fn (mut host TestWindow) stop_propagation() { host.stops++ }
fn test_strict_resize_edges_and_small_window_precedence() {
	size := Size{width: 100, height: 100}
	positions := [Point{x: 1, y: 1}, Point{x: 99, y: 1}, Point{x: 50, y: 1}, Point{x: 1, y: 99}, Point{x: 99, y: 99}, Point{x: 50, y: 99}, Point{x: 1, y: 50}, Point{x: 99, y: 50}]
	edges := [ResizeEdge.top_left, .top_right, .top, .bottom_left, .bottom_right, .bottom, .left, .right]
	for index, position in positions { assert resize_edge(position, 10, size) == ?ResizeEdge(edges[index]) }
	assert resize_edge(Point{x: 10, y: 10}, 10, size) == none
	assert resize_edge(Point{x: 90, y: 90}, 10, size) == none
	assert resize_edge(Point{x: 50, y: 50}, 10, size) == none
	assert resize_edge(Point{x: 9, y: 9}, 10, Size{width: 5, height: 5}) == ?ResizeEdge(.top_left)
}
fn test_tiling_controls_all_padding_borders_corners_and_shadow() {
	for bits in 0 .. 16 {
		tiling := Tiling{top: bits & 1 != 0, right: bits & 2 != 0, bottom: bits & 4 != 0, left: bits & 8 != 0}
		view := render_decorations(Decorations{kind: .client, tiling: tiling})
		assert view.root.children[0].hitbox_canvas
		content := &view.root.children[1]
		for index, tiled in [tiling.top, tiling.right, tiling.bottom, tiling.left] {
			assert view.root.style.padding[index] == if tiled { f32(0) } else { f32(10) }
			assert content.style.borders[index] == if tiled { f32(0) } else { f32(1) }
		}
		assert content.style.top_left_radius == if tiling.top || tiling.left { f32(0) } else { f32(10) }
		assert content.style.top_right_radius == if tiling.top || tiling.right { f32(0) } else { f32(10) }
		assert content.shadows.len == if bits == 0 { 1 } else { 0 }
		assert content.children[0].children[0].children[0].text == 'this is the custom titlebar'
		assert content.children[0].children[0].style.shadow_preset == .large
	}
	server := render_decorations(Decorations{kind: .server})
	assert server.root.children.len == 1 && !server.root.refresh_on_move
	assert server.root.style.padding == [f32(0), 0, 0, 0]!
	assert server.root.children[0].shadows.len == 0
	assert server.root.children[0].children[0].children[0].children[0].text == ''
}
fn test_canvas_cursors_mouse_actions_and_propagation() {
	mut host := TestWindow{position: Point{x: 1, y: 1}}
	view := WindowShadow{}.render(mut host) or { panic(err) }
	assert host.inset == 10
	hitbox := view.prepaint_resize_canvas(mut host) or { panic(err) }
	assert hitbox.value == ?u64(42) && host.hitbox.origin == Point{} && host.hitbox.size == host.size
	view.paint_resize_canvas(42, mut host) or { panic(err) }
	assert host.cursors == [Cursor.resize_up_left_down_right]
	host.position = Point{x: 50, y: 50}
	view.paint_resize_canvas(42, mut host) or { panic(err) }
	assert host.cursors.len == 1
	view.mouse_move(.backdrop, mut host) or { panic(err) }
	view.mouse_move(.content, mut host) or { panic(err) }
	view.mouse_down(.backdrop, .left, Point{x: 99, y: 50}, mut host) or { panic(err) }
	view.mouse_down(.backdrop, .left, Point{x: 50, y: 50}, mut host) or { panic(err) }
	view.mouse_down(.titlebar, .left, Point{}, mut host) or { panic(err) }
	view.mouse_down(.backdrop, .right, Point{}, mut host) or { panic(err) }
	view.click(.titlebar, true, Point{x: 15, y: 25}, mut host) or { panic(err) }
	view.click(.titlebar, false, Point{}, mut host) or { panic(err) }
	assert host.refreshes == 1 && host.stops == 1 && host.moves == 2
	assert host.resizes == [ResizeEdge.right] && host.menus == [Point{x: 15, y: 25}]
	AppearanceObserver{}.changed(mut host) or { panic(err) }
	assert host.refreshes == 2
	server := render_decorations(Decorations{kind: .server})
	assert (server.prepaint_resize_canvas(mut host) or { panic(err) }).value == none
	server.mouse_down(.titlebar, .left, Point{}, mut host) or { panic(err) }
	assert host.moves == 2
}
struct TestLaunch {
mut:
	fonts bool = true
	opens int
	observes int
	options WindowOptions
}
fn (mut context TestLaunch) load_fonts() !bool { return context.fonts }
fn (mut context TestLaunch) open_window(options WindowOptions, factory WindowFactory) !u64 {
	context.opens++
	context.options = options
	_ = factory.create(7, mut context)!
	return 7
}
fn (mut context TestLaunch) observe_appearance_detached(window_id u64, _ AppearanceObserver) ! { assert window_id == 7; context.observes++ }
struct TestApplication { mut: events []string tasks []StartupTask }
fn (mut host TestApplication) run_application(task StartupTask) ! { host.events << 'run'; host.tasks << task }
fn (mut host TestApplication) web_init() ! { host.events << 'web' }
fn test_font_gate_startup_observation_and_web_entrypoint() {
	mut application := TestApplication{}
	start(mut application) or { panic(err) }
	assert application.events == ['web', 'run']
	mut context := TestLaunch{}
	assert (application.tasks[0].run(mut context) or { panic(err) }).value == ?u64(7)
	assert context.opens == 1 && context.observes == 1
	assert context.options.centered && context.options.opaque_background && context.options.client_decorations
	assert context.options.size == Size{width: 600, height: 600}
	context.fonts = false
	assert (StartupTask{}.run(mut context) or { panic(err) }).value == none
	assert context.opens == 1
	main_example(mut application) or { panic(err) }
	assert application.events == ['web', 'run', 'run']
}
