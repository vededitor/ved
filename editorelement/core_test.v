module editorelement

fn root_fixture() ElementContext {
	mut cx := ElementContext{
		editor:        EditorState{ id: 1, wrap_width: f32(144), style: EditorStyle{} }
		metrics:       FontMetrics{ available: true }
		window_bounds: Bounds{ size: PixelSize{800, 600} }
		content_mask:  Bounds{ size: PixelSize{800, 600} }
		frame:         FrameHost{ empty: true, snapshot: FrameSnapshot{ position: PositionSnapshot{ line_lengths: [0] }, rows: [LayoutRowInfo{ buffer_id: u64(1), buffer_row: 0, wrapped_buffer_row: 0, multibuffer_row: 0 }] } }
	}
	cx.geometry.settings.show = .never
	cx.geometry.minimap_settings.show = .never
	cx.layout.settings.line_numbers = false
	for text in ['→', '·'] {
		runs := [TextRun{ len: text.len, font_id: 0 }]
		cx.text.shaping_samples << ShapingSample{ text: text.clone(), font_size: 7, runs: runs.clone(), line: ShapedLine{ text: text.clone(), len: text.len, width: 4, font_size: 7, runs: runs.clone(), glyphs: [TextGlyph{ index: 0, x: 0, advance: 4 }] } }
	}
	return cx
}

fn test_wrap_modes_share_exact_full_and_auto_height_rules() {
	assert calculate_wrap_width(SoftWrap{ kind: .git_diff }, 50, 7) == none
	assert calculate_wrap_width(SoftWrap{ kind: .none }, 50, 7) == ?f32(3584)
	assert calculate_wrap_width(SoftWrap{ kind: .editor_width }, 123.25, 7) == ?f32(123.25)
	assert calculate_wrap_width(SoftWrap{ kind: .bounded, column: 10 }, 200, 7.25) == ?f32(73)
	assert calculate_wrap_width(SoftWrap{ kind: .bounded, column: 10 }, 40, 7.25) == ?f32(40)
}

fn test_auto_height_uses_new_snapshot_after_wrap_and_requires_definite_width() {
	mut cx := root_fixture()
	assert compute_auto_height_layout(1, none, KnownDimensions{}, none, mut cx) == none
	assert compute_auto_height_layout(1, none, KnownDimensions{ width: 100, height: 31 }, none, mut cx) == ?PixelSize(PixelSize{100, 31})
	cx.editor.wrap_width = f32(20)
	cx.frame.snapshot.max_point = DisplayPoint{10, 0}
	cx.frame.updates = [SnapshotUpdate{ kind: 'wrap_width', snapshot: FrameSnapshot{ max_point: DisplayPoint{2, 0} } }]
	measured := compute_auto_height_layout(2, 4, KnownDimensions{ width: 100 }, none, mut cx) or { panic('expected supplied reflow result') }
	assert measured == PixelSize{100, 60}
	assert cx.editor.wrap_width == ?f32(84)
	assert cx.frame.updates.len == 0
}

fn test_action_registration_uses_live_read_only_and_multibuffer_state() {
	mut cx := root_fixture()
	cx.editor.read_only = true
	cx.editor.singleton = false
	cx.editor.availability = ActionAvailability{ read_only: false, multibuffer: false, pending_inline_input: true, lsp_data: false }
	e := EditorElement.new(1, EditorStyle{})
	e.register_actions(mut cx)
	handlers := cx.editor.bindings.map(it.handler)
	assert 'copy' in handlers
	assert 'reload_file' in handlers
	assert 'expand_excerpts' in handlers
	assert 'confirm_inline_input' in handlers
	assert 'newline' !in handlers
	assert 'format' !in handlers
	assert 'handle_input' !in handlers
	assert 'open_definition_locations' !in handlers
}

fn test_action_bubble_filter_optional_task_propagation_and_empty_input() {
	mut cx := root_fixture()
	e := EditorElement.new(1, EditorStyle{})
	e.register_actions(mut cx)
	format := cx.editor.bindings.filter(it.handler == 'format')[0].clone()
	input := cx.editor.bindings.filter(it.handler == 'handle_input')[0].clone()
	start := cx.effects.len
	e.dispatch_action(ActionEvent{ registration_id: format.id, phase: .capture }, mut cx)
	e.dispatch_action(ActionEvent{ registration_id: input.id, text: '' }, mut cx)
	assert cx.effects.len == start
	e.dispatch_action(ActionEvent{ registration_id: format.id }, mut cx)
	id := cx.effects.last().id
	assert id in cx.editor.pending_actions
	e.complete_action(id, ActionReply{ has_task: false }, mut cx)
	assert cx.effects.last().kind == 'event.propagate'
	count := cx.effects.len
	e.complete_action(id, ActionReply{ has_task: true, task_id: 99 }, mut cx)
	assert cx.effects.len == count
}

fn test_modifier_events_keep_captured_map_and_refresh_inlays_before_hover_exit() {
	mut cx := root_fixture()
	e := EditorElement.new(1, EditorStyle{})
	layout := EditorLayout{ position_map: PositionMap{ text_hitbox: Hitbox{ bounds: Bounds{ size: PixelSize{90, 20} } } } }
	e.register_key_listeners(&layout, mut cx)
	id := cx.effects.last().id
	cx.editor.inlay_toggle_modifiers = Modifiers{ alt: true }
	cx.editor.hover_focused = true
	for _ in 0 .. 2 { e.dispatch_modifiers_changed(id, Modifiers{ alt: true }, .bubble, mut cx) }
	assert cx.effects.filter(it.kind == 'editor.refresh_inlay_hints').len == 2
	assert cx.effects.filter(it.kind == 'editor.handle_modifiers_changed').len == 0
	assert id in cx.editor.key_callbacks
	cx.editor.hover_focused = false
	e.dispatch_modifiers_changed(id, Modifiers{}, .bubble, mut cx)
	assert cx.effects.last().kind == 'editor.handle_modifiers_changed'
	assert cx.effects.last().bounds.size.width == 90
}

fn test_prepaint_clips_parent_visible_rows_and_restores_scoped_state() {
	mut cx := root_fixture()
	cx.frame.snapshot.max_point = DisplayPoint{9, 0}
	cx.frame.snapshot.position.line_lengths = []int{len: 10}
	cx.frame.snapshot.rows = []LayoutRowInfo{len: 10}
	cx.content_mask = Bounds{ origin: PixelPoint{0, 40}, size: PixelSize{160, 40} }
	mut e := EditorElement.new(1, EditorStyle{})
	mut state := EditorRequestLayoutState{}
	layout := e.prepaint(Bounds{ size: PixelSize{160, 200} }, mut state, mut cx)
	assert layout.visible_display_row_range == RowRange{2, 4}
	assert layout.position_map.scroll_position.y == 0
	assert state.prepaint_depth == 0
	assert cx.rem_size == 16
	assert cx.content_mask.origin.y == 40
}

fn test_missing_native_metrics_keeps_frame_pending_without_leaking_guard() {
	mut cx := root_fixture()
	cx.metrics.available = false
	mut e := EditorElement.new(1, EditorStyle{})
	mut state := EditorRequestLayoutState{}
	mut layout := e.prepaint(Bounds{ size: PixelSize{160, 60} }, mut state, mut cx)
	assert !layout.ready
	assert state.prepaint_depth == 0
	e.paint(mut layout, mut cx)
	assert cx.paint_commands.len == 0
	assert cx.effects.last().kind == 'element.frame_pending'
}

fn test_complete_empty_frame_runs_paint_lifecycle_and_keeps_owned_snapshots() {
	mut cx := root_fixture()
	mut e := EditorElement.new(1, EditorStyle{})
	mut state := EditorRequestLayoutState{}
	for _ in 0 .. 2 {
		mut layout := e.prepaint(Bounds{ size: PixelSize{160, 60} }, mut state, mut cx)
		assert layout.ready
		assert layout.position_map.line_layouts.len == 1
		e.paint(mut layout, mut cx)
		assert layout.ready
		assert cx.editor.last_position_map != none
		assert cx.editor.style != none
		assert cx.text.shaping_samples.len == 2
		assert state.prepaint_depth == 0
	}
	assert cx.paint_commands.filter(it.kind == 'fill').len >= 4
	assert cx.editor.bindings.len > 250
}

fn test_missing_late_shape_keeps_previous_complete_geometry() {
	mut cx := root_fixture()
	mut e := EditorElement.new(1, EditorStyle{})
	mut state := EditorRequestLayoutState{}
	first := e.prepaint(Bounds{ size: PixelSize{160, 60} }, mut state, mut cx)
	assert first.ready
	cx.frame.space_symbol = '?'
	cx.editor.wrap_width = f32(184)
	cx.paint(PaintCommand{ kind: 'existing_frame' })
	second := e.prepaint(Bounds{ size: PixelSize{200, 80} }, mut state, mut cx)
	assert !second.ready
	previous := (&cx.editor).last_position_map or { panic('previous frame was lost') }
	assert previous.size == PixelSize{160, 60}
	assert cx.paint_commands.len == 1
	assert cx.paint_commands[0].kind == 'existing_frame'
	assert cx.text.shape_requests.len > 0
	assert state.prepaint_depth == 0
}

fn test_switching_to_minimap_releases_previous_action_and_key_listeners() {
	mut cx := root_fixture()
	mut e := EditorElement.new(1, EditorStyle{})
	mut state := EditorRequestLayoutState{}
	mut first := e.prepaint(Bounds{ size: PixelSize{160, 60} }, mut state, mut cx)
	e.paint(mut first, mut cx)
	assert first.ready
	assert cx.editor.bindings.len > 250
	assert cx.editor.key_callbacks.len > 0
	cx.editor.mode = .minimap
	mut second := e.prepaint(Bounds{ size: PixelSize{160, 60} }, mut state, mut cx)
	e.paint(mut second, mut cx)
	assert second.ready
	assert cx.editor.bindings.len == 0
	assert cx.editor.key_callbacks.len == 0
}

fn test_prepaint_guard_limits_nested_reflows_and_releases_each_depth() {
	mut state := EditorRequestLayoutState{}
	mut guards := []EditorPrepaintGuard{}
	for depth in 1 .. 6 {
		guards << state.increment_prepaint_depth()
		assert state.prepaint_depth == depth
		assert state.has_remaining_prepaint_depth() == (depth < 5)
	}
	for i := guards.len - 1; i >= 0; i-- {
		guards[i].drop(mut state)
		assert state.prepaint_depth == i
		guards[i].drop(mut state)
		assert state.prepaint_depth == i
	}
}

fn test_pending_placeholder_shaping_keeps_the_editor_placeholder_snapshot() {
	mut cx := root_fixture()
	cx.frame.placeholder = 'native placeholder'
	mut e := EditorElement.new(1, EditorStyle{})
	mut state := EditorRequestLayoutState{}
	for _ in 0 .. 2 {
		layout := e.prepaint(Bounds{ size: PixelSize{160, 60} }, mut state, mut cx)
		assert !layout.ready
		assert (&cx.frame).placeholder == ?string('native placeholder')
		assert cx.text.shape_requests.last().text == 'native placeholder'
	}
}
