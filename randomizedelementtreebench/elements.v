// SPDX-License-Identifier: GPL-3.0-or-later
module randomizedelementtreebench

pub enum ElementKind {
	div
	text
	entity
	uniform_list
}

pub struct Style implements IClone {
pub:
	flex              bool
	flex_col          bool
	flex_wrap         bool
	flex_one          bool
	shrink_zero       bool
	size_full         bool
	height_full       bool
	min_height_zero   bool
	min_width_zero    bool
	width             ?f32
	height            ?f32
	background        ?u32
	text_color        ?u32
	text_size         ?f32
	font_family       string
	overflow_hidden   bool
	overflow_y_scroll bool
}

// Typed GPUI element values preserve layout/paint inputs and own every native
// entity/scroll reference captured by a render result. No pixel work is mocked
// inside this module; the Host consumes this description in the native layer.
pub struct Element implements IClone, Drop {
pub mut:
	kind       ElementKind
	id         string
	integer_id ?u64
	text       string
	style      Style
	children   []Element
	owners     []Native
	row_count  int
}

@[markused]
pub fn (mut value Element) drop() {
	for value.children.len > 0 {
		mut child := value.children.pop()
		child.drop()
	}
	value.children = []Element{}
	for value.owners.len > 0 {
		mut owner := value.owners.pop()
		owner.drop()
	}
	value.owners = []Native{}
	value.id = ''
	value.text = ''
	value.style = Style{}
}

fn text_element(value string) Element { return Element{ kind: .text, text: value } }

fn entity_element(value &Native) Element {
	return Element{ kind: .entity, owners: [value.clone()] }
}

pub fn (element &Element) virtual_rows(first int, end int) []Element {
	assert element.kind == .uniform_list && first >= 0 && first <= end && end <= element.row_count
	mut result := []Element{}
	for index in first .. end { result << scroll_row(index) }
	return result
}

pub struct TextPanel implements Copy {
pub:
	index int
pub mut:
	value u32
}

pub fn (panel &TextPanel) render() Element {
	mut children := []Element{}
	for label in 0 .. 64 {
		children << Element{ style: Style{ shrink_zero: true, height: f32(16) }, children: [text_element('Metric ${label:02}: ${panel.value:06}')] }
	}
	return Element{ id: 'text-panel', integer_id: u64(panel.index), style: Style{ flex: true, flex_col: true, width: f32(220), height: f32(192), background: u32(0x181818), overflow_hidden: true }, children: children }
}

struct TextPanelEntity implements Drop {
mut:
	native Native @[required]
	value  TextPanel
}

@[markused]
fn (mut panel TextPanelEntity) drop() { panel.native.drop() }

pub struct TextPanelRoot implements Drop {
pub mut:
	font_family string
mut:
	native Native @[required]
	panels []TextPanelEntity
}

pub fn new_text_panel_root(count int, family string, cx &Context) TextPanelRoot {
	assert count >= 0
	mut panels := []TextPanelEntity{}
	for index in 0 .. count {
		owner := cx.new_entity(.text_panel)
		value := TextPanel{ index: index }
		cx.host().publish_entity(owner.id(), value.render())
		panels << TextPanelEntity{ native: owner, value: value }
	}
	return TextPanelRoot{ native: cx.new_entity(.text_root), panels: panels, font_family: family.clone() }
}

pub fn (root &TextPanelRoot) panel_count() int { return root.panels.len }

pub fn (root &TextPanelRoot) panel_value(index int) u32 { return root.panels[index].value.value }

pub fn (root &TextPanelRoot) render() Element {
	mut children := [text_element('0123456789')]
	for index in 0 .. root.panels.len { children << entity_element(&root.panels[index].native) }
	return Element{ id: 'text-panels', style: Style{ flex: true, flex_wrap: true, font_family: root.font_family.clone(), text_size: f32(12), text_color: u32(0xffffff) }, children: children }
}

fn (mut root TextPanelRoot) update_two(cx &Context) {
	for index in [0, root.panels.len / 2] {
		if index < root.panels.len {
			root.panels[index].value.value = (root.panels[index].value.value + 1) % 1000000
			cx.host().publish_entity(root.panels[index].native.id(), root.panels[index].value.render())
			cx.host().notify(root.panels[index].native.id())
		}
	}
}

@[markused]
pub fn (mut root TextPanelRoot) drop() {
	for root.panels.len > 0 {
		mut panel := root.panels.pop()
		panel.drop()
	}
	root.panels = []TextPanelEntity{}
	root.native.drop()
	root.font_family = ''
}

pub enum Churn {
	replace
	remount
	id
	text
}

pub fn (workload Churn) str() string {
	return match workload {
		.replace { 'replace-8-of-96' }
		.remount { 'remount-48-of-96' }
		.id { 'id-and-anonymous-count' }
		.text { 'text-96' }
	}
}

pub struct ChurnPanel implements Copy {
pub:
	index    int
	workload Churn
pub mut:
	frame u64
}

pub fn (panel &ChurnPanel) render() Element {
	id := if panel.workload == .id { panel.frame * 96 + u64(panel.index) } else { u64(panel.index) }
	labels := if panel.workload == .id { 56 + int(panel.frame % 10) } else { 64 }
	value := if panel.workload == .id { u64(0) } else { panel.frame % 1000000 }
	mut children := []Element{}
	for label in 0 .. labels {
		children << Element{ style: Style{ shrink_zero: true, height: f32(16) }, children: [text_element('Metric ${label:02}: ${value:06}')] }
	}
	return Element{ id: 'churn-panel', integer_id: id, style: Style{ flex: true, flex_col: true, width: f32(220), height: f32(192), background: u32(0x181818), overflow_hidden: true }, children: children }
}

struct ChurnPanelEntity implements Drop {
mut:
	native Native @[required]
	value  ChurnPanel
}

@[markused]
fn (mut panel ChurnPanelEntity) drop() { panel.native.drop() }

pub struct ChurnRoot implements Drop {
pub:
	workload Churn
pub mut:
	frame u64
mut:
	native      Native @[required]
	panels      []ChurnPanelEntity
	font_family string
}

pub fn new_churn_root(workload Churn, cx &Context) ChurnRoot {
	mut panels := []ChurnPanelEntity{}
	for index in 0 .. 96 {
		owner := cx.new_entity(.churn_panel)
		value := ChurnPanel{ index: index, workload: workload }
		cx.host().publish_entity(owner.id(), value.render())
		panels << ChurnPanelEntity{ native: owner, value: value }
	}
	return ChurnRoot{ native: cx.new_entity(.churn_root), panels: panels, workload: workload, font_family: installed_font(cx.host().build_features()) }
}

pub fn (root &ChurnRoot) visible_panels() int {
	return if root.workload == .remount && root.frame % 2 == 1 { 48 } else { 96 }
}

pub fn (mut root ChurnRoot) advance(cx &Context) {
	root.frame++
	match root.workload {
		.replace {
			for offset in 0 .. 8 {
				index := int(((root.frame - 1) * 8 + u64(offset)) % 96)
				owner := cx.new_entity(.churn_panel)
				value := ChurnPanel{ index: index, frame: root.frame, workload: root.workload }
				cx.host().publish_entity(owner.id(), value.render())
				if index < root.panels.len {
					root.panels[index].drop()
					root.panels[index] = ChurnPanelEntity{ native: owner, value: value }
				} else {
					drop_owned(owner)
				}
			}
		}
		.id, .text {
			for index in 0 .. root.panels.len {
				root.panels[index].value.frame = root.frame
				cx.host().publish_entity(root.panels[index].native.id(), root.panels[index].value.render())
				cx.host().notify(root.panels[index].native.id())
			}
		}
		.remount {}
	}
	cx.host().publish_entity(root.native.id(), root.render())
	cx.host().notify(root.native.id())
}

pub fn (root &ChurnRoot) render() Element {
	mut children := [text_element('0123456789')]
	for index in 0 .. root.visible_panels() {
		children << entity_element(&root.panels[index].native)
	}
	return Element{ id: 'churn-root', style: Style{ flex: true, flex_wrap: true, font_family: root.font_family.clone(), text_size: f32(12), text_color: u32(0xffffff) }, children: children }
}

@[markused]
pub fn (mut root ChurnRoot) drop() {
	for root.panels.len > 0 {
		mut panel := root.panels.pop()
		panel.drop()
	}
	root.panels = []ChurnPanelEntity{}
	root.native.drop()
	root.font_family = ''
}
