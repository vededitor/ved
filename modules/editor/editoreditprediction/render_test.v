// SPDX-License-Identifier: GPL-3.0-or-later
module editoreditprediction

import sync.arc

struct DeferredRenderFixture implements Owned {
	element RenderNode
	origin  PixelPoint
	layer   int
	mask    PixelBounds
}

struct RenderFixture {
	refreshing    bool
	longest_row   int = -1
	missing_pixel bool
	line_size     PixelSize = PixelSize{ width: 100.0, height: 24.0 }
	flag_size     PixelSize = PixelSize{ width: 80.0, height: 44.0 }
	diff_size     PixelSize = PixelSize{ width: 160.0, height: 44.0 }
mut:
	painted  []PixelPoint
	deferred []DeferredRenderFixture
	actions  []RenderAction
}

fn (fixture &RenderFixture) provider_icons(_ &Provider) ProviderIcons {
	return ProviderIcons{ base: 'Provider', up: 'ProviderUp', down: 'ProviderDown', error: 'ProviderError' }
}

fn (fixture &RenderFixture) provider_refreshing(_ &Provider) bool { return fixture.refreshing }

fn (fixture &RenderFixture) file_name(snapshot &BufferSnapshot) string {
	return snapshot.file_path.all_after_last('/').to_owned()
}

fn (fixture &RenderFixture) anchor_display_point(snapshot &RenderDisplaySnapshot, anchor Anchor) Point {
	point := render_fixture_point(anchor)
	return Point{ row: point.row + int(snapshot.native_id), column: point.column }
}

fn (fixture &RenderFixture) line_len(_ &RenderDisplaySnapshot, _ int) int { return 20 }

fn (fixture &RenderFixture) display_to_pixel_point(_ &Editor, _ &RenderDisplaySnapshot, point Point) ?PixelPoint {
	if fixture.missing_pixel { return none }
	return PixelPoint{ x: f64(point.column) * 8.0, y: f64(point.row) * 20.0 }
}

fn (fixture &RenderFixture) longest_row_in_range(_ &RenderDisplaySnapshot, rows RowRange) int {
	return if fixture.longest_row >= 0 { fixture.longest_row } else { rows.start }
}

fn (fixture &RenderFixture) layout_line_width(_ &RenderDisplaySnapshot, _ int, _ &RenderTextStyle, _ f64) f64 {
	return 500.0
}

fn (fixture &RenderFixture) x_for_index(_ &RenderLine, index int) f64 { return f64(index) * 8.0 }

fn (fixture &RenderFixture) layout_min(element &RenderNode) PixelSize {
	if element.debug_selector == 'edit_prediction_diff_popover' { return fixture.diff_size }
	if element.kind == .column { return fixture.flag_size }
	if render_has_icon(element, 'ArrowUp') || render_has_icon(element, 'ArrowDown') {
		return PixelSize{ width: fixture.line_size.width + 12.0, height: fixture.line_size.height }
	}
	return fixture.line_size
}

fn (fixture &RenderFixture) blend(background Hsla, overlay Hsla) Hsla {
	return Hsla{ h: background.h, s: overlay.s, l: background.l * (1.0 - overlay.a) + overlay.l * overlay.a, a: 1.0 }
}

fn (fixture &RenderFixture) capitalize_key(key &string) string { return key.capitalize() }

fn (mut fixture RenderFixture) prepaint(_ &RenderNode, origin PixelPoint) {
	fixture.painted << origin
}

fn (mut fixture RenderFixture) defer_draw(element RenderNode, origin PixelPoint, layer int, mask PixelBounds) {
	fixture.deferred << DeferredRenderFixture{ element: element, origin: origin, layer: layer, mask: mask }
}

fn (mut fixture RenderFixture) dispatch_action(action &RenderAction) {
	fixture.actions << action.clone()
}

fn render_fixture_point(anchor Anchor) Point {
	return Point{ row: int(anchor.id / 100), column: int(anchor.id % 100) }
}

fn render_fixture_buffer_point(_ &BufferSnapshot, anchor Anchor) Point {
	return render_fixture_point(anchor)
}

fn render_fixture_offset(_ &MultiBufferSnapshot, anchor Anchor) int { return int(anchor.id / 10) }

fn render_fixture_map_range(_ &MultiBufferSnapshot, range AnchorRange) ?AnchorRange {
	if range.start.id == 9999 { return none }
	return range
}

fn render_fixture_bindings(_ &Editor, _ Granularity) []KeyBinding {
	return [KeyBinding{ keystrokes: [Keystroke{ key: 'tab' }] }]
}

fn render_fixture_modified_bindings(_ &Editor, _ Granularity) []KeyBinding {
	return [KeyBinding{ keystrokes: [Keystroke{ key: 'tab', modifiers: Modifiers{ control: true } }] }]
}

fn render_fixture_no_bindings(_ &Editor, _ Granularity) []KeyBinding { return []KeyBinding{} }

fn render_fixture_highlight(_ &BufferSnapshot, _ &[]Edit, preview &EditPreview, include_deletions bool) HighlightedText {
	return HighlightedText{
		text:       preview.text.clone()
		highlights: [HighlightSpan{
			start:    0
			end:      preview.text.len
			style_id: if include_deletions {
				u64(11)
			} else {
				u64(12)
			}
		}]
	}
}

fn render_fixture_host() Host {
	return Host{ bindings: render_fixture_bindings, anchor_offset: render_fixture_offset, buffer_anchor_point: render_fixture_buffer_point, map_range_to_buffer: render_fixture_map_range, highlight_edits: render_fixture_highlight }
}

fn render_fixture_context() RenderContext {
	return RenderContext{
		text_bounds:           PixelBounds{ origin: PixelPoint{ x: 10, y: 20 }, size: PixelSize{ width: 400, height: 200 } }
		content_origin:        PixelPoint{ x: 30, y: 40 }
		visible_rows:          RowRange{ start: 0, end: 10 }
		scroll_top:            0
		scroll_bottom:         10
		line_layouts:          []RenderLine{len: 10, init: RenderLine{ id: u64(index), width: 100.0 }}
		line_height:           20
		scroll_pixel_position: PixelPoint{ x: 8, y: 0 }
		newest_selection_head: Point{ row: 4, column: 5 }
		editor_width:          400
		viewport_size:         PixelSize{ width: 600, height: 500 }
		style:                 RenderTextStyle{ buffer_font: 'Test Mono', style_id: 5 }
		theme:                 RenderTheme{ text_color: '#f0f0f0', text_style_id: 7, text_accent: Hsla{ h: 0.2, s: 0.6, l: 0.8 }, editor_background: Hsla{ l: 0.2 }, border: Hsla{ l: 0.3 }, error: Hsla{ h: 0, s: 0.8, l: 0.5 }, error_background: Hsla{ l: 0.1 } }
		platform:              .other
	}
}

fn render_fixture_editor() Editor {
	return Editor{ lifetime: arc.new(NativeResource{}), settings: PredictionSettings{ enabled: true }, providers: [arc.new(Provider{ name: 'fixture' })] }
}

fn render_edit(start u64, end u64, text string) Edit {
	return Edit{ range: AnchorRange{ start: Anchor{ id: start, buffer_id: 1 }, end: Anchor{ id: end, buffer_id: 1 } }, text: arc.new(text) }
}

fn render_has_text(node &RenderNode, text string) bool {
	if node.text == text || node.highlighted.text == text { return true }
	for child in node.children { if render_has_text(&child, text.clone()) { return true } }
	return false
}

fn render_has_icon(node &RenderNode, name string) bool {
	if node.kind == .icon && node.icon == name { return true }
	for child in node.children { if render_has_icon(&child, name.clone()) { return true } }
	return false
}

fn test_render_edit_classification_and_fallback_utf8() {
	host := render_fixture_host()
	snapshot := MultiBufferSnapshot{}
	empty := []Edit{}
	assert all_edits_insertions_or_deletions(&empty, &snapshot, &host)
	insertions := [render_edit(100, 109, 'α'), render_edit(200, 200, '\nβ')]
	assert all_edits_insertions_or_deletions(&insertions, &snapshot, &host)
	reversed_range := [render_edit(200, 100, 'empty-range insertion')]
	assert all_edits_insertions_or_deletions(&reversed_range, &snapshot, &host)
	deletions := [render_edit(100, 200, ''), render_edit(300, 500, '')]
	assert all_edits_insertions_or_deletions(&deletions, &snapshot, &host)
	mixed := [render_edit(100, 100, 'a'), render_edit(200, 300, '')]
	assert !all_edits_insertions_or_deletions(&mixed, &snapshot, &host)
	replacements := [render_edit(100, 200, 'a')]
	assert !all_edits_insertions_or_deletions(&replacements, &snapshot, &host)
	noop := [render_edit(100, 100, '')]
	assert !all_edits_insertions_or_deletions(&noop, &snapshot, &host)
	context := render_fixture_context()
	fallback := edit_prediction_fallback_text(&insertions, &context.theme)
	assert fallback.text == 'α\nβ'
	assert fallback.highlights.len == 2
	assert fallback.highlights[0].start == 0 && fallback.highlights[0].end == 2
	assert fallback.highlights[1].start == 2 && fallback.highlights[1].end == 5
	assert fallback.highlights[0].style.has_color && fallback.highlights[0].style.color == '#f0f0f0'
	assert fallback.highlights[1].style_id == 7
}

fn test_render_first_line_unicode_whitespace_and_highlight_ranges() {
	plain, more := first_line_preview(HighlightedText{ text: '\u00a0\u3000hello\nnext', highlights: [HighlightSpan{ start: 5, end: 15, style_id: 2 }] })
	assert plain.text == 'hello' && more
	assert plain.highlights.len == 1 && plain.highlights[0].start == 0 && plain.highlights[0].end == 5
	highlighted, has_more := first_line_preview(HighlightedText{ text: '  α\nβ', highlights: [HighlightSpan{ start: 1, end: 7, style_id: 3 }] })
	assert highlighted.text == ' α' && has_more
	assert highlighted.highlights[0].start == 0 && highlighted.highlights[0].end == 3
	blank, blank_more := first_line_preview(HighlightedText{ text: '\nrest' })
	assert blank.text == '' && blank_more && blank.highlights.len == 0
	line_cases := ['', 'one\n', 'one\n\n', 'one\r\ntwo']
	expected := [0, 1, 2, 2]
	for index, text in line_cases {
		assert rust_line_count(&text) == expected[index]
	}
}

fn test_render_keybindings_missing_actions_and_provider_icons() {
	editor := render_fixture_editor()
	context := render_fixture_context()
	host := render_fixture_host()
	mut fixture := RenderFixture{}
	plain_key := editor.render_edit_prediction_popover_keystroke(&Keystroke{ key: 'tab' }, .normal, &context, fixture)
	assert plain_key.kind == .key && plain_key.text == 'Tab'
	modified_key := editor.render_edit_prediction_popover_keystroke(&Keystroke{ key: 'k', modifiers: Modifiers{ control: true } }, .muted, &context, fixture)
	assert modified_key.kind == .row && modified_key.children[0].children[0].kind == .modifiers
	assert modified_key.children[0].children[0].style.color.kind == .muted
	assert !render_has_text(&modified_key, 'K')
	mac_base := context.clone()
	mac := RenderContext{ ...mac_base, platform: .mac }
	inline_mac := editor.render_edit_prediction_inline_keystroke(&Keystroke{ key: 'k', modifiers: Modifiers{ control: true } }, .accent, &mac, fixture)
	assert inline_mac.style.gap == rem(0.125)
	assert inline_mac.children[0].children[0].compact_modifiers
	assert inline_mac.children[1].kind == .label && inline_mac.children[1].text == 'k'
	shown := editor.render_edit_prediction_keybind(&context, &host, fixture) or { panic('keybinding omitted') }
	assert shown.children[0].children[0].style.color.kind == .accent
	missing := Host{ ...host, bindings: render_fixture_no_bindings }
	line := editor.render_edit_prediction_line_popover('Accept', none, &context, &missing, fixture)
	assert line.id == 'ep-line-popover' && line.tooltip == .missing_accept_keybinding
	assert line.style.background.value == context.theme.error_background
	assert line.style.border_color.value.a == 0.6
	assert line.children[1].style.strikethrough
	assert render_has_icon(&line, 'ProviderError') && render_has_icon(&line, 'Info')
	tooltip := render_missing_edit_prediction_keybinding_tooltip()
	assert render_has_text(&tooltip, 'Conflict with Accept Keybinding')
	assert tooltip.children[1].children[0].style.button_size == .compact
	dispatch_render_action(&tooltip.children[1].children[0].action, mut fixture)
	dispatch_render_action(&tooltip.children[1].children[1].action, mut fixture)
	assert fixture.actions.len == 2 && fixture.actions[0].kind == .open_keymap_file
	assert fixture.actions[1].url == 'https://zed.dev/docs/completions#edit-predictions-missing-keybinding'
	no_provider := Editor{ lifetime: arc.new(NativeResource{}) }
	icons := no_provider.get_prediction_provider_icons(fixture)
	assert icons.base == 'ZedPredict' && icons.up == 'ZedPredictUp' && icons.down == 'ZedPredictDown' && icons.error == 'ZedPredictError'
	bg := edit_prediction_line_popover_bg_color(&context.theme, fixture)
	border := edit_prediction_callout_popover_border_color(&context.theme, fixture)
	assert bg.l > 0.259 && bg.l < 0.261
	assert border.l > 0.559 && border.l < 0.561
	translucent := RenderTheme{ text_accent: Hsla{ l: 0.8, a: 0.5 }, editor_background: Hsla{ l: 0.2 }, error: Hsla{ a: 0.5 } }
	translucent_bg := edit_prediction_line_popover_bg_color(&translucent, fixture)
	assert translucent_bg.l > 0.229 && translucent_bg.l < 0.231
	mut translucent_node := row()
	apply_missing_keybind_style(mut translucent_node, &translucent)
	assert translucent_node.style.border_color.value.a == 0.3
}

fn test_render_cursor_compact_loading_stale_and_preview() {
	mut editor := render_fixture_editor()
	context := render_fixture_context()
	host := render_fixture_host()
	fixture := RenderFixture{}
	editor.active << PredictionState{ completion: Prediction{ kind: .move_within, target: Anchor{ id: 600 } } }
	editor.preview.released_fast = true
	missing := Host{ ...host, bindings: render_fixture_no_bindings }
	compact := editor.render_edit_prediction_cursor_popover(100, 400, Point{ row: 2 }, &context, &missing, fixture) or { panic('compact missing') }
	assert compact.style.radius.top_left == pixel(0.0)
	assert compact.style.border_color.value == context.theme.error
	assert render_has_icon(&compact, 'ProviderDown') && render_has_text(&compact, 'Hold')
	assert compact.children[1].children[0].style.strikethrough
	assert compact.children[1].tooltip == .missing_accept_keybinding
	editor.active = []PredictionState{}
	pending := editor.render_edit_prediction_cursor_popover(120, 500, Point{}, &context, &host, fixture) or { panic('pending missing') }
	assert pending.style.min_width == pixel(120) && pending.style.max_width == pixel(500)
	assert render_has_text(&pending, '...')
	assert pending.children[0].children[0].animation == RenderAnimation{ enabled: true, seconds: 2, repeat: true, minimum_opacity: 0.4, maximum_opacity: 0.8 }
	assert pending.children[1].style.opacity == 0.4
	editor.stale << PredictionState{ completion: Prediction{ kind: .move_outside, snapshot: BufferSnapshot{ has_file: true, file_path: '/project/model.v' } } }
	refreshing := RenderFixture{ refreshing: true }
	stale := editor.render_edit_prediction_cursor_popover(100, 500, Point{}, &context, &host, refreshing) or { panic('stale missing') }
	assert render_has_text(&stale, 'Jump to model.v')
	still_pending := editor.render_edit_prediction_cursor_popover(100, 500, Point{}, &context, &host, fixture) or { panic('pending stale-state missing') }
	assert render_has_text(&still_pending, '...')
	editor.menu_visible = true
	editor.menu_kind = .completions
	editor.active << PredictionState{ completion: Prediction{ kind: .edit, edits: [render_edit(200, 200, 'x\ny')], edit_preview: [EditPreview{ text: '  x\ny' }] } }
	modified_host := Host{ ...host, bindings: render_fixture_modified_bindings }
	expanded := editor.render_edit_prediction_cursor_popover(100, 500, Point{ row: 5 }, &context, &modified_host, fixture) or { panic('preview missing') }
	assert render_has_text(&expanded, 'Preview') && render_has_text(&expanded, '…')
	assert render_has_text(&expanded, '  x') && render_has_text(&expanded, '3')
	assert render_has_icon(&expanded, 'ArrowUp')
	assert !expanded.children[0].children[0].animation.enabled
	no_provider := Editor{ lifetime: arc.new(NativeResource{}) }
	assert no_provider.render_edit_prediction_cursor_popover(1, 2, Point{}, &context, &host, fixture) == none
	no_jump := Editor{ lifetime: arc.new(NativeResource{}), providers: [arc.new(Provider{ supports_jump: false })] }
	jump := PredictionState{ completion: Prediction{ kind: .move_within, target: Anchor{ id: 200 } } }
	assert no_jump.render_edit_prediction_cursor_popover_preview(&jump, Point{}, &context, &host, fixture) == none
	invalid := PredictionState{ completion: Prediction{ kind: .edit, edits: [render_edit(9999, 9999, 'x')] } }
	assert editor.render_edit_prediction_cursor_popover_preview(&invalid, Point{}, &context, &host, fixture) == none
}

fn test_render_modifier_and_eager_geometry() {
	editor := render_fixture_editor()
	context := render_fixture_context()
	host := render_fixture_host()
	mut fixture := RenderFixture{}
	right := editor.render_edit_prediction_modifier_jump_popover(Point{ row: 2, column: 4 }, &context, &host, mut fixture) or { panic('right flag') }
	assert right.origin == PixelPoint{ x: 52, y: 56 }
	assert right.element.style.items == .start
	assert right.element.children[0].style.border.left == pixel(2)
	assert right.element.children[0].style.radius.bottom_left == pixel(0)
	left := editor.render_edit_prediction_modifier_jump_popover(Point{ row: 2, column: 30 }, &context, &host, mut fixture) or { panic('left flag') }
	assert left.origin == PixelPoint{ x: 184, y: 56 }
	assert left.element.style.items == .end && left.element.children[0].style.border.right == pixel(2)
	scrolled_base := context.clone()
	scrolled := RenderContext{ ...scrolled_base, scroll_pixel_position: PixelPoint{ x: 100 } }
	clamped := editor.render_edit_prediction_modifier_jump_popover(Point{ row: 2 }, &scrolled, &host, mut fixture) or { panic('clamped flag') }
	assert clamped.origin.x == context.content_origin.x
	up := editor.render_edit_prediction_scroll_popover(.top, 'ArrowUp', &context, &host, mut fixture) or { panic('up scroll') }
	down := editor.render_edit_prediction_scroll_popover(.bottom, 'ArrowDown', &context, &host, mut fixture) or { panic('down scroll') }
	assert up.origin == PixelPoint{ x: 62, y: 52 }
	assert down.origin == PixelPoint{ x: 62, y: 204 }
	no_cursor_base := context.clone()
	no_cursor := RenderContext{ ...no_cursor_base, newest_selection_head: none }
	assert editor.render_edit_prediction_scroll_popover(.top, 'ArrowUp', &no_cursor, &host, mut fixture) == none
	viewport_base := context.clone()
	viewport := RenderContext{ ...viewport_base, scroll_top: 2.5, scroll_bottom: 9.5 }
	eager_up := editor.render_edit_prediction_eager_jump_popover(Point{ row: 2 }, &viewport, &host, mut fixture) or { panic('eager up') }
	eager_down := editor.render_edit_prediction_eager_jump_popover(Point{ row: 9 }, &viewport, &host, mut fixture) or { panic('eager down') }
	assert eager_up.origin == PixelPoint{ x: 154, y: 22 }
	assert eager_down.origin == PixelPoint{ x: 154, y: 194 }
	line := editor.render_edit_prediction_end_of_line_popover('Accept', Point{ row: 2 }, &context, &host, mut fixture) or { panic('line') }
	assert line.origin == PixelPoint{ x: 206, y: 80 }
	narrow_base := context.clone()
	narrow := RenderContext{ ...narrow_base, editor_width: 200 }
	below := editor.render_edit_prediction_end_of_line_popover('Accept', Point{ row: 2 }, &narrow, &host, mut fixture) or { panic('below') }
	above := editor.render_edit_prediction_end_of_line_popover('Accept', Point{ row: 9 }, &narrow, &host, mut fixture) or { panic('above') }
	assert below.origin == PixelPoint{ x: 116, y: 102 } && render_has_icon(&below.element, 'ArrowUp')
	assert above.origin == PixelPoint{ x: 116, y: 198 } && render_has_icon(&above.element, 'ArrowDown')
	mut no_pixel := RenderFixture{ missing_pixel: true }
	assert editor.render_edit_prediction_end_of_line_popover('Accept', Point{}, &context, &host, mut no_pixel) == none
}

fn test_render_diff_placement_mask_and_no_fit() {
	editor := render_fixture_editor()
	context := render_fixture_context()
	host := render_fixture_host()
	prediction := Prediction{ kind: .edit, edits: [render_edit(300, 400, 'a\nb')], display_mode: .diff_popover }
	mut fixture := RenderFixture{}
	assert editor.render_edit_prediction_diff_popover(&prediction, &context, &host, mut fixture) == none
	assert fixture.deferred.len == 1
	assert fixture.deferred[0].origin == PixelPoint{ x: 125, y: 80 }
	assert fixture.deferred[0].mask == context.text_bounds && fixture.deferred[0].layer == 1
	assert fixture.deferred[0].element.children[0].style.radius.bottom_right == rem(0.5)
	assert fixture.deferred[0].element.children[1].style.margin.left == pixel(-1)
	assert render_has_text(&fixture.deferred[0].element, 'a\nb')
	narrow_viewport_base := context.clone()
	narrow_viewport := RenderContext{ ...narrow_viewport_base, viewport_size: PixelSize{ width: 200, height: 500 }, right_margin: 20 }
	assert editor.render_edit_prediction_diff_popover(&prediction, &narrow_viewport, &host, mut fixture) == none
	assert fixture.deferred[1].origin == PixelPoint{ x: 19, y: 80 }
	long_lines_base := context.clone()
	long_lines := RenderContext{ ...long_lines_base, line_layouts: []RenderLine{len: 10, init: RenderLine{ width: 500 }}, newest_selection_head: Point{ row: 1 } }
	assert editor.render_edit_prediction_diff_popover(&prediction, &long_lines, &host, mut fixture) == none
	assert fixture.deferred[2].origin == PixelPoint{ x: 21, y: 140 }
	whole_view := Prediction{ kind: .edit, edits: [render_edit(0, 900, 'a\nb')] }
	cursor_context_base := long_lines.clone()
	cursor_context := RenderContext{ ...cursor_context_base, newest_selection_head: Point{ row: 5 } }
	assert editor.render_edit_prediction_diff_popover(&whole_view, &cursor_context, &host, mut fixture) == none
	assert fixture.deferred[3].origin == PixelPoint{ x: 21, y: 100 }
	no_fit_base := long_lines.clone()
	no_fit := RenderContext{ ...no_fit_base, visible_rows: RowRange{ start: 0, end: 2 }, newest_selection_head: Point{} }
	short_edit := Prediction{ kind: .edit, edits: [render_edit(0, 100, 'a\nb')] }
	assert editor.render_edit_prediction_diff_popover(&short_edit, &no_fit, &host, mut fixture) == none
	assert fixture.deferred.len == 4
	hidden := Prediction{ kind: .edit, edits: [render_edit(1200, 1300, 'text')] }
	assert editor.render_edit_prediction_diff_popover(&hidden, &context, &host, mut fixture) == none
	assert fixture.deferred.len == 4
	preview := Prediction{ kind: .edit, edits: [render_edit(300, 400, 'x')], edit_preview: [EditPreview{ text: 'preview' }] }
	missing := Host{ ...host, bindings: render_fixture_no_bindings }
	assert editor.render_edit_prediction_diff_popover(&preview, &context, &missing, mut fixture) == none
	assert fixture.deferred[4].element.children[0].children[0].highlighted.highlights[0].style_id == 12
	assert fixture.deferred[4].element.children[1].tooltip == .missing_accept_keybinding
}

fn test_render_main_dispatch_and_external_jump() {
	mut editor := render_fixture_editor()
	context := render_fixture_context()
	host := render_fixture_host()
	mut fixture := RenderFixture{}
	assert editor.render_edit_prediction_popover(&context, &host, mut fixture) == none
	editor.active << PredictionState{ completion: Prediction{ kind: .move_outside, snapshot: BufferSnapshot{ file_path: '/project/file.v', has_file: true } } }
	outside := editor.render_edit_prediction_popover(&context, &host, mut fixture) or { panic('outside') }
	assert outside.origin == PixelPoint{ x: 280, y: 36 }
	assert render_has_text(&outside.element, 'file.v') && render_has_icon(&outside.element, 'ArrowUpRight')
	editor.minimap = true
	assert editor.render_edit_prediction_popover(&context, &host, mut fixture) == none
	editor.minimap = false
	editor.settings = PredictionSettings{ enabled: true, show_in_menu: true, preview_requires_modifier: true }
	assert editor.render_edit_prediction_popover(&context, &host, mut fixture) == none
	editor.settings = PredictionSettings{ enabled: true, preview_requires_modifier: true }
	editor.active = [PredictionState{ completion: Prediction{ kind: .move_within, target: Anchor{ id: 200 } } }]
	assert editor.render_edit_prediction_popover(&context, &host, mut fixture) == none
	editor.preview.active = true
	flag := editor.render_edit_prediction_popover(&context, &host, mut fixture) or { panic('preview flag') }
	assert flag.element.kind == .column
	editor.preview.active = false
	editor.settings = PredictionSettings{ enabled: true }
	editor.active = [PredictionState{ completion: Prediction{ kind: .edit, display_mode: .inline } }]
	assert editor.render_edit_prediction_popover(&context, &host, mut fixture) == none
	editor.active = [PredictionState{ completion: Prediction{ kind: .edit, display_mode: .tab_accept, edits: [render_edit(200, 200, 'x')] } }]
	tab := editor.render_edit_prediction_popover(&context, &host, mut fixture) or { panic('tab accept') }
	assert render_has_text(&tab.element, 'Accept')
	snapshot_context_base := context.clone()
	snapshot_context := RenderContext{ ...snapshot_context_base, display_snapshot: RenderDisplaySnapshot{ native_id: 1 } }
	snapshot_tab := editor.render_edit_prediction_popover(&snapshot_context, &host, mut fixture) or { panic('snapshot tab accept') }
	assert snapshot_tab.origin == PixelPoint{ x: 206, y: 100 }
	assert editor.edit_prediction_cursor_popover_height() == 30
	untitled := editor.render_edit_prediction_jump_outside_popover(&BufferSnapshot{}, &context, &host, fixture)
	assert render_has_text(&untitled, 'untitled')
}

fn render_fixture_release(id u64) {
	assert id == 73
}

fn retained_render_fixture() (RenderNode, arc.Weak[NativeResource]) {
	owner := arc.new(NativeResource{ id: 73, release: render_fixture_release })
	weak := owner.downgrade()
	editor := render_fixture_editor()
	context := RenderContext{ style: RenderTextStyle{ buffer_font: 'Retained Font'.to_owned(), style_id: 77, native_owners: [owner] } }
	fixture := RenderFixture{}
	node := editor.render_edit_prediction_inline_keystroke(&Keystroke{ key: 'x'.to_owned() }, .accent, &context, fixture)
	return node, weak
}

fn render_owner_alive(weak &arc.Weak[NativeResource]) bool {
	if owner := weak.upgrade() { return owner.get().id == 73 }
	return false
}

fn test_render_tree_retains_native_style_after_source_scope() {
	mut node, weak := retained_render_fixture()
	assert node.text_style.native_owners[0].strong_count() == 1
	assert render_owner_alive(&weak)
	assert node.font_name == 'Retained Font'
	assert node.text_style.style_id == 77 && node.text_style.native_owners[0].get().id == 73
	assert node.children[1].text == 'x'
	mut fixture := RenderFixture{}
	fixture.defer_draw(node, PixelPoint{ x: 1, y: 2 }, 1, PixelBounds{})
	assert render_owner_alive(&weak)
	assert fixture.deferred[0].element.font_name == 'Retained Font'
	fixture.deferred = []DeferredRenderFixture{}
	assert weak.upgrade() == none
}
