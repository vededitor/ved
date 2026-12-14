// vtest vflags: -ownership
module inspectorrenderbench

fn test_cases() {
	grid := closed_inspector_inputs(.grid, true)
	assert grid.len == 12
	assert grid[0].fmt() == '100-nodes-0-cycles'
	assert grid[1].fmt() == '100-nodes-2-cycles'
	assert grid[2].fmt() == '100-nodes-0-cycles-other-window'
	assert grid[11].fmt() == '10000-nodes-2-cycles-other-window'
	assert grid[0].group() == 'closed_inspector_grid'
	assert closed_inspector_inputs(.grid, false).len == 3
	rows := closed_inspector_inputs(.panel, false)
	assert rows.len == 2
	assert rows[1].fmt() == '500-rows-0-cycles'
	assert rows[1].group() == 'closed_inspector_panel'
	assert closed_inspector_inputs(.panel, true).len == 8
}

struct Scene {
mut:
	depth int
	rows int
	nodes int
	selected int = -1
	labels int
	dots int
	background u32
}

fn (mut scene Scene) begin(div &Div) {
	match div.id {
		'bare-grid' {
			assert scene.depth == 0 && div.column && div.flex
			assert div.width == 600 && div.height == 600
		}
		'panel' {
			assert div.width == 320 && div.height == 1200
			assert div.background == 0x1b1f24
		}
		'row' {
			assert scene.depth == 1 && div.index == scene.rows
			assert div.no_shrink && div.flex
			scene.rows++
			if div.pointer {
				assert div.height == 24 && div.noop_click && div.rounded_sm
				assert div.hover == 0x2a3038 && div.active == 0x343c46
				if div.background == 0x1f4f82 { scene.selected = div.index }
			} else {
				assert div.height == 6
			}
		}
		'node' {
			assert scene.depth == 2 && div.index == scene.nodes % 100
			assert div.width == 6 && div.height == 6 && div.radius == 2
			assert div.border_width == 1 && div.border_color == 0x8899aa
			assert div.pointer == (div.index % 2 == 0)
			scene.background = div.background
			scene.nodes++
		}
		else {
			if div.size_4 {
				assert div.background == if scene.dots % 3 == 0 { u32(0x6aa1ff) } else { u32(0x8fbf6a) }
				scene.dots++
			} else if div.flex_1 {
				assert div.overflow_hidden && div.text_size == 'sm' && div.color == 0xd0d4da
			} else {
				assert div.text_size == 'xs' && div.color == 0x8a919c
			}
		}
	}
	scene.depth++
}

fn (mut scene Scene) text(value &string) {
	assert scene.depth == 3
	index := scene.labels / 2
	if scene.labels % 2 == 0 {
		assert *value == 'crates/module_${index % 17}/src/file_${index}.rs'
	} else {
		assert *value == ((index * 7) % 100).str()
	}
	scene.labels++
}

fn (mut scene Scene) end() { scene.depth-- }

struct Host {
mut:
	windows int
	active int
	picking [2]bool
	idles int
	refreshes int
	updates int
	inactive bool
	broken_toggle bool
}

fn (mut h Host) add_empty_window() int {
	h.active = h.windows
	h.windows++
	return h.active
}

fn (mut h Host) replace_root(window int, view &View) {
	assert window == 0
	mut scene := Scene{}
	view.render(mut scene)
	assert scene.depth == 0
	if view.workload == .grid {
		assert scene.background == 0x445566 && scene.nodes == 10000 && scene.rows == 100
	} else {
		assert scene.rows == 50 && scene.selected == 0 && scene.labels == 100 && scene.dots == 50
	}
}

fn (mut h Host) run_until_idle() { h.idles++ }
fn (mut h Host) toggle_inspector(window int) {
	if !h.broken_toggle { h.picking[window] = !h.picking[window] }
}
fn (mut h Host) refresh(window int) {
	assert window == 0
	h.refreshes++
}
fn (mut h Host) is_inspector_picking(window int) bool { return h.picking[window] }
fn (mut h Host) activate_window(window int) { h.active = window }
fn (mut h Host) is_window_active(window int) bool { return !h.inactive && h.active == window }
fn (mut h Host) batches(_ int) int { return 7 }
fn (mut h Host) notify() { h.updates++ }

fn (mut h Host) bench_renderer(window int, mut view View) {
	assert h.active == window && !h.picking[window]
	assert h.picking[1] == (h.windows == 2)
	view.frame(mut h)
	mut scene := Scene{}
	view.render(mut scene)
	assert scene.depth == 0
	if view.workload == .grid {
		assert scene.background == 0x334455
	} else {
		assert scene.selected == 1
		for _ in 1 .. 50 { view.frame(mut h) }
		assert view.panel_view.selected_row == 0
	}
}

fn test_other_window_and_cycles() ! {
	mut h := Host{}
	bare_grid(ClosedInspectorInput{10000, .grid, 2, true}, true, mut h)!
	assert h.windows == 2 && h.active == 0 && h.picking[1]
	assert h.idles == 8 && h.refreshes == 5 && h.updates == 1
}

fn test_panel_without_inspector() ! {
	mut h := Host{}
	panel(ClosedInspectorInput{50, .panel, 0, false}, false, mut h)!
	assert h.windows == 1 && h.idles == 3 && h.refreshes == 1 && h.updates == 50
}

fn test_setup_failures_prevent_measurement() {
	input := ClosedInspectorInput{50, .panel, 0, true}
	mut h := Host{inactive: true}
	panel(input, true, mut h) or {
		assert err.msg().contains('active')
		assert h.updates == 0
		mut broken := Host{broken_toggle: true}
		panel(input, true, mut broken) or {
			assert err.msg().contains('open')
			assert broken.updates == 0
			return
		}
	}
	assert false
}
