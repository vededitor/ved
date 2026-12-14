module predictioncontextview

import sync.arc

struct TestState implements Drop {
	store     arc.Arc[Store]
	cancelled arc.Atomic[int]
mut:
	listeners     []DebugListener
	tasks         []PopulateTask
	related       []RelatedFile
	paths         []PathKey
	range_starts  []u32
	blocks        []Block
	focused       []u64
	next_buffer   u64 = 10
	clears        int
	moved         int
	notifications int
}

fn (mut state TestState) drop() {
	state.store.drop()
	state.cancelled.drop()
	for state.listeners.len > 0 { drop_owned(state.listeners.pop()) }
	for state.tasks.len > 0 { drop_owned(state.tasks.pop()) }
	for state.related.len > 0 { drop_owned(state.related.pop()) }
	for state.blocks.len > 0 { drop_owned(state.blocks.pop()) }
	unsafe {
		state.listeners.free()
		state.tasks.free()
		state.related.free()
		state.blocks.free()
		state.paths.free()
		state.range_starts.free()
		state.focused.free()
	}
}

struct TestHost {
	state arc.Arc[TestState]
}

fn new_host() TestHost {
	return TestHost{ state: arc.new(TestState{ store: arc.new(Store{ id: 9 }), cancelled: arc.new_atomic(0) }) }
}

struct Cancellation {
	count arc.Atomic[int]
}

fn (mut counter Cancellation) cancel() { counter.count.add(1) }

fn (host &TestHost) global_store(_ &arc.Arc[Client], _ &arc.Arc[UserStore]) !arc.Arc[Store] {
	return host.state.get().store.clone()
}

fn (_ &TestHost) new_focus_handle() !arc.Arc[FocusState] { return arc.new(FocusState{ id: 1 }) }

fn (host &TestHost) subscribe_debug(_ &arc.Arc[Store], _ &arc.Arc[Project], listener DebugListener) !UpdateTask {
	mut state := unsafe { host.state.get() }
	state.listeners << listener
	return update_task(Cancellation{ count: state.cancelled.clone() })
}

fn (host &TestHost) new_multibuffer(read_only bool) !arc.Arc[MultiBuffer] {
	assert read_only
	mut state := unsafe { host.state.get() }
	state.next_buffer++
	return arc.new(MultiBuffer{ id: state.next_buffer, read_only: read_only })
}

fn (_ &TestHost) new_editor(buffer arc.Arc[MultiBuffer], project arc.Arc[Project]) !arc.Arc[Editor] {
	id := buffer.get().id
	return arc.new(Editor{ id: id, focus: arc.new(FocusState{ id: id + 100 }), buffer: buffer, project: project })
}

fn (host &TestHost) related_files(_ &arc.Arc[Store], _ &arc.Arc[Project]) ![]RelatedFile {
	mut state := unsafe { host.state.get() }
	mut files := []RelatedFile{}
	for state.related.len > 0 { files << state.related.pop_left() }
	return files
}

fn (host &TestHost) schedule(task PopulateTask) ! {
	mut state := unsafe { host.state.get() }
	state.tasks << task
}

fn (_ &TestHost) buffer_path_key(buffer &arc.Arc[Buffer]) !PathKey {
	return PathKey{ kind: .buffer, buffer_id: buffer.get().id }
}

fn (host &TestHost) clear_multibuffer(_ &arc.Arc[MultiBuffer]) ! {
	mut state := unsafe { host.state.get() }
	state.clears++
}

fn (host &TestHost) set_excerpts(_ &arc.Arc[MultiBuffer], path PathKey, source arc.Arc[Buffer], ranges []PointRange, context_lines uint) ! {
	assert context_lines == 0
	mut state := unsafe { host.state.get() }
	state.paths << path
	for i in 0 .. ranges.len { state.range_starts << ranges[i].start_row }
	mut owner := source
	owner.drop()
}

fn (_ &TestHost) anchor_range_inside(_ &arc.Arc[Buffer], range PointRange) !TextAnchorRange {
	return TextAnchorRange{ start: Anchor{ token: range.start_row }, end: Anchor{ token: range.end_row } }
}

fn (_ &TestHost) anchor_in_buffer(_ &arc.Arc[MultiBuffer], anchor Anchor) !AnchorLookup {
	if anchor.token == 99 { return AnchorLookup{} }
	return AnchorLookup{ values: [Anchor{ token: anchor.token * 10 }] }
}

fn (host &TestHost) insert_blocks(_ &arc.Arc[Editor], blocks []Block) ! {
	mut state := unsafe { host.state.get() }
	for i in 0 .. blocks.len {
		state.blocks << Block{ anchor: blocks[i].anchor.clone(), label: blocks[i].label.clone(), height: blocks[i].height, style: blocks[i].style, priority: blocks[i].priority }
	}
}

fn (host &TestHost) move_to_beginning(_ &arc.Arc[Editor]) ! {
	mut state := unsafe { host.state.get() }
	state.moved++
}

fn (host &TestHost) notify(_ &arc.Arc[ViewState]) ! {
	mut state := unsafe { host.state.get() }
	state.notifications++
}

fn (host &TestHost) focus(focus arc.Arc[FocusState]) ! {
	mut state := unsafe { host.state.get() }
	state.focused << focus.get().id
	mut owner := focus
	owner.drop()
}

fn (_ &TestHost) render(_ ViewRender) ! {}

fn new_view(host &TestHost) EditPredictionContextView {
	client := arc.new(Client{ id: 2 })
	users := arc.new(UserStore{ id: 3 })
	return new_context_view(arc.new(Project{ entity_id: 7 }), &client, &users, host) or { panic(err) }
}

fn start(view &EditPredictionContextView, time u64, host &TestHost) {
	view.handle_store_event(RetrievalStarted{ project_entity_id: 7, timestamp_ns: time }, host) or { panic(err) }
}

fn finish(view &EditPredictionContextView, time u64, host &TestHost) {
	view.handle_store_event(RetrievalFinished{ project_entity_id: 7, timestamp_ns: time }, host) or { panic(err) }
}

fn drain_tasks(host &TestHost) {
	mut state := unsafe { host.state.get() }
	for state.tasks.len > 0 {
		task := state.tasks.pop_left()
		task.run(host) or { panic(err) }
	}
}

fn test_event_filter_pending_replacement_and_empty_view() {
	host := new_host()
	view := new_view(&host)
	assert view.render().empty_message == 'No retrieval runs yet'
	assert view.focus_handle().get().id == 1
	assert view.tab_content_text() == 'Edit Prediction Context'
	assert view.buffer_kind() == .multibuffer
	assert view.act_as_type(.editor, &view) == none
	assert view.act_as_type(.other, &view) == none
	view.handle_store_event(RetrievalStarted{ project_entity_id: 8, timestamp_ns: 1 }, &host) or { panic(err) }
	view.handle_store_event(PredictionStarted{}, &host) or { panic(err) }
	finish(&view, 2, &host)
	assert view.run_count() == 0 && host.state.get().tasks.len == 0
	start(&view, 3, &host)
	first_editor_weak := (view.current_run() or { panic('run') }).editor.downgrade()
	start(&view, 4, &host)
	assert view.run_count() == 1
	assert first_editor_weak.upgrade() == none
	assert (view.current_run() or { panic('run') }).started_at == 4
	assert host.state.get().notifications == 2
}

fn test_navigation_follows_last_completed_run_and_preserves_older_selection() {
	host := new_host()
	view := new_view(&host)
	view.handle_go_back(&host) or { panic(err) }
	view.handle_go_forward(&host) or { panic(err) }
	assert view.current_index() == 0
	for i in 0 .. 3 {
		start(&view, u64(i), &host)
		finish(&view, u64(i + 1), &host)
		drain_tasks(&host)
	}
	assert view.current_index() == 2
	view.handle_go_back(&host) or { panic(err) }
	view.handle_go_back(&host) or { panic(err) }
	assert view.current_index() == 0
	start(&view, 5, &host)
	finish(&view, 6, &host)
	assert view.current_index() == 0
	for _ in 0 .. 8 { view.handle_go_forward(&host) or { panic(err) } }
	assert view.current_index() == 3
	assert host.state.get().focused.len == 12
}

fn test_history_cap_releases_oldest_editor() {
	host := new_host()
	view := new_view(&host)
	start(&view, 1, &host)
	first := (view.current_run() or { panic('run') }).editor.downgrade()
	finish(&view, 2, &host)
	drain_tasks(&host)
	for i in 1 .. 33 {
		start(&view, u64(i + 1), &host)
		finish(&view, u64(i + 2), &host)
		drain_tasks(&host)
	}
	assert view.run_count() == 32
	assert first.upgrade() == none
	assert view.current_index() == 31
}

fn test_populate_preserves_stable_order_ranges_missing_anchors_and_blocks() {
	host := new_host()
	view := new_view(&host)
	mut state := unsafe { host.state.get() }
	state.related << RelatedFile{ buffer: arc.new(Buffer{ id: 1, file_paths: [arc.new('/b'.to_owned())] }), excerpts: [Excerpt{ range: PointRange{ start_row: 5, end_row: 6 }, order: 5 }] }
	state.related << RelatedFile{
		buffer:   arc.new(Buffer{ id: 2, file_paths: [arc.new('/a'.to_owned())] })
		excerpts: [
			Excerpt{ range: PointRange{ start_row: 2, end_row: 3 }, order: 2 },
			Excerpt{ range: PointRange{ start_row: 99, end_row: 100 }, order: 8 },
		]
	}
	state.related << RelatedFile{ buffer: arc.new(Buffer{ id: 3, file_paths: [arc.new('/c'.to_owned())] }), excerpts: [Excerpt{ range: PointRange{ start_row: 7, end_row: 8 }, order: 2 }] }
	state.related << RelatedFile{ buffer: arc.new(Buffer{ id: 4 }), excerpts: [] }
	start(&view, 1, &host)
	finish(&view, 2, &host)
	assert state.paths.len == 0
	drain_tasks(&host)
	assert state.paths.len == 4 && state.paths[0].path == '/a' && state.paths[1].path == '/c' && state.paths[2].path == '/b'
	assert state.paths[3].kind == .buffer && state.paths[3].buffer_id == 4
	assert state.range_starts == [u32(2), 99, 7, 5]
	assert state.blocks.len == 3
	assert state.blocks[0].anchor.token == 20 && *state.blocks[0].label.get() == 'order: 2'
	assert state.blocks[2].anchor.token == 50 && *state.blocks[2].label.get() == 'order: 5'
	block := &state.blocks[0]
	assert block.height == 1 && block.style == .sticky && block.placement == .above && block.priority == 0
	node := block.render(8.5, 0x11)
	assert node.padding_left == 8.5 && node.color == 0x11 && node.styles == ['text_ui_xs']
	assert state.clears == 1 && state.moved == 1
}

fn test_footer_metadata_timing_pulse_and_source_tooltip_action() {
	host := new_host()
	view := new_view(&host)
	start(&view, 1000000, &host)
	pending := view.render_informational_footer()
	assert pending.animation && pending.count == '1/1' && *pending.rows[0].value.get() == '0 ms'
	view.handle_context_retrieval_finished(RetrievalFinished{ timestamp_ns: 4500000, metadata: [Metadata{ key: 'Files', value: arc.new('2'.to_owned()) }] }, &host) or { panic(err) }
	footer := view.render_informational_footer()
	assert !footer.animation && footer.rows.len == 2
	assert footer.rows[0].key == 'Files' && *footer.rows[1].value.get() == '3 ms'
	assert footer.back_disabled && footer.forward_disabled
	assert footer.forward_action == .go_forward && footer.forward_tooltip_action == .go_back
	assert footer.table_columns == 2 && footer.table_width_px == 300 && !footer.use_ui_font
	start(&view, 5000000, &host)
	older := view.render_informational_footer()
	assert older.animation && older.count == '1/2' && !older.forward_disabled && older.animation_repeat
	assert older.opacity_min == 0.4 && older.opacity_max == 0.8 && older.animation_seconds == 2
	rendered := view.render()
	assert rendered.editor.len == 1 && rendered.footers.len == 1 && rendered.actions == [
		Action.go_back,
		.go_forward,
	]
}

fn test_shared_view_entity_keeps_update_task_and_weak_callback_expires() {
	host := new_host()
	view := new_view(&host)
	weak := view.core.downgrade()
	entity := view.act_as_type(.context_view, &view) or { panic('view entity') }
	drop_owned(view)
	assert host.state.get().cancelled.load() == 0
	assert host.state.get().listeners[0].receive(PredictionFinished{}, &host) or { panic(err) }
	drop_owned(entity)
	assert weak.upgrade() == none
	assert host.state.get().cancelled.load() == 1
	assert !(host.state.get().listeners[0].receive(PredictionFinished{}, &host) or { panic(err) })
}

fn test_detached_populate_retains_editor_but_reports_dropped_view() {
	host := new_host()
	view := new_view(&host)
	start(&view, 1, &host)
	editor_weak := (view.current_run() or { panic('run') }).editor.downgrade()
	finish(&view, 2, &host)
	drop_owned(view)
	mut retained := editor_weak.upgrade() or { panic('task must retain editor') }
	retained.drop()
	mut state := unsafe { host.state.get() }
	task := state.tasks.pop()
	if _ := task.run(&host) {
		assert false
	} else {
		assert err.msg().contains('was dropped')
	}
	assert editor_weak.upgrade() == none
	assert state.moved == 1
}

fn test_missing_host_reports_unavailable() {
	host := MissingHost{}
	client := arc.new(Client{})
	users := arc.new(UserStore{})
	if _ := new_context_view(arc.new(Project{}), &client, &users, &host) {
		assert false
	} else {
		assert err.msg().contains('unavailable')
	}
}

fn test_metadata_and_related_buffer_shared_owners_expire() {
	host := new_host()
	view := new_view(&host)
	buffer := arc.new(Buffer{ id: 8, file_paths: [arc.new('/owned'.to_owned())] })
	weak_buffer := buffer.downgrade()
	mut state := unsafe { host.state.get() }
	state.related << RelatedFile{ buffer: buffer, excerpts: [Excerpt{ range: PointRange{ start_row: 1, end_row: 2 }, order: 0 }] }
	text := arc.new('metadata'.to_owned())
	weak_text := text.downgrade()
	start(&view, 1, &host)
	view.handle_context_retrieval_finished(RetrievalFinished{ timestamp_ns: 2, metadata: [Metadata{ key: 'key', value: text }] }, &host) or { panic(err) }
	drain_tasks(&host)
	assert weak_buffer.upgrade() == none
	drop_owned(view)
	assert weak_text.upgrade() == none
}
