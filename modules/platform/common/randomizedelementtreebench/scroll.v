// SPDX-License-Identifier: GPL-3.0-or-later
module randomizedelementtreebench

pub enum ScrollWorkload {
	text
	virtual
	nested
}

pub fn (workload ScrollWorkload) str() string {
	return match workload {
		.text { 'editor-like-text' }
		.virtual { 'uniform-list' }
		.nested { 'pane-with-static-siblings' }
	}
}

pub struct ScrollPane implements Drop {
pub:
	workload ScrollWorkload
pub mut:
	distance  f32 = 600
	direction f32 = 1
mut:
	native      Native @[required]
	handle      Native @[required]
	list_handle Native @[required]
	font_family string
}

pub fn new_scroll_pane(workload ScrollWorkload, cx &Context) ScrollPane {
	list := own_native(&cx.runtime, .uniform_list_handle, cx.host().new_uniform_list_handle())
	handle := if workload == .virtual {
		own_native(&cx.runtime, .scroll_handle, cx.host().base_scroll_handle(list.id()))
	} else {
		own_native(&cx.runtime, .scroll_handle, cx.host().new_scroll_handle())
	}
	return ScrollPane{ native: cx.new_entity(.scroll_pane), workload: workload, handle: handle, list_handle: list, font_family: installed_font(cx.host().build_features()) }
}

pub fn (mut pane ScrollPane) advance(cx &Context) {
	// Reverse before either boundary: every measured frame changes the viewport,
	// even in long Criterion calibration runs.
	if pane.distance >= 6000 {
		pane.direction = -1
	} else if pane.distance <= 600 {
		pane.direction = 1
	}
	pane.distance += pane.direction * 12
	cx.host().set_scroll_offset(pane.handle.id(), Point{ x: 0, y: -pane.distance })
	cx.host().notify(pane.native.id())
}

pub fn scroll_row(index int) Element {
	return Element{
		style:    Style{ flex: true, height: f32(22), shrink_zero: true }
		children: [
			Element{ style: Style{ width: f32(64), text_color: u32(0x858585) }, children: [text_element('${index:5}')] },
			Element{ style: Style{ text_color: u32(0xc586c0) }, children: [text_element('let ')] },
			Element{ style: Style{ text_color: u32(0x9cdcfe) }, children: [text_element('line_${index}')] },
			Element{ style: Style{ text_color: u32(0xd4d4d4) }, children: [text_element(' = document.visible_lines(viewport);')] },
		]
	}
}

pub fn (pane &ScrollPane) render() Element {
	if pane.workload == .virtual {
		return Element{ style: Style{ size_full: true, font_family: pane.font_family.clone(), text_size: f32(14), background: u32(0x202020) }, children: [Element{ kind: .uniform_list, id: 'scroll-rows', row_count: 5000, style: Style{ size_full: true }, owners: [pane.list_handle.clone()] }] }
	}
	mut children := []Element{}
	for index in 0 .. 1000 { children << scroll_row(index) }
	return Element{ id: 'scroll-text', style: Style{ size_full: true, font_family: pane.font_family.clone(), text_size: f32(14), background: u32(0x202020), overflow_y_scroll: true }, owners: [pane.handle.clone()], children: children }
}

@[markused]
pub fn (mut pane ScrollPane) drop() {
	pane.native.drop()
	pane.handle.drop()
	pane.list_handle.drop()
	pane.font_family = ''
}

pub struct ScrollStaticPanel implements Copy {
pub:
	status bool
}

pub fn (panel ScrollStaticPanel) render() Element {
	mut children := []Element{}
	for index in 0 .. (if panel.status { 1 } else { 40 }) {
		children << Element{ style: Style{ height: f32(22) }, children: [text_element('${if panel.status {
			'Status'
		} else {
			'File'
		}} ${index}')] }
	}
	return Element{ style: Style{ size_full: true, background: u32(0x303030), text_color: u32(0xcccccc) }, children: children }
}

pub struct ScrollRoot implements Drop {
pub:
	nested bool
mut:
	native  Native @[required]
	pane    Native @[required]
	sidebar Native @[required]
	status  Native @[required]
}

pub fn new_scroll_root(pane &ScrollPane, cx &Context) ScrollRoot {
	sidebar := cx.new_entity(.scroll_static)
	status := cx.new_entity(.scroll_static)
	cx.host().publish_entity(sidebar.id(), ScrollStaticPanel{ status: false }.render())
	cx.host().publish_entity(status.id(), ScrollStaticPanel{ status: true }.render())
	return ScrollRoot{ native: cx.new_entity(.scroll_root), pane: pane.native.clone(), sidebar: sidebar, status: status, nested: pane.workload == .nested }
}

pub fn (root &ScrollRoot) render() Element {
	mut middle := []Element{}
	if root.nested {
		middle << Element{ style: Style{ width: f32(220), height_full: true }, children: [entity_element(&root.sidebar)] }
	}
	middle << Element{ style: Style{ flex_one: true, min_width_zero: true, height_full: true, overflow_hidden: true }, children: [entity_element(&root.pane)] }
	mut children := [Element{ style: Style{ flex: true, flex_one: true, min_height_zero: true }, children: middle }]
	if root.nested {
		children << Element{ style: Style{ height: f32(28) }, children: [entity_element(&root.status)] }
	}
	return Element{ style: Style{ size_full: true, flex: true, flex_col: true }, children: children }
}

@[markused]
pub fn (mut root ScrollRoot) drop() {
	root.native.drop()
	root.pane.drop()
	root.sidebar.drop()
	root.status.drop()
}

pub fn scroll_workloads(cx &Context) []ScrollWorkload {
	return if text_shaping_available(cx) {
		[ScrollWorkload.text, .virtual, .nested]
	} else {
		[]ScrollWorkload{}
	}
}

pub fn scroll(workload ScrollWorkload, mut cx Context) {
	mut window := cx.new_window()
	defer { window.drop() }
	mut pane := new_scroll_pane(workload, &cx)
	defer { pane.drop() }
	cx.host().publish_entity(pane.native.id(), pane.render())
	mut root := new_scroll_root(&pane, &cx)
	defer { root.drop() }
	cx.host().mount(window.id(), root.native.id(), root.render())
	cx.host().run_until_idle()
	for _ in 0 .. 8 {
		pane.advance(&cx)
		cx.host().run_until_idle()
	}
	mut measurement := renderer_measurement(&cx, &window, &pane.native)
	for cx.host().renderer_next(measurement.value.id()) {
		pane.advance(&cx)
		cx.host().renderer_frame_done(measurement.value.id())
	}
	measurement.drop()
	cx.host().remove_window(window.id()) or { panic(err) }
}
