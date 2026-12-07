// SPDX-License-Identifier: GPL-3.0-or-later
module pickerrender

import sync.arc

pub enum ElementKind {
	div
	horizontal
	vertical
	canvas
	divider
	icon_button
	list_item
	label
	native_element
	rem_container
}

pub enum StyleKey {
	relative
	absolute
	elevation
	overflow_hidden
	height
	width
	min_height
	max_height
	max_width
	padding_x
	padding_y
	padding_all
	padding_left
	gap
	flex_grow
	flex_none
	flex_one
	width_full
	height_full
	size_full
	top
	left
	left_full
	right_full
	margin_left
	margin_right
	justify_end
	border_top
	border_left
	border_variant
	ui_rem_size
	occlude
	inset
	sparse
	disabled
	muted
	small_icon
	h_9
	px_2p5
	py_2
	p_2
	pl_0p5
	gap_1
	max_w_96
	max_w_48
	border_t_1
	border_l_1
	mr_1
	ml_1
}

pub enum Unit {
	scalar
	pixels
	rem
}

pub struct Style implements Copy {
pub:
	key   StyleKey
	value f32
	unit  Unit
}

pub interface ElementPayload {
	identity() u64
}

pub struct EmptyPayload {}

pub fn (payload &EmptyPayload) identity() u64 { return 0 }

pub struct ElementNode {
pub:
	kind ElementKind
pub mut:
	styles      []Style
	children    []Element
	id          string
	text        string
	key_context []string
	actions     []ActionHandler
	canvas      []BoundsCallback
	click       []ActionHandler
	tooltip     []TooltipSpec
	scrollbars  []ScrollbarSpec
	toggled     bool
	payload     ElementPayload = EmptyPayload{}
}

pub struct Element implements Owned, IClone, Drop {
mut:
	node arc.Arc[ElementNode]
}

pub fn element(kind ElementKind, styles []Style, children []Element) Element {
	return Element{ node: arc.new(ElementNode{ kind: kind, styles: styles, children: children }) }
}

pub fn native_element(id string, payload ElementPayload) Element {
	return Element{ node: arc.new(ElementNode{ kind: .native_element, id: id, payload: payload }) }
}

pub fn (value &Element) clone() Element { return Element{ node: value.node.clone() } }

pub fn (value &'a Element) read['a]() &'a ElementNode { return value.node.get() }

pub fn (mut value Element) drop() { value.node.drop() }

// These builders operate on a newly allocated, uniquely owned node.
fn (mut value Element) add_style(style Style) {
	assert value.node.strong_count() == 1
	mut node := unsafe { &ElementNode(value.node.get()) }
	node.styles << style
}

fn (mut value Element) add_styles(styles []Style) {
	assert value.node.strong_count() == 1
	mut node := unsafe { &ElementNode(value.node.get()) }
	node.styles << styles
}

fn (mut value Element) child(child Element) {
	assert value.node.strong_count() == 1
	mut node := unsafe { &ElementNode(value.node.get()) }
	node.children << child
}

fn (mut value Element) children(children []Element) {
	assert value.node.strong_count() == 1
	mut node := unsafe { &ElementNode(value.node.get()) }
	node.children << children
}

fn (mut value Element) id(id string) {
	mut node := unsafe { &ElementNode(value.node.get()) }
	node.id = id
}

fn (mut value Element) text(text string) {
	mut node := unsafe { &ElementNode(value.node.get()) }
	node.text = text
}

pub fn (value &Element) has_style(key StyleKey) bool {
	for style in value.node.get().styles { if style.key == key { return true } }
	return false
}

pub fn (value &Element) style(key StyleKey) ?Style {
	for style in value.node.get().styles { if style.key == key { return style } }
	return none
}
