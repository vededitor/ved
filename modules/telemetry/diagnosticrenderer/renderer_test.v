module diagnosticrenderer

import sync.arc

fn test_adapter_and_lsp_markdown_source_code_spacing() {
	diagnostic := Diagnostic{message: 'mismatched types', message_markdown: 'mismatched types\n\nexpected `usize`, found `char`',
		source: 'rust-analyzer', code: 'E0308'}
	assert append_source_and_code(markdown(&diagnostic), &diagnostic) == 'mismatched types\n\nexpected `usize`, found `char` (rust\\-analyzer E0308)'
	lsp := Diagnostic{message: 'plain', message_markdown: '**rich**', is_lsp_markdown: true,
		code: 'E[1]', code_description: 'https://test/a(b)'}
	assert append_source_and_code(markdown(&lsp), &lsp) == '**rich**\n\n([E\\[1\\]](https\\:\\/\\/test\\/a\\(b\\)))'
	plain := Diagnostic{message: 'a * b [c] café'}
	assert markdown(&plain) == 'a \\* b \\[c\\] café'
	white := ' \ttext!\n  indented'.to_owned()
	assert escape_markdown(&white) == '\u00a0\u00a0\u00a0\u00a0\u00a0text\\!\n\n\u00a0\u00a0indented'
}

fn group() []DiagnosticEntry {
	return [DiagnosticEntry{range: PointRange{start: Point{row: 10}, end: Point{row: 10, column: 3}},
		diagnostic: Diagnostic{is_primary: true, group_id: 42, severity: .error, message: 'primary'}},
		DiagnosticEntry{range: PointRange{start: Point{row: 14}}, diagnostic: Diagnostic{group_id: 42, message: 'near'}},
		DiagnosticEntry{range: PointRange{start: Point{row: 5}}, diagnostic: Diagnostic{group_id: 42, message: 'far [hint]'}}]
}

fn test_primary_hint_distance_back_links_and_hover_matching() {
	blocks := diagnostic_blocks_for_group(group(), 7, ToolbarRef{}, LanguageRegistryRef{})
	assert blocks.len == 3
	assert !blocks[0].markdown.get().content.contains('near')
	assert blocks[0].markdown.get().content.contains('hint: [far \\[hint\\]](file://#diagnostic-7-42-2)')
	assert blocks[1].markdown.get().content == 'near ([back](file://#diagnostic-7-42-0))'
	assert *blocks[0].copy_message.get() == 'primary'
	hover := render_hover(group(), PointRange{start: Point{row: 14}}, 7, LanguageRegistryRef{}) or { panic('missing hover') }
	assert hover.get().content.contains('near')
	assert render_hover(group(), PointRange{}, 7, LanguageRegistryRef{}) == none
	assert diagnostic_blocks_for_group([DiagnosticEntry{}], 7, ToolbarRef{}, LanguageRegistryRef{}).len == 0
}

struct TestEditorHost {
mut:
	events []string
	map_available bool = true
}
fn (_ &TestEditorHost) anchor_after(point Point) u64 { return u64(point.row) * 100 + point.column + 1 }
fn (_ &TestEditorHost) toolbar_diagnostics(_ u64, _ u64) []DiagnosticEntry { return group() }
fn (_ &TestEditorHost) editor_diagnostics(_ u64, _ u64, _ u64) []DiagnosticEntry { return group() }
fn (host &TestEditorHost) map_buffer_range(_ u64, range PointRange) ?OffsetRange {
	if !host.map_available { return none }
	return OffsetRange{start: u64(range.start.row) * 100, end: u64(range.end.row) * 100 + range.end.column}
}
fn (_ &TestEditorHost) to_offsets(_ u64, range PointRange) OffsetRange {
	return OffsetRange{start: u64(range.start.row) * 100 + range.start.column, end: u64(range.end.row) * 100 + range.end.column}
}
fn (mut host TestEditorHost) open_markdown_url(_ u64, link string) { host.events << 'url:${link}' }
fn (mut host TestEditorHost) unfold(_ u64, range OffsetRange, inclusive bool, autoscroll bool) {
	assert inclusive && !autoscroll
	host.events << 'unfold:${range.start}:${range.end}'
}
fn (mut host TestEditorHost) select_cursor(_ u64, offset u64) { host.events << 'cursor:${offset}' }
fn (mut host TestEditorHost) focus_editor(_ u64) { host.events << 'focus' }

fn test_link_dispatch_strict_parsing_and_jump_order() {
	mut host := TestEditorHost{}
	renderer_open_link(1, 'https://example.com', mut host)
	renderer_open_link(1, 'file://#diagnostic-0-42-0', mut host)
	renderer_open_link(1, 'file://#diagnostic-7-bad-0', mut host)
	assert host.events == ['url:https://example.com']
	renderer_open_link(1, 'file://#diagnostic-7-42-0-extra', mut host)
	assert host.events == ['url:https://example.com', 'unfold:1000:1003', 'cursor:1000', 'focus']
	toolbar := toolbar_ref(arc.new(ToolbarIdentity{id: 3}))
	host.map_available = false
	open_link(1, &toolbar, 'file://#diagnostic-7-42-0', mut host)
	assert host.events.len == 4
}

fn test_ui2_card_style_and_weak_editor_lifetime() {
	blocks := diagnostic_blocks_for_group(group(), 7, ToolbarRef{}, LanguageRegistryRef{})
	editor := arc.new(EditorIdentity{id: 1})
	context := BlockContext{em_width: 8, line_height: 1.4, buffer_font_size: 15,
		error_colors: SeverityColors{background: 'error-bg', border: 'error'}}
	card := blocks[0].render_block(editor.downgrade(), &context)
	assert card.max_width == 960 && card.line_height == 21
	assert card.colors.background == 'error-bg'
	assert card.copy_button_id == 'copy-diagnostic-10-0-10-3'
	assert !card.code_border_visible && !card.code_copy_button_visible && !card.code_wrap_button_visible
	mut host := TestEditorHost{}
	card.open_url('file://#diagnostic-7-42-0', mut host)
	assert host.events.len == 3
}

fn test_shared_optional_handles_and_anchored_render_group() {
	toolbar := toolbar_ref(arc.new(ToolbarIdentity{id: 9}))
	registry := language_registry_ref(arc.new(LanguageRegistryIdentity{id: 10}))
	blocks := diagnostic_blocks_for_group(group(), 7, toolbar, registry)
	assert blocks[0].diagnostics_editor.present
	assert blocks[0].diagnostics_editor.value.strong_count() == 3
	assert blocks[0].markdown.get().language_registry.value.strong_count() == 3
	assert blocks[0].markdown.get().language_registry.value.get().id == 10
	editor := arc.new(EditorIdentity{id: 1})
	mut host := TestEditorHost{}
	properties := render_group(group(), 7, editor.downgrade(), LanguageRegistryRef{}, mut host)
	assert properties.len == 3
	assert properties[0].anchor == 1001 && properties[1].anchor == 1401
	assert properties[0].height == 1 && properties[0].priority == 1 && properties[0].style == 'flex'
}
