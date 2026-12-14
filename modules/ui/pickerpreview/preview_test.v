module pickerpreview

import sync.arc

struct PreviewLog {
mut:
	events          []string
	held            map[string]int
	next_task       u64 = 100
	path_jobs       map[u64]arc.Arc[PathJob]
	symbol_jobs     map[u64]arc.Arc[SymbolJob]
	subscriptions   map[u64]arc.Arc[EditedCallback]
	retained_buffer Handle = empty_handle()
	line_numbers    bool   = true
	worktree_error  bool
	buffer_error    bool
	already_open    bool
	viewport        f32   = 61
	buffer_max      Point = Point{9, 8}
	multi_max       Point = Point{9, 8}
	buffer_points   map[u64]Point
	multi_points    map[u64]Point
	missing_excerpt []u64
	resolvable      bool = true
	row_highlights  []AnchorRange
	background      []AnchorRange
	display_ranges  []DisplayRange = [DisplayRange{Point{4, 20}, Point{4, 25}}]
	visible_lines   ?f64           = f64(5)
	visible_columns ?f64           = f64(10)
	scroll          ScrollPoint
	focus           PointRange
	context_rows    u32
	opened_path     string
}

struct Backend {
	log arc.Arc[PreviewLog]
}

struct BufferSnapshotFixture {
	log arc.Arc[PreviewLog]
}

struct MultiSnapshotFixture {
	log arc.Arc[PreviewLog]
}

struct StyleFixture {
	log arc.Arc[PreviewLog]
}

fn (style &StyleFixture) identity() u64 { return 81 }

fn record(log &arc.Arc[PreviewLog], event string) {
	mut data := unsafe { &PreviewLog(log.get()) }
	data.events << event
}

fn clear(log &arc.Arc[PreviewLog]) {
	mut data := unsafe { &PreviewLog(log.get()) }
	data.events.clear()
}

fn acquire(log &arc.Arc[PreviewLog], id u64, kind ResourceKind) {
	mut data := unsafe { &PreviewLog(log.get()) }
	data.held['${kind}:${id}']++
}

fn native_handle(log &arc.Arc[PreviewLog], id u64, kind ResourceKind) Handle {
	acquire(log, id, kind)
	return handle(id, kind, Backend{log.clone()})
}

fn native_lease(log &arc.Arc[PreviewLog], id u64, kind ResourceKind) Lease {
	acquire(log, id, kind)
	return lease(id, kind, Backend{log.clone()})
}

fn (host &Backend) release(id u64, kind ResourceKind) {
	mut data := unsafe { &PreviewLog(host.log.get()) }
	key := '${kind}:${id}'
	data.held[key]--
	assert data.held[key] >= 0
	if kind == .task {
		record(&host.log, 'release_task:${id}')
		if id in data.path_jobs {
			mut job := data.path_jobs[id].clone()
			data.path_jobs.delete(id)
			job.drop()
		}
		if id in data.symbol_jobs {
			mut job := data.symbol_jobs[id].clone()
			data.symbol_jobs.delete(id)
			job.drop()
		}
	} else if kind == .subscription {
		data.subscriptions.delete(id)
	} else if kind == .multibuffer {
		data.retained_buffer.drop()
		data.retained_buffer = empty_handle()
	}
}

fn (host &Backend) new_multibuffer_without_headers_read_write() Handle {
	record(&host.log, 'multibuffer:read_write:no_headers')
	return native_handle(&host.log, 2, .multibuffer)
}

fn (host &Backend) new_editor_for_multibuffer(multibuffer &Handle) Handle {
	assert multibuffer.id() == 2
	record(&host.log, 'editor:multibuffer:no_project')
	return native_handle(&host.log, 3, .editor)
}

fn (host &Backend) line_numbers_setting() bool {
	record(&host.log, 'line_numbers')
	return host.log.get().line_numbers
}

fn (host &Backend) configure_editor(editor &Handle, setting EditorSetting, value bool) {
	assert editor.id() == 3
	record(&host.log, 'setting:${setting}:${value}')
}

fn (host &Backend) subscribe_multibuffer(multibuffer &Handle, callback EditedCallback) Lease {
	assert multibuffer.id() == 2
	mut data := unsafe { &PreviewLog(host.log.get()) }
	data.subscriptions[90] = arc.new(callback)
	record(&host.log, 'subscribe')
	return native_lease(&host.log, 90, .subscription)
}

fn (host &Backend) find_or_create_worktree(project &Handle, path string, visible bool) Handle {
	assert project.id() == 1 && !visible
	record(&host.log, 'find_worktree:${path}')
	return native_handle(&host.log, 10, .request)
}

fn (host &Backend) spawn_path_job(job PathJob) Lease {
	mut data := unsafe { &PreviewLog(host.log.get()) }
	data.next_task++
	id := data.next_task
	data.path_jobs[id] = arc.new(job)
	record(&host.log, 'spawn_path:${id}')
	return native_lease(&host.log, id, .task)
}

fn (host &Backend) await_worktree(request &Handle) !WorktreeFound {
	assert request.id() == 10
	record(&host.log, 'await_worktree')
	if host.log.get().worktree_error {
		return LoadError{ message: 'worktree outer', root_cause: 'missing root' }
	}
	return WorktreeFound{native_handle(&host.log, 20, .worktree), 'src/example.rs'.to_owned()}
}

fn (host &Backend) get_open_buffer(project &Handle, path &ProjectPath) ?Handle {
	assert project.id() == 1 && path.worktree_id == 20 && path.path == 'src/example.rs'
	record(&host.log, 'get_open_buffer')
	if host.log.get().already_open { return native_handle(&host.log, 40, .buffer) }
	return none
}

fn (host &Backend) open_buffer(project &Handle, path ProjectPath) Handle {
	assert project.id() == 1
	mut data := unsafe { &PreviewLog(host.log.get()) }
	data.opened_path = path.path.clone()
	record(&host.log, 'open_buffer')
	return native_handle(&host.log, 11, .request)
}

fn (host &Backend) await_buffer(request &Handle) !Handle {
	assert request.id() in [u64(11), 12]
	record(&host.log, 'await_buffer:${request.id()}')
	if host.log.get().buffer_error {
		return LoadError{ message: 'buffer outer', root_cause: 'missing buffer' }
	}
	return native_handle(&host.log, 40, .buffer)
}

fn (host &Backend) open_buffer_for_symbol(project &Handle, symbol &Symbol) Handle {
	assert project.id() == 1 && symbol.identity.id() == 60
	record(&host.log, 'open_symbol')
	return native_handle(&host.log, 12, .request)
}

fn (host &Backend) spawn_symbol_job(job SymbolJob) Lease {
	mut data := unsafe { &PreviewLog(host.log.get()) }
	data.next_task++
	id := data.next_task
	data.symbol_jobs[id] = arc.new(job)
	record(&host.log, 'spawn_symbol:${id}')
	return native_lease(&host.log, id, .task)
}

fn (host &Backend) notify() { record(&host.log, 'notify') }

fn (host &Backend) log_error(message string) { record(&host.log, 'error:${message}') }

fn (host &Backend) viewport_height() f32 {
	record(&host.log, 'viewport')
	return host.log.get().viewport
}

fn (host &Backend) buffer_text_snapshot(buffer &Handle) BufferSnapshot {
	record(&host.log, 'buffer_snapshot:${buffer.id()}')
	return buffer_snapshot(BufferSnapshotFixture{host.log.clone()})
}

fn (host &Backend) clear_multibuffer(multibuffer &Handle) {
	assert multibuffer.id() == 2
	mut data := unsafe { &PreviewLog(host.log.get()) }
	data.retained_buffer.drop()
	data.retained_buffer = empty_handle()
	record(&host.log, 'clear_multibuffer')
}

fn (host &Backend) set_excerpts_for_buffer(multibuffer &Handle, buffer Handle, focus PointRange, context_rows u32) {
	assert multibuffer.id() == 2
	mut data := unsafe { &PreviewLog(host.log.get()) }
	data.retained_buffer.drop()
	data.retained_buffer = buffer
	data.focus = focus
	data.context_rows = context_rows
	record(&host.log, 'excerpts:${focus.start.row}:${context_rows}')
}

fn (host &Backend) clear_row_highlights(editor &Handle) {
	assert editor.id() == 3
	mut data := unsafe { &PreviewLog(host.log.get()) }
	data.row_highlights.clear()
	record(&host.log, 'clear_rows')
}

fn (host &Backend) clear_background_highlights(editor &Handle, key HighlightKey) {
	assert editor.id() == 3 && key == .picker_preview
	mut data := unsafe { &PreviewLog(host.log.get()) }
	data.background.clear()
	record(&host.log, 'clear_background')
}

fn (host &Backend) multibuffer_snapshot(multibuffer &Handle) MultiSnapshot {
	assert multibuffer.id() == 2
	record(&host.log, 'multi_snapshot')
	return multi_snapshot(MultiSnapshotFixture{host.log.clone()})
}

fn (host &Backend) highlight_rows(editor &Handle, range AnchorRange, color HighlightColor, default_options bool) {
	assert editor.id() == 3 && color == .editor_active_line_background && default_options
	mut data := unsafe { &PreviewLog(host.log.get()) }
	data.row_highlights << range
	record(&host.log, 'highlight_rows')
}

fn (host &Backend) highlight_background(editor &Handle, key HighlightKey, ranges []AnchorRange, color HighlightColor) {
	assert editor.id() == 3 && key == .picker_preview && color == .search_match_background
	mut data := unsafe { &PreviewLog(host.log.get()) }
	data.background = ranges
	record(&host.log, 'highlight_background')
}

fn (host &Backend) display_snapshot(editor &Handle) DisplaySnapshot {
	assert editor.id() == 3
	record(&host.log, 'display_snapshot')
	return display_snapshot(7, MultiSnapshotFixture{host.log.clone()})
}

fn (host &Backend) background_highlights_in_range(editor &Handle, range AnchorRange, snapshot &DisplaySnapshot) arc.Arc[DisplayRanges] {
	assert editor.id() == 3 && snapshot.id == 7 && range.start.id == 30000 && range.end.id == 30500
	record(&host.log, 'background_ranges')
	return arc.new(DisplayRanges{if host.log.get().background.len > 0 {
		host.log.get().display_ranges.clone()
	} else {
		[]DisplayRange{}
	}})
}

fn (host &Backend) visible_line_count(editor &Handle) ?f64 {
	assert editor.id() == 3
	return host.log.get().visible_lines
}

fn (host &Backend) visible_column_count(editor &Handle) ?f64 {
	assert editor.id() == 3
	return host.log.get().visible_columns
}

fn (host &Backend) set_scroll_position(editor &Handle, point ScrollPoint) {
	assert editor.id() == 3
	mut data := unsafe { &PreviewLog(host.log.get()) }
	data.scroll = point
	record(&host.log, 'scroll')
}

fn (snapshot &BufferSnapshotFixture) anchor_to_point(anchor BufferAnchor) Point {
	return snapshot.log.get().buffer_points[anchor.id].clone()
}

fn (snapshot &BufferSnapshotFixture) max_point() Point {
	return snapshot.log.get().buffer_max.clone()
}

fn (snapshot &BufferSnapshotFixture) clip_point_utf16(point Point, bias Bias) Point {
	assert bias == .left
	record(&snapshot.log, 'clip:${point.row}:${point.column}:left')
	return Point{if point.row > 9 { u32(9) } else { point.row }, if point.column > 8 {
		u32(8)
	} else {
		point.column
	}}
}

fn (snapshot &BufferSnapshotFixture) anchor_before(point Point) BufferAnchor {
	id := u64(point.row) * 1000 + u64(point.column) * 2
	mut data := unsafe { &PreviewLog(snapshot.log.get()) }
	data.buffer_points[id] = point
	data.multi_points[id + 100] = point
	record(&snapshot.log, 'before:${point.row}:${point.column}')
	return BufferAnchor{id}
}

fn (snapshot &BufferSnapshotFixture) anchor_after(point Point) BufferAnchor {
	id := u64(point.row) * 1000 + u64(point.column) * 2 + 1
	mut data := unsafe { &PreviewLog(snapshot.log.get()) }
	data.buffer_points[id] = point
	data.multi_points[id + 100] = point
	record(&snapshot.log, 'after:${point.row}:${point.column}')
	return BufferAnchor{id}
}

fn (snapshot &BufferSnapshotFixture) point_utf16_to_offset(point Point) u64 {
	record(&snapshot.log, 'offset:${point.row}:${point.column}')
	return u64(point.row) * 100 + point.column
}

fn (snapshot &MultiSnapshotFixture) anchor_in_excerpt(anchor BufferAnchor) ?Anchor {
	record(&snapshot.log, 'map:${anchor.id}')
	if anchor.id in snapshot.log.get().missing_excerpt { return none }
	return Anchor{ id: anchor.id + 100 }
}

fn (snapshot &MultiSnapshotFixture) can_resolve(anchor Anchor) bool {
	record(&snapshot.log, 'resolve:${anchor.id}')
	return snapshot.log.get().resolvable
}

fn (snapshot &MultiSnapshotFixture) anchor_to_point(anchor Anchor) Point {
	return snapshot.log.get().multi_points[anchor.id].clone()
}

fn (snapshot &MultiSnapshotFixture) max_point() Point {
	return snapshot.log.get().multi_max.clone()
}

fn (snapshot &MultiSnapshotFixture) anchor_before(point Point) Anchor {
	record(&snapshot.log, 'multi_before:${point.row}:${point.column}')
	return Anchor{ id: 10000 + u64(point.row) * 100 + point.column }
}

fn (snapshot &MultiSnapshotFixture) anchor_before_offset(offset u64) Anchor {
	return Anchor{ id: 30000 + offset }
}

fn (snapshot &MultiSnapshotFixture) anchor_after_offset(offset u64) Anchor {
	return Anchor{ id: 30000 + offset }
}

fn (snapshot &MultiSnapshotFixture) len() u64 { return 500 }

fn fixture_log() arc.Arc[PreviewLog] {
	return arc.new(PreviewLog{
		buffer_points: {
			u64(1): Point{4, 2}
			u64(2): Point{5, 3}
		}
		multi_points:  {
			u64(101): Point{4, 2}
			u64(102): Point{5, 3}
		}
	})
}

fn fixture_preview(log &arc.Arc[PreviewLog]) EditorPreviewHandle {
	return editor_preview(native_handle(log, 1, .project), Backend{log.clone()})
}

fn match_location() MatchLocation {
	return MatchLocation{BufferAnchorRange{BufferAnchor{1}, BufferAnchor{2}}, OffsetRange{4, 8}}
}

fn run_path(log &arc.Arc[PreviewLog], id u64) {
	mut data := unsafe { &PreviewLog(log.get()) }
	mut job := data.path_jobs[id].clone()
	data.path_jobs.delete(id)
	defer { job.drop() }
	mut host := arc.new(HostApi(Backend{log.clone()}))
	defer { host.drop() }
	job.get().run(host.get())
}

fn run_symbol(log &arc.Arc[PreviewLog], id u64) {
	mut data := unsafe { &PreviewLog(log.get()) }
	mut job := data.symbol_jobs[id].clone()
	data.symbol_jobs.delete(id)
	defer { job.drop() }
	mut host := arc.new(HostApi(Backend{log.clone()}))
	defer { host.drop() }
	job.get().run(host.get())
}

fn test_constructor_configuration_initial_message_and_render_layouts() {
	log := fixture_log()
	preview := fixture_preview(&log)
	assert log.get().events == ['multibuffer:read_write:no_headers', 'editor:multibuffer:no_project',
		'line_numbers', 'setting:read_only:true', 'setting:input_enabled:false',
		'setting:forbid_vertical_scroll:true', 'setting:disable_scrollbars_and_minimap:true',
		'setting:disable_inline_diagnostics:true', 'setting:disable_diagnostics:true',
		'setting:disable_expand_excerpt_buttons:true', 'setting:disable_mouse_wheel_zoom:true',
		'setting:show_gutter:true', 'setting:show_line_numbers:true', 'setting:show_breakpoints:false',
		'setting:show_bookmarks:false', 'setting:show_code_actions:false',
		'setting:show_runnables:false', 'setting:show_git_diff_gutter:false',
		'setting:show_wrap_guides:false', 'setting:show_indent_guides:false',
		'setting:show_cursor_when_unfocused:true', 'setting:soft_wrap_none:true', 'subscribe']
	assert preview.state.get().has_message && preview.state.get().message.text == 'No results to preview'
	assert preview.render(.hidden).kind == .empty
	right := preview.render(.right)
	assert right.styles == [Style.size_full, .rounded_t_md, .rounded_b_md]
	assert right.children[0].styles == [Style.size_full, .items_center, .justify_center, .font_ui,
		.text_ui, .muted]
	assert right.children[0].children[0].text == 'No results to preview'
	below := preview.render(.below)
	assert below.styles == [Style.size_full, .rounded_b_md]
	clear(&log)
	preview.clear()
	assert log.get().events.len == 0
}

fn test_buffer_highlight_excerpt_geometry_scroll_and_occlusion() {
	log := fixture_log()
	preview := fixture_preview(&log)
	clear(&log)
	preview.update(PreviewUpdate{ source: PreviewSource{ kind: .buffer, buffer: native_handle(&log, 40, .buffer) }, match_location: match_location() })
	assert !preview.state.get().has_message
	assert log.get().focus == PointRange{Point{4, 0}, Point{4, 0}} && log.get().context_rows == 13
	assert log.get().row_highlights == [AnchorRange{Anchor{ id: 101 }, Anchor{ id: 102 }}]
	assert log.get().background == log.get().row_highlights
	assert log.get().scroll == ScrollPoint{16, 2}
	assert log.get().events == ['viewport', 'buffer_snapshot:40', 'clear_multibuffer', 'excerpts:4:13',
		'clear_rows', 'clear_background', 'multi_snapshot', 'map:1', 'map:2', 'highlight_rows',
		'highlight_background', 'display_snapshot', 'background_ranges',
		'setting:forbid_vertical_scroll:false', 'scroll', 'setting:forbid_vertical_scroll:true',
		'notify']
	rendered := preview.render(.right)
	frame := &rendered.children[0]
	assert frame.styles == [Style.flex_one, .overflow_hidden]
	occluded := &frame.children[0]
	assert occluded.styles == [Style.relative, .size_full]
	assert occluded.children[0].editors[0].id() == 3
	assert occluded.children[1].id == 'picker-preview-editor'
	assert occluded.children[1].styles == [Style.absolute, .inset_zero, .occlude]
	mut data := unsafe { &PreviewLog(log.get()) }
	data.missing_excerpt = [u64(1)]
	clear(&log)
	preview.update_from_buffer(native_handle(&log, 41, .buffer), match_location())
	assert log.get().row_highlights.len == 0 && log.get().background.len == 0
	assert 'map:1' in log.get().events && 'map:2' in log.get().events
	assert 'scroll' !in log.get().events
	clear(&log)
	preview.update_from_buffer(native_handle(&log, 42, .buffer), none)
	assert log.get().focus.start.row == 0 && 'multi_snapshot' !in log.get().events
	assert preview.state.get().single_row_highlight_anchor == none
}

fn emit_edited(log &arc.Arc[PreviewLog], event MultiBufferEvent) {
	mut callback := log.get().subscriptions[u64(90)].clone()
	defer { callback.drop() }
	callback.get().dispatch(event)
}

fn test_empty_eof_row_highlight_survives_edits_and_unresolvable_anchors() {
	log := fixture_log()
	preview := fixture_preview(&log)
	mut data := unsafe { &PreviewLog(log.get()) }
	data.buffer_max = Point{3, 0}
	data.multi_max = Point{3, 0}
	data.buffer_points[1] = Point{3, 0}
	data.buffer_points[2] = Point{3, 0}
	data.multi_points[101] = Point{3, 0}
	data.multi_points[102] = Point{3, 0}
	preview.update_from_buffer(native_handle(&log, 40, .buffer), match_location())
	assert preview.state.get().single_row_highlight_anchor == ?Anchor(Anchor{ id: 101 })
	assert log.get().background == [AnchorRange{Anchor{ id: 101 }, Anchor{ id: 102 }}]
	assert log.get().row_highlights == [AnchorRange{Anchor{ id: 10300 }, Anchor{ kind: .max }}]
	clear(&log)
	emit_edited(&log, .other)
	assert log.get().events.len == 0
	data.multi_max = Point{3, 7}
	emit_edited(&log, .edited)
	assert log.get().row_highlights == [AnchorRange{Anchor{ id: 10300 }, Anchor{ id: 10307 }}]
	assert log.get().events == ['clear_rows', 'multi_snapshot', 'resolve:101', 'multi_before:3:0',
		'multi_before:3:7', 'highlight_rows', 'notify']
	data.multi_max = Point{4, 0}
	emit_edited(&log, .edited)
	assert log.get().row_highlights[0].end == Anchor{ id: 10400 }
	data.resolvable = false
	clear(&log)
	emit_edited(&log, .edited)
	assert log.get().row_highlights.len == 0
	assert log.get().events == ['clear_rows', 'multi_snapshot', 'resolve:101', 'notify']
}

fn test_scroll_uses_first_background_range_and_restores_vertical_forbid() {
	log := fixture_log()
	preview := fixture_preview(&log)
	mut data := unsafe { &PreviewLog(log.get()) }
	data.background = [AnchorRange{}]
	data.display_ranges = [DisplayRange{Point{10, 2}, Point{10, 30}},
		DisplayRange{Point{99, 99}, Point{99, 100}}]
	data.visible_lines = 5
	data.visible_columns = 10
	clear(&log)
	preview.adjust_to_new_size()
	assert log.get().scroll == ScrollPoint{2, 8}
	assert log.get().events == ['display_snapshot', 'background_ranges',
		'setting:forbid_vertical_scroll:false', 'scroll', 'setting:forbid_vertical_scroll:true']
	data.visible_lines = none
	data.visible_columns = none
	preview.scroll_to_focus_match()
	assert log.get().scroll == ScrollPoint{0, 10}
	data.visible_lines = 100
	data.visible_columns = 100
	preview.scroll_to_focus_match()
	assert log.get().scroll == ScrollPoint{0, 0}
	data.background.clear()
	clear(&log)
	preview.scroll_to_focus_match()
	assert log.get().events == ['display_snapshot', 'background_ranges']
}

fn test_path_jobs_reuse_open_buffers_report_root_errors_and_cancel_prior_loads() {
	log := fixture_log()
	preview := fixture_preview(&log)
	clear(&log)
	preview.update(PreviewUpdate{ source: PreviewSource{ kind: .path, path: '/tmp/a.rs' }, match_location: match_location() })
	assert log.get().events == ['find_worktree:/tmp/a.rs', 'spawn_path:101']
	assert !preview.state.get().has_worktree
	run_path(&log, 101)
	assert preview.state.get().has_worktree && preview.state.get().worktree.id() == 20
	assert !preview.state.get().has_message && log.get().opened_path == 'src/example.rs'
	assert log.get().events[2..6] == ['await_worktree', 'get_open_buffer', 'open_buffer',
		'await_buffer:11']
	assert log.get().events[log.get().events.len - 1] == 'notify'
	mut data := unsafe { &PreviewLog(log.get()) }
	data.already_open = true
	clear(&log)
	preview.update(PreviewUpdate{ source: PreviewSource{ kind: .path, path: '/tmp/b.rs' } })
	assert preview.state.get().has_worktree
	run_path(&log, 102)
	assert 'open_buffer' !in log.get().events && 'await_buffer:11' !in log.get().events
	data.worktree_error = true
	preview.update(PreviewUpdate{ source: PreviewSource{ kind: .path, path: '/missing' } })
	run_path(&log, 103)
	assert preview.state.get().has_message && preview.state.get().message.text == 'missing root'
	assert preview.state.get().has_worktree
	data.worktree_error = false
	data.already_open = false
	data.buffer_error = true
	preview.update(PreviewUpdate{ source: PreviewSource{ kind: .path, path: '/missing_buffer' } })
	run_path(&log, 104)
	assert preview.state.get().message.text == 'missing buffer'
	preview.update(PreviewUpdate{ source: PreviewSource{ kind: .path, path: '/queued' } })
	assert u64(105) in log.get().path_jobs
	clear(&log)
	preview.update(PreviewUpdate{ source: PreviewSource{ kind: .message, message: plain_message('message') } })
	assert u64(105) !in log.get().path_jobs && !preview.state.get().has_worktree
	assert preview.state.get().message.text == 'message'
	assert log.get().events == ['release_task:105', 'notify']
}

fn test_symbol_load_clips_utf16_with_left_bias_and_logs_errors_without_notify() {
	log := fixture_log()
	preview := fixture_preview(&log)
	symbol := Symbol{ identity: native_handle(&log, 60, .request), range: PointRange{Point{2, 30}, Point{12, 50}} }
	preview.update(PreviewUpdate{ source: PreviewSource{ kind: .symbol, symbol: symbol.clone() }, match_location: match_location() })
	clear(&log)
	run_symbol(&log, 101)
	assert log.get().events[0..8] == ['await_buffer:12', 'buffer_snapshot:40', 'clip:2:30:left',
		'clip:12:50:left', 'before:2:8', 'after:9:8', 'offset:2:8', 'offset:9:8']
	assert log.get().focus.start.row == 2
	assert log.get().background == [AnchorRange{Anchor{ id: 2116 }, Anchor{ id: 9117 }}]
	assert log.get().events[log.get().events.len - 1] == 'notify'
	preview.update(PreviewUpdate{ source: PreviewSource{ kind: .message, message: plain_message('keep') } })
	mut data := unsafe { &PreviewLog(log.get()) }
	data.buffer_error = true
	preview.update(PreviewUpdate{ source: PreviewSource{ kind: .symbol, symbol: symbol.clone() } })
	clear(&log)
	run_symbol(&log, 102)
	assert log.get().events == ['await_buffer:12', 'error:buffer outer']
	assert preview.state.get().message.text == 'keep'
}

fn native_scope(log &arc.Arc[PreviewLog]) {
	mut preview := fixture_preview(log)
	preview.update(PreviewUpdate{ source: PreviewSource{ kind: .path, path: '/first' }, match_location: match_location() })
	run_path(log, 101)
	preview.update(PreviewUpdate{ source: PreviewSource{ kind: .path, path: '/queued' } })
	mut late := log.get().path_jobs[u64(102)].clone()
	defer { late.drop() }
	mut callback := log.get().subscriptions[u64(90)].clone()
	defer { callback.drop() }
	weak := preview.state.downgrade()
	preview.drop()
	assert weak.upgrade() == none
	assert log.get().path_jobs.len == 0 && log.get().subscriptions.len == 0
	clear(log)
	callback.get().dispatch(.edited)
	assert log.get().events.len == 0
	mut host := arc.new(HostApi(Backend{log.clone()}))
	defer { host.drop() }
	late.get().run(host.get())
	assert log.get().events == ['await_worktree']
}

fn test_native_leases_callbacks_snapshots_and_queued_jobs_release() {
	log := fixture_log()
	native_scope(&log)
	for key, count in log.get().held {
		assert count == 0, '${key}: ${count}'
	}
	assert log.strong_count() == 1
}

fn highlighted_message(preview &EditorPreviewHandle, log &arc.Arc[PreviewLog]) arc.Weak[HighlightStyle] {
	mut span := arc.new(highlight_span(OffsetRange{7, 11}, StyleFixture{log.clone()}))
	defer { span.drop() }
	weak := span.get().style.downgrade()
	preview.update(PreviewUpdate{ source: PreviewSource{ kind: .message, message: HighlightedText{ text: 'Create file.rs', highlights: [span.get().clone()] } } })
	return weak
}

fn consume_rendered(element PreviewElement) {
	assert element.kind == .vertical
}

fn test_message_highlights_are_owned_by_rendered_text_after_clear() {
	log := fixture_log()
	preview := fixture_preview(&log)
	weak := highlighted_message(&preview, &log)
	rendered := preview.render(.below)
	{
		text := &rendered.children[0].children[0]
		assert text.text == 'Create file.rs' && text.highlights.len == 1
		assert text.highlights[0].range == OffsetRange{7, 11}
		assert text.highlights[0].style.get().identity() == 81
	}
	preview.clear()
	if mut owner := weak.upgrade() {
		assert owner.strong_count() == 2
		owner.drop()
	} else {
		assert false
	}
	consume_rendered(rendered)
	assert weak.upgrade() == none
}
