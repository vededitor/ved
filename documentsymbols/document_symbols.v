// SPDX-License-Identifier: GPL-3.0-or-later
module documentsymbols

/// Returns all document outline items for a buffer, using LSP or
/// tree-sitter based on the `document_symbols` setting.
/// External consumers (outline modal, outline panel, breadcrumbs) should use this.
pub fn (editor &Editor) buffer_outline_items(buffer_id u64, mut host EditorHost) OutlineTask {
	if buffer_id !in editor.buffers { return OutlineTask{ stage: .immediate } }
	if lsp_symbols_enabled(buffer_id, &host) {
		mut task := OutlineTask{ stage: .refresh, editors: [editor.identity.downgrade()], buffer_id: buffer_id }
		if buffer_id in editor.refresh_tasks {
			pending := unsafe { &editor.refresh_tasks[buffer_id] }
			task.waiting << pending.clone()
		}
		return task
	}
	buffer := unsafe { &editor.buffers[buffer_id] }
	snapshot := host.buffer_snapshot(buffer.get())
	syntax := host.syntax_theme()
	request := host.spawn_outline(snapshot, syntax)
	return OutlineTask{ stage: .background, requests: [request] }
}

/// Whether the buffer at `cursor` has LSP document symbols enabled.
pub fn (editor &Editor) uses_lsp_document_symbols(cursor Anchor, snapshot &MultiBufferSnapshot, host &EditorHost) bool {
	anchor := snapshot.anchor_to_buffer_anchor(cursor) or { return false }
	if anchor.anchor.buffer_id !in editor.buffers { return false }
	return lsp_symbols_enabled(anchor.anchor.buffer_id, host)
}

/// Filters editor-local LSP document symbols to the ancestor chain
/// containing `cursor`. Never triggers an LSP request.
pub fn (editor &Editor) lsp_symbols_at_cursor(cursor Anchor, snapshot &MultiBufferSnapshot) ?CursorSymbols {
	cursor_buffer := snapshot.anchor_to_buffer_anchor(cursor) or { return none }
	buffer_id := cursor_buffer.anchor.buffer_id
	if buffer_id !in editor.symbols { return none }
	all_items := unsafe { &editor.symbols[buffer_id] }
	if all_items.items.len == 0 { return none }
	mut symbols := []SymbolItem[Anchor]{}
	mut prev_depth := ?usize(none)
	for index in 0 .. all_items.items.len {
		item := &all_items.items[index]
		if snapshot.compare_text_anchors(item.range.start, cursor_buffer.anchor) > 0
			|| snapshot.compare_text_anchors(item.range.end, cursor_buffer.anchor) < 0 { continue }
		mapped := map_symbol(item, snapshot) or { continue }
		retain := if previous := prev_depth { mapped.depth > previous } else { true }
		// Rust retain updates prev_depth even for the item it removes.
		prev_depth = mapped.depth
		if retain { symbols << mapped }
	}
	return CursorSymbols{ buffer_id: cursor_buffer.remote_id, items: symbols }
}

fn map_symbol(item &SymbolItem[TextAnchor], snapshot &MultiBufferSnapshot) ?SymbolItem[Anchor] {
	range := map_range(item.range, snapshot) or { return none }
	source := map_range(item.source_range_for_text, snapshot) or { return none }
	selection := map_range(item.selection_range, snapshot) or { return none }
	body := if body := item.body_range { map_range(body, snapshot) } else { ?Range[Anchor](none) }
	annotation := if annotation := item.annotation_range { map_range(annotation, snapshot) } else { ?Range[Anchor](none) }
	return SymbolItem[Anchor]{
		depth: item.depth
		range: range
		selection_range: selection
		source_range_for_text: source
		text: item.text.clone()
		highlight_ranges: item.highlight_ranges.clone()
		name_ranges: item.name_ranges.clone()
		body_range: body
		annotation_range: annotation
	}
}

fn map_range(range Range[TextAnchor], snapshot &MultiBufferSnapshot) ?Range[Anchor] {
	start := snapshot.anchor_in_buffer(range.start) or { return none }
	end := snapshot.anchor_in_buffer(range.end) or { return none }
	return Range[Anchor]{ start: start, end: end }
}

/// Fetches document symbols from the LSP for buffers that have the setting
/// enabled. Called from `update_lsp_data` on edits, server events, etc.
/// When the fetch completes, stores results in `self.lsp_document_symbols`
/// and triggers `refresh_outline_symbols_at_cursor` so breadcrumbs pick up the new data.
pub fn (mut editor Editor) refresh_document_symbols(for_buffer ?u64, mut host EditorHost) {
	if !host.lsp_data_enabled(editor.id()) || editor.projects.len == 0 { return }
	mut selected := []u64{}
	mut seen := map[u64]bool{}
	visible := host.visible_buffers(editor.id())
	for id in visible {
		if id !in editor.buffers || !host.is_lsp_relevant(id) { continue }
		if target := for_buffer { if target != id { continue } }
		if !lsp_symbols_enabled(id, &host) || id in seen { continue }
		seen[id] = true
		selected << id
	}
	mut altered := false
	ids := editor.symbols.keys()
	for id in ids {
		if id !in editor.buffers || !lsp_symbols_enabled(id, &host) {
			editor.symbols.delete(id)
			altered = true
		}
	}
	if altered { host.refresh_outline_symbols_at_cursor(editor.id()) }
	if selected.len == 0 { return }
	mut batch := TaskBatch{}
	for id in selected {
		buffer := unsafe { &editor.buffers[id] }
		completion := new_completion()
		editor.refresh_tasks[id] = completion.clone()
		batch.tasks << RefreshTask{ captures: [RefreshCapture{
			project: editor.projects[0].downgrade()
			editor: editor.identity.downgrade()
			buffer: buffer.clone()
			completion: completion
		}] }
	}
	host.spawn_lsp_data_tasks(editor.id(), .document_symbols, for_buffer, batch)
}

fn lsp_symbols_enabled(buffer_id u64, host &EditorHost) bool {
	return host.document_symbols_lsp_enabled(buffer_id)
}
