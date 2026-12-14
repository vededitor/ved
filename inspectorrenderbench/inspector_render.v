// SPDX-License-Identifier: GPL-3.0-or-later
module inspectorrenderbench

import os

const column_count = 100
const node_size = f32(6)
const row_height = f32(24)
const panel_width = f32(320)

pub enum Workload {
	grid
	panel
}

pub struct ClosedInspectorInput implements Copy {
pub:
	scale int
	workload Workload
	open_close_cycles int
	other_window_inspected bool
}

pub fn (input ClosedInspectorInput) fmt() string {
	unit := if input.workload == .grid { 'nodes' } else { 'rows' }
	suffix := if input.other_window_inspected { '-other-window' } else { '' }
	return '${input.scale}-${unit}-${input.open_close_cycles}-cycles${suffix}'
}

pub fn closed_inspector_inputs(workload Workload, inspector bool) []ClosedInspectorInput {
	scales := if workload == .grid { [100, 1000, 10000] } else { [50, 500] }
	mut inputs := []ClosedInspectorInput{}
	for scale in scales {
		for other in [false, true] {
			for cycles in [0, 2] {
				if !inspector && (other || cycles != 0) { continue }
				inputs << ClosedInspectorInput{scale, workload, cycles, other}
			}
		}
	}
	return inputs
}

pub struct Config {
pub:
	fps int = 120
	sample_size int = 30
	warm_up_seconds int = 1
	measurement_seconds int = 5
	plots bool
	input_name string = 'case'
}

pub fn (input ClosedInspectorInput) group() string {
	return if input.workload == .grid { 'closed_inspector_grid' } else { 'closed_inspector_panel' }
}

// Each begin creates a div. IDs are scoped to the parent. Text is borrowed
// only for the duration of the call so the panel can reuse its labels.
pub struct Div {
pub:
	id string
	index int = -1
	width f32
	height f32
	flex bool
	column bool
	no_shrink bool
	background u32
	border_width int
	border_color u32
	radius f32
	pointer bool
	center bool
	gap_2 bool
	px_2 bool
	rounded_sm bool
	hover u32
	active u32
	noop_click bool
	size_4 bool
	flex_1 bool
	overflow_hidden bool
	text_size string
	color u32
}

pub interface Renderer {
mut:
	begin(div &Div)
	text(value &string)
	end()
}

pub struct BareGrid implements Copy {
pub mut:
	node_count int
	alternate bool
}

pub fn (grid BareGrid) render(mut renderer Renderer) {
	background := if grid.alternate { u32(0x334455) } else { u32(0x445566) }
	side := column_count * node_size
	renderer.begin(&Div{id: 'bare-grid', flex: true, column: true, width: side, height: side})
	for row in 0 .. grid.node_count / column_count {
		renderer.begin(&Div{id: 'row', index: row, flex: true, height: node_size, no_shrink: true})
		for col in 0 .. column_count {
			renderer.begin(&Div{id: 'node', index: col, width: node_size, height: node_size,
				no_shrink: true, background: background, border_width: 1, border_color: 0x8899aa,
				radius: 2, pointer: col % 2 == 0})
			renderer.end()
		}
		renderer.end()
	}
	renderer.end()
}

pub struct Panel implements Owned {
pub:
	labels []string
	counts []string
pub mut:
	selected_row int
}

pub fn new_panel(row_count int) Panel {
	mut labels := []string{cap: row_count}
	mut counts := []string{cap: row_count}
	for index in 0 .. row_count {
		labels << 'crates/module_${index % 17}/src/file_${index}.rs'
		counts << ((index * 7) % 100).str()
	}
	return Panel{labels: labels, counts: counts}
}

pub fn (panel &Panel) render(mut renderer Renderer) {
	renderer.begin(&Div{id: 'panel', flex: true, column: true, width: panel_width,
		height: row_height * panel.labels.len, background: 0x1b1f24})
	for index, label in panel.labels {
		renderer.begin(&Div{id: 'row', index: index, flex: true, center: true, gap_2: true,
			px_2: true, height: row_height, no_shrink: true, rounded_sm: true, pointer: true,
			hover: 0x2a3038, active: 0x343c46, noop_click: true,
			background: if index == panel.selected_row { u32(0x1f4f82) } else { u32(0) }})
		renderer.begin(&Div{size_4: true, no_shrink: true, rounded_sm: true,
			background: if index % 3 == 0 { u32(0x6aa1ff) } else { u32(0x8fbf6a) }})
		renderer.end()
		renderer.begin(&Div{flex_1: true, overflow_hidden: true, text_size: 'sm', color: 0xd0d4da})
		renderer.text(&label)
		renderer.end()
		renderer.begin(&Div{text_size: 'xs', color: 0x8a919c})
		renderer.text(&panel.counts[index])
		renderer.end()
		renderer.end()
	}
	renderer.end()
}

// The host owns both windows until the case ends. It drives timed updates
// through View.frame and presents the resulting scene on notification.
pub interface BenchHost {
mut:
	add_empty_window() int
	replace_root(window int, view &View)
	run_until_idle()
	toggle_inspector(window int)
	refresh(window int)
	is_inspector_picking(window int) bool
	activate_window(window int)
	is_window_active(window int) bool
	bench_renderer(window int, mut view View)
	batches(window int) int
}

pub struct View implements Owned {
pub:
	workload Workload
pub mut:
	grid BareGrid
	panel_view Panel
}

pub fn (view &View) render(mut renderer Renderer) {
	match view.workload {
		.grid { view.grid.render(mut renderer) }
		.panel { view.panel_view.render(mut renderer) }
	}
}

pub interface Context {
mut:
	notify()
}

pub fn (mut view View) frame(mut cx Context) {
	match view.workload {
		.grid { view.grid.alternate = !view.grid.alternate }
		.panel { view.panel_view.selected_row = (view.panel_view.selected_row + 1) % view.panel_view.labels.len }
	}
	cx.notify()
}

pub fn bare_grid(input ClosedInspectorInput, inspector bool, mut cx BenchHost) ! {
	if input.workload != .grid { return error('expected grid input') }
	measure_closed_inspector(input, inspector, mut cx)!
}

pub fn panel(input ClosedInspectorInput, inspector bool, mut cx BenchHost) ! {
	if input.workload != .panel { return error('expected panel input') }
	measure_closed_inspector(input, inspector, mut cx)!
}

fn measure_closed_inspector(input ClosedInspectorInput, inspector bool, mut cx BenchHost) ! {
	if input.scale <= 0 || input.open_close_cycles < 0 { return error('invalid inspector input') }
	if !inspector && (input.open_close_cycles != 0 || input.other_window_inspected) {
		return error('inspector feature required')
	}
	window := cx.add_empty_window()
	mut view := View{workload: input.workload, grid: BareGrid{node_count: input.scale},
		panel_view: new_panel(if input.workload == .panel { input.scale } else { 0 })}
	cx.replace_root(window, &view)
	cx.run_until_idle()
	if inspector {
		for _ in 0 .. input.open_close_cycles * 2 {
			cx.toggle_inspector(window)
			cx.refresh(window)
			cx.run_until_idle()
		}
		if cx.is_inspector_picking(window) { return error('the measured window must be closed to inspection') }
		if input.other_window_inspected {
			other := cx.add_empty_window()
			cx.toggle_inspector(other)
			if !cx.is_inspector_picking(other) { return error('the other inspector must be open') }
		}
		cx.activate_window(window)
		cx.run_until_idle()
		if !cx.is_window_active(window) { return error('the measured window must be active') }
	}
	cx.run_until_idle()
	cx.refresh(window)
	cx.run_until_idle()
	cx.bench_renderer(window, mut view)
	if os.getenv('GPUI_BENCH_SCENE_STATS') == '1' {
		eprintln('scene stats inspector/${input.fmt()}: batches=${cx.batches(window)}')
	}
}

pub interface Registry {
mut:
	register(group string, name string, config Config, input ClosedInspectorInput, inspector bool)
}

pub fn benches(inspector bool, mut registry Registry) ! {
	$if !prod {
		return error('use a production build for inspector benchmarks')
	}
	for workload in [Workload.grid, .panel] {
		for input in closed_inspector_inputs(workload, inspector) {
			registry.register(input.group(), input.fmt(), Config{}, input, inspector)
		}
	}
}
