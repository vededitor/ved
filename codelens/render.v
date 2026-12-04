// SPDX-License-Identifier: GPL-3.0-or-later
module codelens

import sync.arc

// Whether two lens lines would render the same on screen — same indent
// and same titles in the same order. Used to skip recreating a renderer
// (and thus a click handler) when nothing about the displayed line
// changed; the captured CodeAction inside the existing renderer keeps
// pointing at the right spot because its anchors track buffer edits.
pub fn rendered_text_matches(a &CodeLensLine, b &CodeLensLine) bool {
	if a.indent_column != b.indent_column || a.items.len != b.items.len { return false }
	for i in 0 .. a.items.len {
		if title := displayed_title(&a.items[i]) {
			other := displayed_title(&b.items[i]) or { return false }
			if *title.get() != *other.get() { return false }
		} else {
			if other := displayed_title(&b.items[i]) { _ = other.get().len; return false }
		}
	}
	return true
}

// Text rendered for a code lens item, or none if it should not render
// (placeholder while resolve is in flight).
pub fn displayed_title(item &CodeLensItem) ?arc.Arc[string] {
	if title := item.title { return title.clone() }
	if item.action.resolved { return arc.new(empty_lens_fallback_title.to_owned()) }
	return none
}

pub fn group_lenses_by_row(lenses []PositionedLens, snapshot &Snapshot, host &Host) []CodeLensLine {
	mut positions := map[u32]Anchor{}
	mut items := map[u32][]CodeLensItem{}
	for i in 0 .. lenses.len {
		entry := &lenses[i]
		row := host.point(snapshot, entry.position).row
		if row !in positions { positions[row] = copy_anchor(&entry.position) }
		items[row] << entry.item.clone()
	}
	mut rows := positions.keys()
	rows.sort()
	mut result := []CodeLensLine{cap: rows.len}
	for row in rows {
		mut line_items := []CodeLensItem{}
		entries := items[row]
		for i in 0 .. entries.len { line_items << entries[i].clone() }
		result << CodeLensLine{
			position: positions[row]
			indent_column: host.indent_column(snapshot, row)
			items: line_items
		}
	}
	return result
}

pub fn build_code_lens_renderer(line CodeLensLine, editor arc.Weak[NativeResource]) RenderBlock {
	return RenderBlock{data: arc.new(RendererData{line: line, editor: editor})}
}

// This retained render description is the GPUI element-tree boundary. It keeps
// the same shared closure allocation alive, including its weak editor handle.
pub fn (renderer &RenderBlock) render(block_id u64, style RenderStyle) RenderedLine {
	data := renderer.data.get()
	font_size := style.font_size_pixels * 0.9
	color := if style.has_code_lens_foreground { style.code_lens_foreground } else { style.text_muted }
	mut children := []RenderChild{}
	mut rendered_count := 0
	for i in 0 .. data.line.items.len {
		item := &data.line.items[i]
		title := displayed_title(item) or { continue }
		if rendered_count > 0 {
			children << RenderChild{
				title: code_lens_separator
				is_separator: true
				font_id: style.font_id
				font_owners: clone_font_owners(&style.font_owners)
				font_size_pixels: font_size
				color: color
			}
		}
		clickable := item.title != none
		children << RenderChild{
			id: rendered_count
			font_id: style.font_id
			font_owners: clone_font_owners(&style.font_owners)
			title: title.get().clone()
			font_size_pixels: font_size
			color: color
			hover_color: style.text
			clickable: clickable
			stop_left_mouse_down: clickable
			stop_right_mouse_down: clickable
			item_index: i
		}
		rendered_count++
	}
	return RenderedLine{
		renderer: renderer.clone()
		block_id: block_id
		padding_left: style.em_width * (f32(data.line.indent_column) + 0.5)
		children: children
	}
}

// Source on_click closure. Passing the editor explicitly lets the native entity
// store retain its mutable-borrow discipline; the Arc identity prevents using a
// retained renderer against a different or already-destroyed editor.
pub fn (renderer &RenderBlock) click(item_index int, mut editor Editor, host &Host) {
	data := renderer.data.get()
	if item_index < 0 || item_index >= data.line.items.len { return }
	item := &data.line.items[item_index]
	if item.title == none { return }
	target := data.editor.upgrade() or { return }
	if !arc.ptr_eq(&target, &editor.identity) { return }
	host.select_anchor(mut editor, copy_anchor(&data.line.position))
	action := item.action.clone()
	workspace := workspace_for(&editor) or { return }
	if try_handle_client_command(&action, mut editor, &workspace, host) { return }
	project := host.workspace_project(workspace.get())
	buffer := host.buffer(&editor, action.range.start.buffer_id) or { return }
	host.apply_code_action(project.get(), buffer.get(), action, true)
}

fn clone_font_owners(owners &[]arc.Arc[NativeResource]) []arc.Arc[NativeResource] {
	mut result := []arc.Arc[NativeResource]{cap: owners.len}
	for i in 0 .. owners.len { result << owners[i].clone() }
	return result
}

fn copy_anchor(anchor &Anchor) Anchor {
	return Anchor{id: anchor.id, buffer_id: anchor.buffer_id, raw_text_anchor: anchor.raw_text_anchor}
}
