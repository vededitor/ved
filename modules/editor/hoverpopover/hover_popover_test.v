// SPDX-License-Identifier: GPL-3.0-or-later
// vtest vflags: -ownership -enable-globals -nocache -no-parallel
module hoverpopover

__global fixture_serial = u64(100)
__global fixture_releases = 0
__global fixture_live = 0
__global fixture_active = map[u64]NativeKind{}
__global fixture_timers = []TimerKind{}
__global fixture_delays = []u64{}
__global fixture_markdown_texts = []string{}
__global fixture_effects = []EffectKind{}
__global fixture_rows = []u32{}
__global fixture_debugger_menu = false
__global fixture_nav = []DebuggerAction{}

fn fixture_release(_ NativeKind, id u64) {
	fixture_releases++
	fixture_live--
	fixture_active.delete(id)
}

fn fixture_handle(kind NativeKind) NativeHandle {
	fixture_serial++
	fixture_live++
	fixture_active[fixture_serial] = kind
	return new_native_handle(fixture_serial, kind, fixture_release)
}

fn fixture_languages(_ &NativeHandle) ![]NativeHandle {
	return [fixture_handle(.language_registry)]
}

fn fixture_map(_ &BufferSnapshot, range AnchorRange) ?AnchorRange { return range }

fn fixture_buffer(_ &BufferSnapshot, anchor Anchor) !HoverTarget {
	return HoverTarget{ buffer: fixture_handle(.buffer), position: Anchor{ ...anchor, offset: anchor.offset + 10 } }
}

fn fixture_schedule(request &TimerRequest) !NativeHandle {
	fixture_timers << request.kind
	fixture_delays << request.delay_ms
	return fixture_handle(.timer)
}

fn fixture_semantics(request &SemanticQuery) !SemanticRequests {
	assert weak_alive(&request.editor)
	assert request.anchor.buffer_id == 1
	assert request.anchor.offset == request.source_anchor.offset + 10
	return SemanticRequests{ hover: [fixture_handle(.request)], debugger: [fixture_handle(.request)] }
}

fn fixture_links(_ &SemanticQuery) ![]NativeHandle { return [fixture_handle(.request)] }

fn fixture_markdown(request &MarkdownRequest) !NativeHandle {
	fixture_markdown_texts << request.text.clone()
	return fixture_handle(.markdown)
}

fn fixture_observe(_ &NativeHandle) !NativeHandle { return fixture_handle(.subscription) }

fn fixture_diagnostic(request &DiagnosticRequest) !NativeHandle {
	assert request.group.len > 0
	return fixture_handle(.markdown)
}

fn fixture_debugger(request &DebuggerBuild) ![]NativeHandle {
	if request.response.data.len == 0 { return []NativeHandle{} }
	return [fixture_handle(.debugger)]
}

fn fixture_facts(_ &NativeHandle) !DebuggerFacts {
	return DebuggerFacts{ has_menu: fixture_debugger_menu, menu_focused: fixture_debugger_menu, content_width: f32(500), selected_row_bounds: Bounds{ origin: PixelPoint{ y: 130 }, size: PixelSize{ height: 20 } } }
}

fn fixture_focused(_ &NativeHandle) !bool { return false }

fn fixture_action(_ &NativeHandle, action DebuggerAction) ! { fixture_nav << action }

fn fixture_display(_ &BufferSnapshot, anchor Anchor) !DisplayPoint {
	return DisplayPoint{ row: anchor.offset, column: 3 }
}

fn fixture_move(point DisplayPoint, delta int) !DisplayPoint {
	return DisplayPoint{ row: point.row + delta, column: point.column }
}

fn fixture_effect(effect &Effect) ! {
	fixture_effects << effect.kind
	if effect.kind == .select_file_row { fixture_rows << effect.row }
}

fn fixture_open(request &OpenFileRequest) !NativeHandle {
	assert request.visible_none
	return fixture_handle(.request)
}

fn fixture_invisible(character rune) !bool { return character == rune(0x200b) }

fn fixture_editor() Editor {
	return Editor{
		owner:             fixture_handle(.editor)
		project:           [fixture_handle(.project)]
		provider:          [fixture_handle(.provider)]
		language_registry: [fixture_handle(.language_registry)]
		snapshot:          BufferSnapshot{
			text:        'alpha beta'
			buffers:     [u64(1)]
			word_ranges: [
				OffsetRange{ end: 5 },
				OffsetRange{ start: 6, end: 10 },
			]
		}
		selection_head:    Anchor{ offset: 2, buffer_id: 1 }
		settings:          Settings{ hover_popover_delay: 301 }
		host:              Host{ project_languages: fixture_languages, to_multibuffer_range: fixture_map, acquire_target: fixture_buffer, schedule: fixture_schedule, semantics: fixture_semantics, document_links: fixture_links, markdown: fixture_markdown, observe: fixture_observe, diagnostic: fixture_diagnostic, build_debugger: fixture_debugger, debugger_facts: fixture_facts, markdown_focused: fixture_focused, debugger_action: fixture_action, to_display_point: fixture_display, move_display_rows: fixture_move, apply_effect: fixture_effect, open_file: fixture_open, is_invisible: fixture_invisible }
	}
}

fn fixture_result(text string) []HoverResult {
	return [HoverResult{ contents: [HoverBlock{ text: text, kind: .markdown }], language: ['V'] }]
}

fn show_completed(mut editor Editor, keyboard bool) {
	token := show_hover(mut editor, editor.selection_head, keyboard) or { panic('hover did not start') }
	if !keyboard {
		assert hover_timer_elapsed(mut editor, token, .hover_start)
		assert hover_timer_elapsed(mut editor, token, .hover_display)
	}
	assert complete_debugger_hover(mut editor, token, []DebuggerResponse{})
	assert complete_semantic_hover(mut editor, token, fixture_result('documentation'))
	assert complete_document_links(mut editor, token, []DocumentLink{})
}

fn consume_text(text string) int { return text.len }

fn test_markdown_budget_unicode_and_balanced_fences() {
	owned_source := 'prefix copied independently'.to_owned()
	owned_prefix := truncated_to_byte_budget(&owned_source, 6)
	assert consume_text(owned_source) == 27
	assert owned_prefix == 'prefix'
	blocks := [HoverBlock{ text: '\u00a0\u2003alpha\u2003\u00a0' }, HoverBlock{ text: '\u2003' },
		HoverBlock{ text: ' beta ' }]
	assert combine_hover_blocks(&blocks) == 'alpha\n\nbeta'
	assert combine_hover_blocks_with_budget(&blocks, 12) == 'alpha\n\nbeta'
	fence_text := 'a```b'
	assert wrapping_code_fence(&fence_text) == '````'
	code := [HoverBlock{ text: 'ok', kind: .code, language: 'r`u\nst\r' }]
	assert combine_hover_blocks(&code) == '```rust\nok\n```'
	unicode_text := 'é日x'
	assert truncated_to_byte_budget(&unicode_text, 4) == 'é'
	markdown := '```rust\nabcdefghijk\n```'
	truncated := truncate_hover_markdown(&markdown, 18)
	assert truncated.len <= 18
	assert unclosed_code_fence(&truncated) == none
	bad_fence := '    ```'
	assert parse_code_fence(&bad_fence) == none
	tilde := '~~~ x\ntext\n~~~~\n'
	assert unclosed_code_fence(&tilde) == none
	full := [HoverBlock{ text: 'é'.repeat(60_000), kind: .plain_text }]
	assert combine_hover_blocks(&full).len <= max_hover_bytes
}

fn test_file_links_decode_once_and_scan_fragment() {
	link := 'file:///tmp/a%2520b%20c#L12,4-16,1'
	file := parse_file_link(&link) or { panic('file URL rejected') }
	assert file.path == '/tmp/a%20b c'
	assert file.fragment == ['L12,4-16,1']
	assert fragment_row(&file.fragment[0]) == ?u32(11)
	zero := 'L0'
	assert fragment_row(&zero) == none
	non_file := 'https://example.com/x'
	assert parse_file_link(&non_file) == none
	mut editor := fixture_editor()
	editor.workspace << fixture_handle(.workspace)
	before := fixture_rows.len
	open_markdown_url(mut editor, link.clone())
	assert editor.open_tasks.len == 1
	token := editor.open_tasks[0].token
	opened := [fixture_handle(.editor)]
	complete_open_file(mut editor, token, &opened)
	assert fixture_rows.len == before + 1 && fixture_rows.last() == 11
	assert editor.open_tasks.len == 0
}

fn test_fallback_ranges_edit_and_syntax_version_invalidation() {
	snapshot := BufferSnapshot{
		text:               'alpha + beta '
		buffers:            [u64(1)]
		word_ranges:        [
			OffsetRange{ end: 5 },
			OffsetRange{ start: 8, end: 12 },
		]
		punctuation_ranges: [OffsetRange{ start: 6, end: 7 }]
	}
	anchor := Anchor{ offset: 2, buffer_id: 1 }
	range := fallback_hover_range(&snapshot, anchor)
	assert range.start.offset == 0 && range.end.offset == 5
	assert fallback_hover_range(&snapshot, Anchor{ offset: 6, buffer_id: 1 }).start.offset == 6
	assert fallback_hover_range(&snapshot, Anchor{ offset: 13, buffer_id: 1 }).start.offset == 13
	mut editor := fixture_editor()
	show_completed(mut editor, false)
	copy := editor.snapshot.clone()
	assert same_info_hover(mut editor, &copy, Anchor{ offset: 5, buffer_id: 1 })
	edited := BufferSnapshot{ ...copy, edit_count: 1 }
	assert !same_info_hover(mut editor, &edited, Anchor{ offset: 2, buffer_id: 1 })
}

fn test_delays_request_order_replacement_and_stale_completion() {
	mut editor := fixture_editor()
	first := show_hover(mut editor, editor.selection_head, false) or { panic('missing task') }
	assert !editor.hover_state.info_task[0].started
	assert fixture_delays.last() == 151
	assert hover_timer_elapsed(mut editor, first, .hover_start)
	assert fixture_delays.last() == 150
	assert complete_semantic_hover(mut editor, first, fixture_result('early'))
	assert !visible(&editor.hover_state)
	assert hover_timer_elapsed(mut editor, first, .hover_display)
	assert !visible(&editor.hover_state)
	assert complete_debugger_hover(mut editor, first, []DebuggerResponse{})
	assert !visible(&editor.hover_state)
	assert editor.hover_state.info_task[0].links_started
	assert complete_document_links(mut editor, first, []DocumentLink{})
	assert visible(&editor.hover_state)
	assert editor.hover_state.info_task.len == 0
	hide_hover(mut editor)
	old := show_hover(mut editor, editor.selection_head, false) or { panic('missing old task') }
	fresh := show_hover(mut editor, Anchor{ offset: 8, buffer_id: 1 }, false) or { panic('missing fresh task') }
	assert old != fresh
	assert !complete_semantic_hover(mut editor, old, fixture_result('stale'))
	assert !hover_timer_elapsed(mut editor, old, .hover_start)
	hide_hover(mut editor)
	assert !hover_timer_elapsed(mut editor, fresh, .hover_start)
}

fn test_debugger_first_late_docs_shared_grace_and_navigation() {
	mut editor := fixture_editor()
	token := show_hover(mut editor, editor.selection_head, true) or { panic('missing task') }
	assert complete_debugger_hover(mut editor, token, [DebuggerResponse{ data: [u8(1)] }])
	assert is_single_debugger_hover(&editor.hover_state)
	assert editor.hover_state.info_task.len == 1
	assert complete_semantic_hover(mut editor, token, fixture_result('late docs'))
	assert editor.hover_state.info_popovers.len == 2
	assert editor.hover_state.info_task.len == 0
	assert keyboard_debugger_hover_active(&editor.hover_state)
	set_bounds(&editor.hover_state.info_popovers[0].cells, Bounds{ size: PixelSize{ width: 20, height: 20 } })
	assert last_bounds(&editor.hover_state.info_popovers[1].cells) == none
	set_viewport_bounds(&editor.hover_state.info_popovers[0].cells, Bounds{ size: PixelSize{ width: 100, height: 100 } })
	debugger_hover_select_next(mut editor)
	assert fixture_nav.last() == .next
	assert scroll_offset(&editor.hover_state.info_popovers[0].cells).y == -50
	popover := render_info_popover(&editor.hover_state.info_popovers[1], PixelSize{ width: 300, height: 200 }, &editor.owner, &editor.host, &editor.theme) or { panic(err) }
	assert popover_left_mouse_down(&popover)
	assert !keyboard_grace(&editor.hover_state.info_popovers[0].cells)
	assert !keyboard_grace(&editor.hover_state.info_popovers[1].cells)
}

fn test_sticky_distance_timers_menu_and_render_clamp() {
	mut editor := fixture_editor()
	show_completed(mut editor, false)
	set_bounds(&editor.hover_state.info_popovers[0].cells, Bounds{ origin: PixelPoint{ x: 100, y: 100 }, size: PixelSize{ width: 40, height: 40 } })
	assert is_mouse_getting_closer(mut editor.hover_state, PixelPoint{ x: 80, y: 110 })
	assert !is_mouse_getting_closer(mut editor.hover_state, PixelPoint{ x: 70, y: 110 })
	hover_at(mut editor, none, PixelPoint{ x: 80, y: 110 })
	first := editor.hover_state.hiding_delay_task[0].token
	hover_at(mut editor, none, PixelPoint{ x: 60, y: 110 })
	assert editor.hover_state.hiding_delay_task[0].token == first
	hover_at(mut editor, none, PixelPoint{ x: 90, y: 110 })
	second := editor.hover_state.hiding_delay_task[0].token
	assert second != first
	assert !finish_hiding_delay(mut editor, first)
	rendered := render_hover_state(mut editor, RowRange{ start: 5, end: 8 }, PixelSize{ width: 200, height: 100 }) or { panic('render missing') }
	assert rendered.point.row == 5
	assert rendered.elements.len == 1
	assert rendered.elements[0].code_copy_button_hidden
	assert popover_mouse_move(mut editor, &rendered.elements[0])
	assert editor.hover_state.hiding_delay_task.len == 0
	assert editor.hover_state.closest_mouse_distance == ?f32(0)
}

fn test_diagnostic_selection_debugger_precedence_and_inlay_ranges() {
	mut editor := fixture_editor()
	base := editor.snapshot.clone()
	editor.snapshot = BufferSnapshot{
		...base
		diagnostics: [
			Diagnostic{ buffer_id: 1, group_id: 1, range: AnchorRange{ start: Anchor{ buffer_id: 1 }, end: Anchor{ offset: 5, buffer_id: 1 } }, message: 'wide' },
			Diagnostic{ buffer_id: 1, group_id: 2, range: AnchorRange{ start: Anchor{ offset: 1, buffer_id: 1 }, end: Anchor{ offset: 3, buffer_id: 1 } }, message: 'specific', severity: .warning },
		]
	}
	token := show_hover(mut editor, editor.selection_head, true) or { panic('missing task') }
	assert editor.hover_state.diagnostic_popover.len == 1
	assert editor.hover_state.diagnostic_popover[0].local_diagnostic.message == 'specific'
	assert complete_debugger_hover(mut editor, token, [DebuggerResponse{ data: [u8(1)] }])
	assert editor.hover_state.diagnostic_popover.len == 0
	hide_hover(mut editor)
	parts := [InlayHintLabelPart{ value: 'é' }, InlayHintLabelPart{ value: 'xyz' }]
	part := find_hovered_hint_part(parts, 2) or { panic('part missing') }
	assert part.part.value == 'xyz' && part.range == OffsetRange{ start: 2, end: 5 }
	inlay := InlayHover{ range: InlayHighlight{ inlay_position: Anchor{ offset: 1, buffer_id: 1 }, inlay_id: 9, range: OffsetRange{ end: 2 } }, tooltip: HoverBlock{ text: 'inlay help' } }
	inlay_token := hover_at_inlay(mut editor, inlay) or { panic('inlay missing') }
	assert finish_inlay_delay(mut editor, inlay_token)
	assert editor.hover_state.info_popovers[0].symbol_range.kind == .inlay
	assert editor.hover_state.info_popovers[0].anchor == none
	assert !finish_inlay_delay(mut editor, inlay_token)
}

fn check_scoped_clone(owner &NativeHandle) {
	copy := clone_handle(owner)
	assert strong_count(owner) == 2
	assert copy.id == owner.id
}

fn expired_weak() WeakHandle {
	owner := fixture_handle(.editor)
	return downgrade_handle(&owner)
}

fn lifecycle_scope() {
	owner := fixture_handle(.editor)
	check_scoped_clone(&owner)
	assert strong_count(&owner) == 1
	mut editor := fixture_editor()
	project := downgrade_handle(&editor.project[0])
	provider := downgrade_handle(&editor.provider[0])
	show_hover(mut editor, editor.selection_head, false) or { panic('missing hover') }
	buffer := downgrade_handle(&editor.hover_state.info_task[0].query.target.buffer)
	editor.project.clear()
	editor.provider.clear()
	assert !weak_alive(&project), 'hover captured project strongly instead of WeakEntity'
	assert weak_alive(&provider), 'hover failed to retain provider'
	assert weak_alive(&buffer), 'hover failed to retain buffer'
	hide_hover(mut editor)
	assert !weak_alive(&provider), 'cancelled hover retained provider'
	assert !weak_alive(&buffer), 'cancelled hover retained buffer'
}

fn test_native_ownership_scope_cancellation_and_weak_expiry() {
	before := fixture_live
	assert before == 0, 'previous regression leaked native resources: ${before}'
	lifecycle_scope()
	assert fixture_live == before, 'native resources leaked across scope: ${fixture_live - before}'
	weak := expired_weak()
	assert !weak_alive(&weak)
}
