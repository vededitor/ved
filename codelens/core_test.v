// vtest vflags: -ownership
module codelens

import sync.arc

fn fixture_point(_ &Snapshot, anchor Anchor) Point {
	return Point{row: u32(anchor.id), column: 0}
}

fn fixture_indent(_ &Snapshot, row u32) u32 { return row + 2 }

fn fixture_excerpt(_ &Snapshot, anchor Anchor) ?Anchor {
	if anchor.id == 999 { return none }
	return anchor
}

fn fixture_remove(mut _ Editor, _ &[]u64) {}
fn fixture_replace(mut _ Editor, _ []RendererReplacement) {}
fn fixture_notify(mut _ Editor) {}
fn fixture_clear(mut _ Editor) {}

fn fixture_insert(mut _ Editor, props []BlockProperties) []u64 {
	mut ids := []u64{}
	for i in 0 .. props.len { ids << props[i].above.id + 100 }
	return ids
}

fn lens_host() Host {
	return Host{
		point: fixture_point
		indent_column: fixture_indent
		anchor_in_excerpt: fixture_excerpt
		remove_blocks: fixture_remove
		replace_blocks: fixture_replace
		insert_blocks: fixture_insert
		notify: fixture_notify
		clear_lsp_tasks: fixture_clear
	}
}

fn action_at(row u64, title string, resolved bool) CodeAction {
	mut command := ?Command(none)
	if title.len > 0 { command = Command{title: title.clone(), command: 'references'} }
	return CodeAction{
		range: AnchorRange{start: Anchor{id: row, buffer_id: 1}}
		command: command
		resolved: resolved
	}
}

fn test_grouping_sorts_rows_and_keeps_action_order() {
	host := lens_host()
	snapshot := Snapshot{}
	lenses := [
		PositionedLens{position: Anchor{id: 7}, item: CodeLensItem{action: action_at(7, 'first', false)}},
		PositionedLens{position: Anchor{id: 3}, item: CodeLensItem{action: action_at(3, 'other', false)}},
		PositionedLens{position: Anchor{id: 7}, item: CodeLensItem{action: action_at(7, 'second', false)}},
	]
	lines := group_lenses_by_row(lenses, &snapshot, &host)
	assert lines.len == 2
	assert lines[0].position.id == 3
	assert lines[1].position.id == 7
	assert lines[1].indent_column == 9
	assert lines[1].items.len == 2
	first := lines[1].items[0].action.command or { panic('expected command') }
	second := lines[1].items[1].action.command or { panic('expected command') }
	assert first.title == 'first'
	assert second.title == 'second'
}

fn test_pending_refresh_retains_old_block_then_resolved_empty_replaces_title() {
	mut editor := new_editor(NativeResource{id: 1})
	host := lens_host()
	snapshot := Snapshot{buffer_ids: [u64(1)]}
	editor.apply_lens_actions_for_buffer(1, {u64(3): action_at(7, '2 references', false)}, &snapshot, &host)
	assert editor.state.blocks[1].len == 1
	first_id := editor.state.blocks[1][0].block_id
	editor.apply_lens_actions_for_buffer(1, {u64(3): action_at(7, '', false)}, &snapshot, &host)
	assert editor.state.blocks[1][0].block_id == first_id
	pending_line := editor.state.blocks[1][0].line.clone()
	title := displayed_title(&pending_line.items[0]) or { panic('old title disappeared') }
	assert *title.get() == '2 references'
	editor.apply_lens_actions_for_buffer(1, {u64(3): action_at(7, '', true)}, &snapshot, &host)
	resolved_line := editor.state.blocks[1][0].line.clone()
	fallback := displayed_title(&resolved_line.items[0]) or { panic('missing fallback') }
	assert *fallback.get() == '0 references'
	assert editor.state.blocks[1][0].block_id == first_id
	editor.clear_code_lenses(&host)
	assert !editor.enabled
	assert editor.state.blocks.len == 0
	assert editor.state.actions.len == 0
}

fn test_same_range_lenses_keep_distinct_id_order() {
	mut editor := new_editor(NativeResource{id: 1})
	host := lens_host()
	snapshot := Snapshot{buffer_ids: [u64(1)]}
	editor.apply_lens_actions_for_buffer(1, {
		u64(9): action_at(7, 'nine', false)
		u64(2): action_at(7, 'two', false)
	}, &snapshot, &host)
	line := editor.state.blocks[1][0].line.clone()
	assert line.items.len == 2
	first := displayed_title(&line.items[0]) or { panic('first') }
	second := displayed_title(&line.items[1]) or { panic('second') }
	assert *first.get() == 'two'
	assert *second.get() == 'nine'
}

fn retained_render() RenderedLine {
	editor := new_editor(NativeResource{id: 10})
	line := CodeLensLine{
		position: Anchor{id: 3}
		indent_column: 4
		items: [
			CodeLensItem{title: arc.new('run'.to_owned()), action: action_at(3, 'run', false)},
			CodeLensItem{action: action_at(3, '', false)},
			CodeLensItem{action: action_at(3, '', true)},
		]
	}
	renderer := build_code_lens_renderer(line, editor.identity.downgrade())
	return renderer.render(5, RenderStyle{font_size_pixels: 20, em_width: 10, text_muted: Color{l: 0.4}, text: Color{l: 0.9}})
}

fn test_renderer_survives_source_scope_without_retaining_editor() {
	rendered := retained_render()
	assert rendered.children.len == 3
	assert rendered.children[0].title == 'run'
	assert rendered.children[0].clickable
	assert rendered.children[0].stop_left_mouse_down
	assert rendered.children[0].stop_right_mouse_down
	assert rendered.children[0].font_size_pixels == 18
	assert rendered.children[1].is_separator
	assert rendered.children[1].title == ' | '
	assert rendered.children[2].title == '0 references'
	assert !rendered.children[2].clickable
	assert rendered.padding_left == 45
	assert rendered.renderer.data.get().editor.upgrade() == none
}

fn test_invalid_excerpt_and_removed_buffers_drop_actions_and_blocks() {
	mut editor := new_editor(NativeResource{id: 1})
	host := lens_host()
	snapshot := Snapshot{buffer_ids: [u64(1)]}
	editor.apply_lens_actions_for_buffer(1, {u64(1): action_at(7, 'run', false)}, &snapshot, &host)
	removed := [u64(1)]
	editor.remove_invalid_code_lenses(&removed, true, &Snapshot{}, &host)
	assert editor.state.actions.len == 0
	assert editor.state.blocks.len == 0
	assert editor.state.resolve_task == none
}

fn test_locations_require_fields_and_preserve_lsp_utf16_coordinates() {
	text := '[{"uri":"file:///a.rs","range":{"start":{"line":2,"character":4},"end":{"line":3,"character":9}}}]'
	host := Host{parse_lsp_uri: fixture_parse_uri}
	locations := decode_locations(&text, &host) or { panic(err) }
	assert locations.len == 1
	assert locations[0].range.start.line == 2
	assert locations[0].range.start.character == 4
	assert locations[0].range.end.line == 3
	assert locations[0].range.end.character == 9
	for invalid in [
		'[{"uri":"file:///a.rs"}]',
		'[{"range":{"start":{"line":0,"character":0},"end":{"line":0,"character":0}}}]',
		'[{"uri":"file:///a.rs","range":{"start":{"line":"0","character":0},"end":{"line":0,"character":0}}}]',
		'[{"uri":"file:///a.rs","range":{"start":{"line":-1,"character":0},"end":{"line":0,"character":0}}}]',
		'[{"uri":"file:///a.rs","range":{"start":{"line":1.0,"character":0},"end":{"line":0,"character":0}}}]',
		'[{"uri":"file:///a.rs","range":{"start":{"line":19e-1,"character":0},"end":{"line":0,"character":0}}}]',
		'[{"uri":"file:///a.rs","range":{"start":{"line":4294967296,"character":0},"end":{"line":0,"character":0}}}]',
		'[{"uri":"relative path","range":{"start":{"line":0,"character":0},"end":{"line":0,"character":0}}}]',
	] {
		mut rejected := false
		if parsed := decode_locations(&invalid, &host) { _ = parsed.len } else { rejected = true }
		assert rejected
	}
}

fn fixture_parse_uri(uri &string) !string {
	if *uri != 'file:///a.rs' { return error('invalid fixture URI') }
	return uri.clone()
}
