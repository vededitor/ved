// Zed crates/ui/src/components/list/list.rs @ 1ee5d079e0c70319134f3579db345be210b808bb.
module uilist

import ui

pub struct TextMessage {
pub:
	text string
}
pub struct ElementMessage {
pub:
	element ui.Element
}

pub type EmptyMessage = TextMessage | ElementMessage

pub fn empty_from_string(s string) EmptyMessage {
	return TextMessage{text: s}
}

pub fn empty_from_str(s &string) EmptyMessage { return empty_from_string(s.clone()) }
pub fn empty_from_element(element ui.Element) EmptyMessage { return ElementMessage{element: element} }

pub struct List {
mut:
	// Message to display when the list is empty
	// Defaults to "No items"
	empty_message EmptyMessage = TextMessage{text: 'No items'}
	// Sibling ListHeader renders into a V UI Element before transfer here.
	header ?ui.Element
	toggle ?bool
	children []ui.Element
}

pub fn new() List { return List{} }
pub fn default_list() List { return new() }

pub fn (mut list List) empty_message(message EmptyMessage) { list.empty_message = message }
pub fn (mut list List) header(header ?ui.Element) { list.header = header }
pub fn (mut list List) toggle(toggle ?bool) { list.toggle = toggle }

pub fn (mut list List) extend(elements []ui.Element) {
	// Transfer each owner out of the incoming list. V arrays replace SmallVec.
	mut remaining := elements
	remaining.reverse_in_place()
	for remaining.len > 0 {
		list.children << remaining.pop()
	}
}

pub fn (mut list List) child(element ui.Element) { list.children << element }

pub struct Style {
pub:
	base04 f64 = 4
	muted u32
	item_height f64 = 24
}

fn positioned(element ui.Element, x f64, y f64, width f64) ui.Element {
	height := element.frame.height
	return ui.view('', ui.rect(x, y, width, height), ui.BoxStyle{transparent: true}, [element])
}

pub fn (list List) render(frame ui.Rect, style Style) ui.Element {
	mut children := []ui.Element{}
	mut y := style.base04
	if header := list.header {
		height := header.frame.height
		children << positioned(header, 0, y, frame.width)
		y += height
	}
	if list.children.len > 0 {
		mut remaining := list.children
		remaining.reverse_in_place()
		for remaining.len > 0 {
			item := remaining.pop()
			height := item.frame.height
			children << positioned(item, 0, y, frame.width)
			y += height
		}
	} else if (list.toggle or { true }) {
		message := list.empty_message
		match message {
			TextMessage {
				children << ui.label('', message.text, ui.rect(8, y, frame.width - 16, style.item_height),
					ui.TextStyle{color: style.muted})
				y += style.item_height
			}
			ElementMessage {
				height := message.element.frame.height
				children << positioned(message.element, 0, y, frame.width)
				y += height
			}
		}
	}
	return ui.view('', ui.rect(frame.x, frame.y, frame.width, y + style.base04),
		ui.BoxStyle{transparent: true}, children)
}

pub fn scope() string { return 'Layout' }
pub fn description() string {
	return 'A container component for displaying a collection of list items with optional header and empty state.'
}

fn example_item(id string, name string, width f64) ui.Element {
	return ui.label(id, name, ui.rect(0, 0, width, 24), ui.TextStyle{})
}

pub fn preview(frame ui.Rect, style Style) ui.Element {
	width := frame.width
	mut simple := new()
	simple.child(example_item('item1', 'Item 1', width))
	simple.child(example_item('item2', 'Item 2', width))
	simple.child(example_item('item3', 'Item 3', width))
	mut header := new()
	header.header(ui.label('', 'Section Header', ui.rect(0, 0, width, 24), ui.TextStyle{color: style.muted}))
	header.child(example_item('item1-with-header', 'Item 1', width))
	header.child(example_item('item2-with-header', 'Item 2', width))
	mut empty := new()
	empty.empty_message(empty_from_string('No items to display'))
	return ui.view('list-preview', frame, ui.BoxStyle{transparent: true}, [
		ui.label('', 'Basic Lists', ui.rect(0, 0, width, 24), ui.TextStyle{}),
		ui.label('', 'Simple List', ui.rect(0, 28, width, 24), ui.TextStyle{}),
		simple.render(ui.rect(0, 52, width, 80), style),
		ui.label('', 'With Header', ui.rect(0, 140, width, 24), ui.TextStyle{}),
		header.render(ui.rect(0, 164, width, 80), style),
		ui.label('', 'Empty List', ui.rect(0, 252, width, 24), ui.TextStyle{}),
		empty.render(ui.rect(0, 276, width, 32), style),
	])
}
