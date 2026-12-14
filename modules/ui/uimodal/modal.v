// SPDX-License-Identifier: GPL-3.0-or-later
// Translated from crates/ui/src/components/modal.rs.
module uimodal

import sync.arc
import modules.gpui.gpuicolor

// Native AnyElement and ScrollHandle values retain a real shared owner. The
// renderer supplies final release; a numeric resource ID alone is not ownership.
pub struct NativeLease implements Owned, Drop {
pub:
	id u64
	release fn (u64) @[required]
}
pub fn (mut lease NativeLease) drop() { lease.release(lease.id) }
pub struct ScrollHandle implements Owned {
pub:
	owner arc.Arc[NativeLease]
}
pub fn (handle &ScrollHandle) clone() ScrollHandle { return ScrollHandle{owner: handle.owner.clone()} }
pub struct Theme implements Copy {
pub:
	base04_rems f32 = 0.25
	base06_rems f32 = 0.375
	base08_rems f32 = 0.5
	base12_rems f32 = 0.75
	border_variant gpuicolor.Hsla
}
pub enum Kind { div headline label icon icon_button native }
pub enum Direction { none row column }
pub enum Color { default_ muted }
pub enum TextSize { default_ small }
pub enum Action { none cancel }
pub struct Style implements Copy {
pub:
	direction Direction
	width_full bool
	height_full bool
	flex_one bool
	flex_none bool
	min_width_zero bool
	overflow_hidden bool
	overflow_y_scroll bool
	justify_between bool
	items_center bool
	gap_rems f32
	gap_y_rems f32
	padding_top_rems f32
	padding_right_rems f32
	padding_bottom_rems f32
	padding_left_rems f32
	margin_bottom_rems f32
	height_rems ?f32
	border_top_pixels f32
	border_color gpuicolor.Hsla
}
pub struct Node implements Owned {
pub:
	kind Kind
	id string
	text string
	color Color
	text_size TextSize
	style Style
	action Action
	children []Node
	scroll []ScrollHandle
	native_owners []arc.Arc[NativeLease]
}
pub fn text_element(text string) Node { return Node{kind: .label, text: text} }
pub fn native_element(owner arc.Arc[NativeLease]) Node { return Node{kind: .native, native_owners: [owner]} }
pub interface Host {
mut:
	dispatch_cancel() !
}
pub fn (node &Node) click(mut host Host) ! {
	if node.action == .cancel { host.dispatch_cancel()! }
}
pub interface Renderer { render(Node) ! }
pub struct MissingRenderer {}
pub fn (_ MissingRenderer) render(_ Node) ! { return error('GPUI modal renderer adapter is unavailable') }

pub struct Modal implements Owned {
mut:
	id string
	header_value ModalHeader
	children []ModalChild
	footer_value ?ModalFooter
	container_id string
	container_scroll_handler ?ScrollHandle
}
pub type ModalChild = Node | Section
pub fn new(id string, scroll_handle ?ScrollHandle) Modal {
	container_id := '${id}_container'
	return Modal{id: id, container_id: container_id, container_scroll_handler: scroll_handle}
}
pub fn (modal Modal) header(header ModalHeader) Modal {
	mut owned := modal
	owned.header_value = header
	return owned
}
pub fn (modal Modal) section(section Section) Modal {
	mut owned := modal
	owned.children << ModalChild(section)
	return owned
}
pub fn (modal Modal) footer(footer ModalFooter) Modal {
	mut owned := modal
	owned.footer_value = footer
	return owned
}
pub fn (modal Modal) show_dismiss(show bool) Modal {
	mut owned := modal
	owned.header_value.show_dismiss = show
	return owned
}
pub fn (mut modal Modal) extend(elements []Node) {
	for element in elements { modal.children << ModalChild(element) }
}
pub fn (modal Modal) render(theme &Theme) Node {
	owned := modal
	mut scroll := []ScrollHandle{}
	if handle := owned.container_scroll_handler { scroll << handle }
	mut body := []Node{}
	for child in owned.children {
		body << match child {
			Node { child }
			Section { child.render(theme) }
		}
	}
	container := Node{
		id: owned.container_id
		style: Style{direction: .column, width_full: true, flex_one: true, gap_rems: theme.base08_rems, overflow_y_scroll: scroll.len > 0}
		children: body
		scroll: scroll
	}
	mut children := [owned.header_value.render(theme), container]
	if footer := owned.footer_value { children << footer.render(theme) }
	return Node{id: owned.id, style: Style{direction: .column, width_full: true, height_full: true, flex_one: true, overflow_hidden: true}, children: children}
}

pub struct ModalHeader implements Owned {
mut:
	icon_value ?Node
	headline_value ?string
	description_value ?string
	children []Node
	show_dismiss bool
}
pub fn new_header() ModalHeader { return ModalHeader{} }
pub fn default_header() ModalHeader { return new_header() }
pub fn (header ModalHeader) icon(icon Node) ModalHeader {
	mut owned := header
	owned.icon_value = icon
	return owned
}
pub fn (header ModalHeader) headline(headline string) ModalHeader {
	mut owned := header
	owned.headline_value = headline
	return owned
}
pub fn (header ModalHeader) description(description string) ModalHeader {
	mut owned := header
	owned.description_value = description
	return owned
}
pub fn (header ModalHeader) show_dismiss_button(show bool) ModalHeader {
	mut owned := header
	owned.show_dismiss = show
	return owned
}
pub fn (mut header ModalHeader) extend(elements []Node) { header.children << elements }
pub fn (header ModalHeader) render(theme &Theme) Node {
	mut owned := header
	mut content := []Node{}
	if icon := owned.icon_value { content << icon }
	if headline := owned.headline_value {
		content << Node{kind: .headline, text: headline, text_size: .small, color: .muted}
	}
	content << owned.children
	mut top := [Node{style: Style{direction: .row, items_center: true, gap_rems: 0.25}, children: content}]
	if owned.show_dismiss {
		top << Node{kind: .icon_button, id: 'dismiss', text: 'Close', text_size: .small, action: .cancel}
	}
	mut column := [Node{style: Style{direction: .row, items_center: true, width_full: true, gap_rems: 0.25, justify_between: true}, children: top}]
	if description := owned.description_value {
		column << Node{kind: .label, text: description, color: .muted, style: Style{margin_bottom_rems: 0.5, flex_one: true}}
	}
	return Node{
		style: Style{direction: .row, items_center: true, min_width_zero: true, flex_none: true, justify_between: true, width_full: true,
			padding_left_rems: theme.base12_rems, padding_right_rems: theme.base12_rems,
			padding_top_rems: theme.base08_rems, padding_bottom_rems: theme.base04_rems, gap_rems: theme.base08_rems}
		children: [Node{style: Style{direction: .column, min_width_zero: true, flex_one: true}, children: column}]
	}
}

pub struct ModalRow implements Owned {
mut:
	children []Node
}
pub fn new_row() ModalRow { return ModalRow{} }
pub fn default_row() ModalRow { return new_row() }
pub fn (mut row ModalRow) extend(elements []Node) { row.children << elements }
pub fn (row ModalRow) render() Node {
	owned := row
	return Node{style: Style{direction: .row, items_center: true, width_full: true, padding_top_rems: 0.25, padding_bottom_rems: 0.25}, children: owned.children}
}

pub struct ModalFooter implements Owned {
mut:
	start ?Node
	end ?Node
}
pub fn new_footer() ModalFooter { return ModalFooter{} }
pub fn default_footer() ModalFooter { return new_footer() }
pub fn (footer ModalFooter) start_slot(slot ?Node) ModalFooter {
	mut owned := footer
	owned.start = slot
	return owned
}
pub fn (footer ModalFooter) end_slot(slot ?Node) ModalFooter {
	mut owned := footer
	owned.end = slot
	return owned
}
pub fn (footer ModalFooter) render(theme &Theme) Node {
	owned := footer
	mut start := []Node{}
	mut end := []Node{}
	if value := owned.start { start << value }
	if value := owned.end { end << value }
	return Node{
		style: Style{direction: .row, items_center: true, width_full: true, flex_none: true, justify_between: true, gap_rems: 0.25,
			padding_top_rems: theme.base08_rems, padding_right_rems: theme.base08_rems, padding_bottom_rems: theme.base08_rems,
			padding_left_rems: theme.base08_rems, border_top_pixels: 1, border_color: theme.border_variant}
		children: [Node{children: start}, Node{children: end}]
	}
}

pub struct Section implements Owned {
mut:
	is_padded bool = true
	header_value ?SectionHeader
	meta_value ?string
	children []Node
}
pub fn new_section() Section { return Section{} }
pub fn default_section() Section { return new_section() }
pub fn (section Section) header(header SectionHeader) Section {
	mut owned := section
	owned.header_value = header
	return owned
}
pub fn (section Section) meta(meta string) Section {
	mut owned := section
	owned.meta_value = meta
	return owned
}
pub fn (section Section) padded(padded bool) Section {
	mut owned := section
	owned.is_padded = padded
	return owned
}
pub fn (mut section Section) extend(elements []Node) { section.children << elements }
pub fn (section Section) render(theme &Theme) Node {
	owned := section
	mut headings := []Node{}
	if header := owned.header_value { headings << header.render(theme) }
	if meta := owned.meta_value { headings << Node{kind: .label, text: meta, text_size: .small, color: .muted} }
	padding := if owned.is_padded { theme.base06_rems + theme.base06_rems } else { f32(0) }
	return Node{
		style: Style{direction: .column, width_full: true, height_full: true, flex_one: true}
		children: [
			Node{style: Style{direction: .column, flex_none: true, padding_left_rems: theme.base12_rems, padding_right_rems: theme.base12_rems}, children: headings},
			Node{style: Style{direction: .column, width_full: true, flex_one: true, gap_y_rems: theme.base04_rems,
				padding_bottom_rems: 0.5, padding_left_rems: padding, padding_right_rems: padding}, children: owned.children},
			// fill any leftover space
			Node{style: Style{direction: .row, flex_one: true}},
		]
	}
}

pub struct SectionHeader implements Owned {
mut:
	label string
	end ?Node
}
pub fn new_section_header(label string) SectionHeader { return SectionHeader{label: label} }
pub fn section_header_from_shared(label string) SectionHeader { return new_section_header(label) }
pub fn section_header_from_static(label &string) SectionHeader { return new_section_header(label.clone()) }
pub fn (header SectionHeader) end_slot(slot ?Node) SectionHeader {
	mut owned := header
	owned.end = slot
	return owned
}
pub fn (header SectionHeader) render(theme &Theme) Node {
	owned := header
	mut end := []Node{}
	if value := owned.end { end << value }
	id := owned.label.clone()
	return Node{
		id: id
		style: Style{direction: .row, items_center: true, width_full: true, padding_left_rems: theme.base08_rems, padding_right_rems: theme.base08_rems}
		children: [Node{
			style: Style{direction: .row, height_rems: f32(1.75), items_center: true, justify_between: true, width_full: true, gap_rems: theme.base04_rems}
			children: [
				Node{style: Style{flex_one: true}, children: [Node{kind: .label, text: owned.label, text_size: .small}]},
				Node{style: Style{direction: .row, items_center: true}, children: end},
			]
		}]
	}
}
