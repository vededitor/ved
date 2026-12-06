// SPDX-License-Identifier: GPL-3.0-or-later
module textfinderdelegate

import sync.arc

// These are owned render descriptions. The GPUI adapter materializes them and
// retains the callback captures for exactly as long as the corresponding node.
pub struct FileDisplay implements IClone {
pub:
	path_separator  string = '/'
	show_file_icons bool
	icon_paths      []string
}

pub struct TextStyle implements IClone {
pub mut:
	color          u32
	font_family    string
	font_features  []string
	font_fallbacks []string
	font_size      f32
	font_weight    int
	line_height    f32 = 1.0
}

pub struct HighlightStyle implements IClone {
pub mut:
	color       []u32
	background  []u32
	font_weight []int
}

pub struct HighlightSpan implements IClone {
pub:
	range ByteRange
	style HighlightStyle
}

pub struct SyntaxChunk implements IClone {
pub:
	text                string
	syntax_highlight_id ?u32
}

pub struct StyledText implements IClone {
pub:
	text       string
	style      TextStyle
	highlights []HighlightSpan
}

pub enum CallbackKind {
	toggle_option
	fold_group
}

pub struct Callback implements IClone, Drop {
pub:
	kind    CallbackKind
	options SearchOptions
pub mut:
	path   []ProjectPath
	owners []arc.Arc[Entity]
	picker arc.Weak[Entity]
	closed bool
}

pub fn (callback &Callback) invoke(mut delegate Delegate, alt bool) {
	if callback.owners.len == 0 {
		if mut picker := callback.picker.upgrade() { picker.drop() } else { return }
	}
	match callback.kind {
		.toggle_option { toggle_search_option(mut delegate, callback.options) }
		.fold_group {
			if alt {
				delegate.toggle_all_collapsed()
			} else if callback.path.len > 0 {
				delegate.toggle_group_collapsed(&callback.path[0])
				delegate.notify()
			}
		}
	}
}

@[markused]
pub fn (mut callback Callback) drop() {
	if callback.closed { return }
	callback.closed = true
	callback.path = []ProjectPath{}
	callback.owners = []arc.Arc[Entity]{}
	callback.picker.drop()
}

pub enum ElementKind {
	horizontal
	container
	icon_button
	vertical_divider
	scan_indicator
	header
	disclosure
	icon
	label
	row
	text
	checkbox
	horizontal_divider
}

pub struct Element implements IClone, Drop {
pub mut:
	kind           ElementKind
	id             string
	index          int
	label          string
	icon           string
	styles         []string
	selected       bool
	expanded       bool
	width_rems     f32
	opacity        f32 = 1
	tooltip        string
	tooltip_action string
	tooltip_meta   string
	owners         []arc.Arc[Entity]
	callbacks      []Callback
	children       []Element
	text           []StyledText
}

@[markused]
pub fn (mut element Element) drop() {
	element.owners = []arc.Arc[Entity]{}
	element.callbacks = []Callback{}
	element.children = []Element{}
	element.text = []StyledText{}
	element.styles = []string{}
	element.id = ''
	element.label = ''
	element.icon = ''
	element.tooltip = ''
	element.tooltip_action = ''
	element.tooltip_meta = ''
}

pub struct Rendered implements IClone, Drop {
pub mut:
	elements []Element
}

@[markused]
pub fn (mut rendered Rendered) drop() { rendered.elements = []Element{} }

pub enum MenuKind {
	header
	button
	separator
}

pub enum MenuAction {
	none
	split_left
	split_right
	split_up
	split_down
	confirm
	to_project_search
}

pub struct MenuEntry implements IClone {
pub:
	kind   MenuKind
	label  string
	action MenuAction
}

pub fn (delegate &Delegate) searchbar_trailer() Element {
	mut buttons := []Element{}
	for option in [SearchOption.case_sensitive, .whole_word, .regex, .include_ignored] {
		mut captures := [delegate.focus_handle.clone()]
		if mut picker := delegate.picker.upgrade() {
			captures << picker.clone()
			picker.drop()
		}
		buttons << Element{
			kind:           .icon_button
			id:             'text-finder-search-option'
			index:          int(option)
			icon:           delegate.runtime.get().api().option_icon(option)
			styles:         ['icon-small']
			selected:       delegate.search_options.contains(option)
			tooltip:        delegate.runtime.get().api().option_label(option)
			tooltip_action: 'toggle-${option}'
			callbacks:      [Callback{
				kind:    .toggle_option
				options: option_mask(option)
				owners:  captures
				picker:  delegate.picker.clone()
			}]
		}
	}
	buttons << Element{ kind: .vertical_divider, styles: ['ml-px', 'mr-0p5'] }
	buttons << Element{ kind: .scan_indicator, selected: delegate.active_query.len > 0, owners: [delegate.project_owner.clone()] }
	return Element{ kind: .horizontal, styles: ['gap-px'], children: buttons }
}

pub fn (delegate &Delegate) actions_menu() []MenuEntry {
	return [MenuEntry{ kind: .header, label: 'Split…' },
		MenuEntry{ kind: .button, label: 'Left', action: .split_left },
		MenuEntry{ kind: .button, label: 'Right', action: .split_right },
		MenuEntry{ kind: .button, label: 'Up', action: .split_up },
		MenuEntry{ kind: .button, label: 'Down', action: .split_down }, MenuEntry{ kind: .separator },
		MenuEntry{
			kind:   .button
			label:  if delegate.selected_matches.len > 1 {
				'Open Multiple'
			} else {
				'Open File'
			}
			action: .confirm
		}, MenuEntry{ kind: .button, label: 'Open as Tab', action: .to_project_search }]
}

pub fn (delegate &Delegate) render_match(index int, selected bool) Rendered {
	return delegate.render_match_impl(index, selected, []Element{})
}

pub fn (delegate &Delegate) render_match_with_checkbox(index int, selected bool, checkbox Element) Rendered {
	return delegate.render_match_impl(index, selected, [checkbox])
}

pub fn (delegate &Delegate) render_match_impl(index int, selected bool, checkbox []Element) Rendered {
	if index < 0 || index >= delegate.entries.len { return Rendered{} }
	entry := &delegate.entries[index]
	if entry.kind == .separator {
		return Rendered{ elements: [Element{ kind: .container, styles: ['py-dynamic-base04'], children: [Element{ kind: .horizontal_divider }] }] }
	}
	if entry.kind == .header {
		path := &entry.path[0]
		display := delegate.runtime.get().api().file_display(path)
		separator := path.path.last_index('/') or { -1 }
		file_name := path.path[separator + 1..].clone()
		directory := if separator >= 0 {
			path.path[..separator].replace('/', display.path_separator)
		} else {
			''.to_owned()
		}
		collapsed := path_index(&delegate.collapsed_paths, path) >= 0
		mut fold := [Element{
			kind:           .disclosure
			id:             'text-finder-fold'
			index:          index
			expanded:       !collapsed
			tooltip:        if collapsed { 'Unfold' } else { 'Fold' }
			tooltip_action: if collapsed { 'unfold' } else { 'fold' }
			tooltip_meta:   delegate.runtime.get().api().alt_click_text() + ' to toggle all'
			owners:         [delegate.focus_handle.clone()]
			callbacks:      [Callback{ kind: .fold_group, path: [path.clone()], picker: delegate.picker.clone() }]
		}]
		if display.show_file_icons && display.icon_paths.len > 0 {
			fold << Element{
				kind:   .icon
				icon:   display.icon_paths[0].clone()
				styles: [
					'muted',
					'small',
				]
			}
		}
		mut labels := [Element{ kind: .label, label: file_name, styles: ['small'] }]
		if directory.len > 0 {
			labels << Element{
				kind:   .label
				label:  directory
				styles: ['small', 'muted', 'truncate-start']
			}
		}
		mut styles := ['w-full', 'min-w-0', 'p-1', 'gap-1p5', 'rounded-sm']
		if selected { styles << 'bg-ghost-element-selected' }
		return Rendered{
			elements: [Element{
				kind:     .container
				styles:   ['px-1']
				children: [Element{
					kind:     .header
					selected: selected
					styles:   styles
					children: [
						Element{ kind: .horizontal, styles: ['gap-1'], children: fold },
						Element{ kind: .horizontal, styles: ['gap-1'], children: labels },
					]
				}]
			}]
		}
	}
	if entry.match_index < 0 || entry.match_index >= delegate.matches.len { return Rendered{} }
	item := &delegate.matches[entry.match_index]
	mut width := u32(1)
	mut maximum := delegate.max_line_number
	for maximum >= 10 {
		width++
		maximum /= 10
	}
	mut children := checkbox
	children << Element{
		kind:     .horizontal
		styles:   ['w-full', 'min-w-0', 'gap-2p5', 'text-sm']
		children: [
			Element{
				kind:       .horizontal
				width_rems: f32(width) * 0.5
				styles:     ['justify-end']
				children:   [
					Element{ kind: .label, label: item.line_number.str(), opacity: 0.5, styles: ['text-muted'] },
				]
			},
			Element{
				kind:     .container
				styles:   ['flex-1', 'min-w-0', 'truncate']
				children: [
					Element{ kind: .text, text: [render_matched_line(item)] },
				]
			},
		]
	}
	return Rendered{
		elements: [Element{
			kind:     .row
			index:    index
			selected: selected
			styles:   [
				'sparse',
				'inset',
			]
			children: children
		}]
	}
}

fn clip_left(text &string, offset int) int {
	mut result := max_int(0, min_int(offset, text.len))
	for result > 0 && result < text.len && (*text)[result] & 0xc0 == 0x80 { result-- }
	return result
}

fn clip_right(text &string, offset int) int {
	mut result := max_int(0, min_int(offset, text.len))
	for result < text.len && (*text)[result] & 0xc0 == 0x80 { result++ }
	return result
}

pub fn matched_line_window(snapshot &BufferSnapshot, range ByteRange, column u32) ByteRange {
	line_start := max_int(0, range.start - int(column))
	mut line_end := range.start
	for line_end < snapshot.text.len && snapshot.text[line_end] != `\n` { line_end++ }
	return ByteRange{
		start: clip_left(&snapshot.text, max_int(max_int(0, range.start - max_match_context_bytes), line_start))
		end:   clip_right(&snapshot.text, min_int(range.end + max_match_context_bytes, line_end))
	}
}

fn rust_whitespace(value rune) bool {
	return value in [rune(0x09), 0x0a, 0x0b, 0x0c, 0x0d, 0x20, 0x85, 0xa0, 0x1680, 0x2028, 0x2029,
		0x202f, 0x205f, 0x3000] || (value >= 0x2000 && value <= 0x200a)
}

pub fn render_matched_line(item &SearchMatch) StyledText {
	api := item.buffer.get().runtime.get().api()
	mut style := api.text_style()
	style.line_height = 1.0
	mut match_style := api.search_highlight()
	match_style.font_weight = [700]
	snapshot := api.buffer_snapshot(&item.buffer)
	window := matched_line_window(&snapshot, item.range, item.match_start_byte_column)
	window_text := snapshot.text[window.start..window.end].clone()
	mut trim := 0
	if window.start == max_int(0, item.range.start - int(item.match_start_byte_column)) {
		for value in window_text.runes() {
			if !rust_whitespace(value) { break }
			trim += value.str().len
		}
	}
	visible := ByteRange{ start: window.start + trim, end: window.end }
	mut highlights := []HighlightSpan{}
	mut offset := 0
	chunks := api.syntax_chunks(&item.buffer, visible)
	for chunk in &chunks {
		if id := chunk.syntax_highlight_id {
			styles := api.syntax_style(id)
			if styles.len > 0 {
				highlights << HighlightSpan{ range: ByteRange{ start: offset, end: offset + chunk.text.len }, style: styles[0].clone() }
			}
		}
		offset += chunk.text.len
	}
	match_start := min_int(max_int(item.range.start, visible.start), visible.end)
	match_end := min_int(max_int(item.range.end, visible.start), visible.end)
	combined := api.combine_highlights(highlights, HighlightSpan{ range: ByteRange{ start: match_start - visible.start, end: match_end - visible.start }, style: match_style })
	return StyledText{ text: window_text[trim..].clone(), style: style, highlights: combined }
}
