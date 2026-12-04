// vtest vflags: -ownership
module editordiagnostics

import sync.arc

struct CountRelease implements NativeRelease, Drop {
	calls arc.Atomic[int]
}

fn (mut release CountRelease) release(id u64) { release.calls.add(1) }

@[markused]
fn (mut release CountRelease) drop() { release.calls.drop() }

fn handle(id u64) arc.Arc[NativeHandle] {
	return native_handle(id, CountRelease{ calls: arc.new_atomic(0) })
}

fn diagnostic(start u64, end u64, group u64, text string, severity Severity, primary bool, unnecessary bool) DiagnosticEntry {
	return DiagnosticEntry{ range: OffsetRange{ start: start, end: end }, diagnostic: Diagnostic{ message: DiagnosticMessage{ text: text, native: handle(1000 + group) }, group_id: group, severity: severity, is_primary: primary, is_unnecessary: unnecessary } }
}

struct Cursor implements DiagnosticSource, Drop {
	guard   BufferSnapshot
	indices []int
	reads   arc.Atomic[int]
	drops   arc.Atomic[int]
mut:
	next_index int
}

fn (mut cursor Cursor) next() ?int {
	cursor.reads.add(1)
	if cursor.next_index >= cursor.indices.len { return none }
	index := cursor.indices[cursor.next_index]
	cursor.next_index++
	return index
}

@[markused]
fn (mut cursor Cursor) drop() {
	cursor.guard.drop()
	cursor.reads.drop()
	cursor.drops.add(1)
	cursor.drops.drop()
	unsafe { cursor.indices.free() }
}

struct PullFuture implements PullSource, Drop {
	buffer  arc.Arc[NativeHandle]
	project arc.Weak[NativeHandle]
	failure bool
	drops   arc.Atomic[int]
}

fn (mut future PullFuture) await_result() ! {
	mut owner := future.project.upgrade() or { panic('live project expected') }
	defer { owner.drop() }
	assert owner.strong_count() == 2
	if future.failure { return error('pull failed') }
}

@[markused]
fn (mut future PullFuture) drop() {
	future.buffer.drop()
	future.project.drop()
	future.drops.add(1)
	future.drops.drop()
}

struct TestRenderer implements DiagnosticRenderer, Drop {
	capture     arc.Arc[int]
	drops       arc.Atomic[int]
	group_calls arc.Atomic[int]
}

fn (renderer &TestRenderer) render_group(group DiagnosticGroup, buffer_id u64, snapshot arc.Arc[NativeHandle], editor arc.Weak[NativeHandle], registry []arc.Arc[NativeHandle], mut host Host) []BlockProperties {
	defer {
		drop_owned(group)
		drop_owned(snapshot)
		drop_owned(editor)
		destroy_handles(registry)
	}
	assert *renderer.capture.get() == 42
	assert group.entries.len > 0 && buffer_id == 1 && snapshot.get().id == 40
	assert registry.len == 1 && registry[0].get().id == 70
	mut owner := editor.upgrade() or { panic('editor missing') }
	defer { owner.drop() }
	assert owner.get().id == 1
	renderer.group_calls.add(1)
	return [BlockProperties{ native: handle(11) }, BlockProperties{ native: handle(12) }]
}

fn (renderer &TestRenderer) render_hover(group DiagnosticGroup, range PointRange, buffer_id u64, registry []arc.Arc[NativeHandle], mut host Host) ?arc.Arc[NativeHandle] {
	defer {
		drop_owned(group)
		destroy_handles(registry)
	}
	assert range.start.row == 2 && buffer_id == 1 && registry.len == 0
	return handle(99)
}

fn (renderer &TestRenderer) open_link(mut editor EditorState, link string, mut host Host) {
	assert link == 'https://example.invalid/diagnostic'
	editor.scrollbar_dirty = true
}

@[markused]
fn (mut renderer TestRenderer) drop() {
	renderer.capture.drop()
	renderer.drops.add(1)
	renderer.drops.drop()
	renderer.group_calls.drop()
}

struct TestHost {
mut:
	snapshot              BufferSnapshot
	renderers             []arc.Arc[RendererOwner]
	projects              []arc.Arc[NativeHandle]
	buffers               []arc.Arc[NativeHandle]
	selection             Selection
	mapping               bool = true
	folded                bool
	rendered_same         bool = true
	language              bool = true
	configured            ?Severity
	inline_config         InlineSettings
	pull_config           PullSettings
	queries               []OffsetRange
	snapshot_reads        int
	selection_reads       int
	unfolded              []OffsetRange
	selected              []u64
	predictions           int
	notifications         int
	inserted              int
	removed               [][]u64
	equality_calls        int
	display_max           []Severity
	timers                []u64
	inline_tasks          []InlineTask
	background_runs       int
	cancel_in_background  []arc.Atomic[bool]
	excerpt_queries       []u64
	invalid_anchors       []u64
	pull_tasks            []PullTask
	spawned_pulls         int
	begin_pulls           int
	document_pulls        []u64
	pull_failure          bool
	drop_project_on_timer bool
	errors                []string
	expired_logs          int
	query_reads           arc.Atomic[int]
	query_drops           arc.Atomic[int]
	cancellations         arc.Atomic[int]
	pull_drops            arc.Atomic[int]
}

fn make_host(entries []DiagnosticEntry) TestHost {
	return TestHost{
		snapshot:      buffer_snapshot(handle(30), 100, entries)
		projects:      [handle(50)]
		buffers:       [handle(60)]
		inline_config: InlineSettings{ update_debounce_ms: 12 }
		pull_config:   PullSettings{ enabled: true, debounce_ms: 13 }
		query_reads:   arc.new_atomic(0)
		query_drops:   arc.new_atomic(0)
		cancellations: arc.new_atomic(0)
		pull_drops:    arc.new_atomic(0)
	}
}

fn (mut host TestHost) set_global_renderer(renderer arc.Arc[RendererOwner]) {
	host.clear_renderers()
	host.renderers << renderer
}

fn (mut host TestHost) global_renderer() ?arc.Arc[RendererOwner] {
	if host.renderers.len == 0 { return none }
	return host.renderers[0].clone()
}

fn (mut host TestHost) clear_renderers() {
	for host.renderers.len > 0 {
		renderer := host.renderers.pop()
		drop_owned(renderer)
	}
}

fn (mut host TestHost) clear_projects() { release_handles(mut host.projects) }

fn (mut host TestHost) clear_buffers() { release_handles(mut host.buffers) }

fn (mut host TestHost) buffer_snapshot(editor_id u64) BufferSnapshot {
	host.snapshot_reads++
	return host.snapshot.clone()
}

fn (mut host TestHost) diagnostic_source(snapshot &BufferSnapshot, range OffsetRange) DiagnosticSource {
	host.queries << range
	mut indices := []int{}
	for i in 0 .. snapshot.storage.get().entries.len {
		entry := snapshot.entry(i)
		if entry.range.start <= range.end && entry.range.end >= range.start { indices << i }
	}
	return Cursor{ guard: snapshot.clone(), indices: indices, reads: host.query_reads.clone(), drops: host.query_drops.clone() }
}

fn (mut host TestHost) newest_selection(editor_id u64) Selection {
	host.selection_reads++
	return host.selection
}

fn (mut host TestHost) anchor_before(snapshot_id u64, offset u64) Anchor {
	return Anchor{ id: offset * 2, buffer_id: u64(1), raw_text_anchor: offset }
}

fn (mut host TestHost) anchor_after(snapshot_id u64, offset u64) Anchor {
	return Anchor{ id: offset * 2 + 1, buffer_id: u64(1), raw_text_anchor: offset }
}

fn (mut host TestHost) anchor_to_buffer_id(snapshot_id u64, anchor Anchor) ?u64 {
	if !host.mapping { return none }
	return anchor.buffer_id
}

fn (mut host TestHost) anchor_to_offset(snapshot_id u64, anchor Anchor) u64 { return anchor.id / 2 }

fn (mut host TestHost) anchor_compare(snapshot_id u64, left Anchor, right Anchor) int {
	return if left.id < right.id {
		-1
	} else if left.id > right.id {
		1
	} else {
		0
	}
}

fn (mut host TestHost) offset_to_point(snapshot_id u64, offset u64) Point {
	return Point{ row: offset / 10, column: offset % 10 }
}

fn (mut host TestHost) anchor_in_excerpt(snapshot_id u64, text_anchor u64) bool {
	host.excerpt_queries << text_anchor
	return text_anchor !in host.invalid_anchors
}

fn (mut host TestHost) intersects_fold(editor_id u64, offset u64) bool { return host.folded }

fn (mut host TestHost) unfold(editor_id u64, range OffsetRange, inclusive bool, auto_scroll bool) {
	assert inclusive && !auto_scroll
	host.unfolded << range
}

fn (mut host TestHost) select_cursor(editor_id u64, offset u64) {
	host.selected << offset
	host.selection = Selection{ start: offset, end: offset }
}

fn (mut host TestHost) refresh_edit_prediction(editor_id u64, immediate bool, force bool, trigger PredictionTrigger) {
	assert immediate && !force && trigger == .diagnostic_navigation
	host.predictions++
}

fn (mut host TestHost) editor_snapshot(editor_id u64) arc.Arc[NativeHandle] { return handle(40) }

fn (mut host TestHost) diagnostic_group(snapshot &BufferSnapshot, buffer_id u64, group_id u64) []PointDiagnosticEntry {
	mut entries := []PointDiagnosticEntry{}
	for i in 0 .. snapshot.storage.get().entries.len {
		if snapshot.entry(i).diagnostic.group_id == group_id {
			entries << point_entry(snapshot.entry(i))
		}
	}
	return entries
}

fn point_entry(entry &DiagnosticEntry) PointDiagnosticEntry {
	return PointDiagnosticEntry{ range: PointRange{ start: Point{ column: entry.range.start }, end: Point{ column: entry.range.end } }, diagnostic: entry.diagnostic.clone() }
}

fn (mut host TestHost) language_registry(editor_id u64) ?arc.Arc[NativeHandle] {
	if !host.language { return none }
	return handle(70)
}

fn (mut host TestHost) insert_blocks(editor_id u64, blocks []BlockProperties) []u64 {
	assert blocks.len == 2
	host.inserted++
	destroy_blocks(blocks)
	return [u64(10), 20, 20]
}

fn (mut host TestHost) remove_blocks(editor_id u64, blocks []u64) { host.removed << blocks }

fn (mut host TestHost) message_rendered_eq(left &DiagnosticMessage, right &DiagnosticMessage) bool {
	host.equality_calls++
	return host.rendered_same
}

fn (mut host TestHost) set_display_max_severity(editor_id u64, severity Severity) {
	host.display_max << severity
}

fn (mut host TestHost) global_max_severity() ?Severity { return host.configured }

fn (mut host TestHost) inline_settings() InlineSettings { return host.inline_config }

fn (mut host TestHost) pull_settings() PullSettings { return host.pull_config }

fn (mut host TestHost) notify(editor_id u64) { host.notifications++ }

fn (mut host TestHost) await_timer(milliseconds u64) {
	host.timers << milliseconds
	if host.drop_project_on_timer { host.clear_projects() }
}

fn (mut host TestHost) spawn_inline(task InlineTask) arc.Arc[NativeHandle] {
	host.inline_tasks << task
	return native_handle(80, CountRelease{ calls: host.cancellations.clone() })
}

fn (mut host TestHost) run_inline_background(work InlineWork) []InlineEntry {
	host.background_runs++
	entries := compute_inline(work, mut host)
	for i in 0 .. host.cancel_in_background.len { host.cancel_in_background[i].store(true) }
	return entries
}

fn (mut host TestHost) project(editor_id u64) ?arc.Arc[NativeHandle] {
	if host.projects.len == 0 { return none }
	return host.projects[0].clone()
}

fn (mut host TestHost) buffer(editor_id u64, buffer_id u64) ?arc.Arc[NativeHandle] {
	if host.buffers.len == 0 { return none }
	return host.buffers[0].clone()
}

fn (mut host TestHost) spawn_lsp_data_tasks(editor_id u64, kind LspDataKind, buffer_id ?u64, buffers []arc.Arc[NativeHandle], factory PullFactory) {
	defer {
		destroy_handles(buffers)
		drop_owned(factory)
	}
	assert kind == .pull_diagnostics && buffer_id == ?u64(1) && buffers.len == 1
	host.spawned_pulls++
	host.pull_tasks << factory.new_task(clone_first_handle(&buffers))
}

fn clone_first_handle(handles &[]arc.Arc[NativeHandle]) arc.Arc[NativeHandle] {
	return handles[0].clone()
}

fn destroy_handles(handles []arc.Arc[NativeHandle]) {
	mut values := handles
	release_handles(mut values)
	unsafe { values.free() }
}

fn destroy_blocks(blocks []BlockProperties) {
	mut values := blocks
	for values.len > 0 {
		value := values.pop()
		drop_owned(value)
	}
	unsafe { values.free() }
}

fn (mut host TestHost) begin_pull(project &arc.Arc[NativeHandle], buffer arc.Arc[NativeHandle]) PullSource {
	host.begin_pulls++
	return PullFuture{ buffer: buffer, project: project.downgrade(), failure: host.pull_failure, drops: host.pull_drops.clone() }
}

fn (mut host TestHost) pull_document_diagnostics_for_buffer_edit(project &arc.Arc[NativeHandle], buffer_id u64) {
	assert project.get().id == 50
	host.document_pulls << buffer_id
}

fn (mut host TestHost) log_error(message &string) { host.errors << message.clone() }

fn (mut host TestHost) log_expired_project_update() { host.expired_logs++ }

fn (mut host TestHost) take_inline() InlineTask { return host.inline_tasks.pop() }

fn (mut host TestHost) take_pull() PullTask { return host.pull_tasks.pop() }

fn samples() []DiagnosticEntry {
	return [diagnostic(10, 20, 1, 'first'.to_owned(), .error, true, false),
		diagnostic(10, 22, 2, 'second'.to_owned(), .warning, true, false),
		diagnostic(30, 40, 3, 'third'.to_owned(), .hint, true, false)]
}

fn test_navigation_filters_are_lazy_and_keep_snapshot_identity() {
	mut host := make_host([
		diagnostic(0, 1, 1, 'unnecessary'.to_owned(), .error, true, true),
		diagnostic(2, 2, 2, 'empty'.to_owned(), .error, true, false),
		diagnostic(3, 4, 3, 'info'.to_owned(), .information, true, false),
		diagnostic(5, 7, 4, 'warning'.to_owned(), .warning, true, false),
		diagnostic(8, 9, 5, 'error'.to_owned(), .error, true, false),
	])
	buffer := host.snapshot.clone()
	before_count := buffer.storage.strong_count()
	mut iterator := diagnostics_before_cursor(&buffer, 9, SeverityFilter{ min: .warning, max: .error }, mut host)
	assert buffer.storage.strong_count() == before_count + 2
	assert host.query_reads.load() == 0
	assert iterator.next() or { -1 } == 3
	assert host.query_reads.load() == 4
	assert iterator.next() or { -1 } == 4
	assert iterator.next() == none
	iterator.drop()
	assert buffer.storage.strong_count() == before_count
	mut after := diagnostics_after_cursor(&buffer, 5, SeverityFilter{ only: Severity.warning }, mut host)
	assert after.next() or { -1 } == 3
	assert after.next() == none
}

fn test_cursor_overlap_and_active_group_advance_preserve_tie_order() {
	mut host := make_host(samples())
	entity := handle(1)
	mut editor := editor_state(&entity)
	host.selection = Selection{ start: 15, end: 15 }
	editor.go_to_diagnostic(SeverityFilter{}, mut host)
	assert editor.active_diagnostic_group_id() == ?u64(1)
	assert host.snapshot.storage.strong_count() == 1
	assert host.selected == [u64(10)] && host.predictions == 1
	editor.go_to_diagnostic(SeverityFilter{}, mut host)
	assert editor.active_diagnostic_group_id() == ?u64(2)
	editor.go_to_prev_diagnostic(SeverityFilter{}, mut host)
	assert editor.active_diagnostic_group_id() == ?u64(1)
	editor.go_to_prev_diagnostic(SeverityFilter{}, mut host)
	assert editor.active_diagnostic_group_id() == ?u64(3)
}

fn test_direction_without_active_same_offset_skips_all_equal_starts() {
	mut host := make_host(samples())
	entity := handle(1)
	mut editor := editor_state(&entity)
	snapshot := host.snapshot.clone()
	editor.go_to_diagnostic_in_direction(&snapshot, Selection{ start: 10, end: 10 }, .next, SeverityFilter{}, mut host)
	assert editor.active_diagnostic_group_id() == ?u64(3)
	editor.dismiss_diagnostics(mut host)
	editor.go_to_diagnostic_in_direction(&snapshot, Selection{ start: 10, end: 10 }, .prev, SeverityFilter{}, mut host)
	assert editor.active_diagnostic_group_id() == ?u64(3)
}

fn test_end_equals_selection_head_and_mapping_fold_guards() {
	mut host := make_host(samples())
	entity := handle(1)
	mut editor := editor_state(&entity)
	host.selection = Selection{ start: 20, end: 20 }
	host.folded = true
	editor.go_to_diagnostic(SeverityFilter{ only: Severity.error }, mut host)
	assert editor.active_diagnostic_group_id() == ?u64(1)
	assert host.unfolded == [OffsetRange{ start: 10, end: 20 }]
	host.mapping = false
	host.selected.clear()
	host.predictions = 0
	snapshot := host.snapshot.clone()
	editor.activate_diagnostic(&snapshot, snapshot.entry(2), mut host)
	assert host.selected.len == 0 && host.predictions == 0
	editor.diagnostics_allowed = false
	previous := host.snapshot_reads
	editor.go_to_diagnostic(SeverityFilter{}, mut host)
	editor.go_to_prev_diagnostic(SeverityFilter{}, mut host)
	assert host.snapshot_reads == previous
}

fn test_no_renderer_records_group_and_all_state_rejects_dismissal() {
	mut host := make_host(samples())
	entity := handle(1)
	mut editor := editor_state(&entity)
	snapshot := host.snapshot.clone()
	editor.activate_diagnostics(1, snapshot.entry(0), mut host)
	assert editor.has_active_diagnostic_group() && editor.any_active_diagnostics()
	assert snapshot.storage.strong_count() == 2
	assert snapshot.entry(0).diagnostic.message.native.strong_count() == 2
	assert editor.groups[0].blocks.len == 0 && editor.groups[0].active_range.start.id == 20 && editor.groups[0].active_range.end.id == 41
	editor.set_all_diagnostics_active(mut host)
	assert snapshot.entry(0).diagnostic.message.native.strong_count() == 1
	assert editor.all_diagnostics_active() && editor.active_diagnostic_group_id() == none
	before := host.notifications
	editor.dismiss_diagnostics(mut host)
	editor.activate_diagnostics(1, snapshot.entry(1), mut host)
	assert host.notifications == before && editor.all_diagnostics_active()
}

fn exercise_renderer(owner &arc.Arc[RendererOwner], snapshot &BufferSnapshot, mut editor EditorState, mut host Host) {
	group := DiagnosticGroup{ snapshot: snapshot.clone(), entries: []PointDiagnosticEntry{} }
	markdown := owner.get().render_hover(group, PointRange{ start: Point{ row: 2 } }, 1, []arc.Arc[NativeHandle]{}, mut host) or { panic('missing hover') }
	assert markdown.get().id == 99
	owner.get().open_link(mut editor, 'https://example.invalid/diagnostic'.to_owned(), mut host)
}

fn test_renderer_callbacks_blocks_and_global_capture_destruction() {
	mut host := make_host(samples())
	entity := handle(1)
	mut editor := editor_state(&entity)
	snapshot := host.snapshot.clone()
	mut capture := arc.new(42)
	weak := capture.downgrade()
	drops := arc.new_atomic(0)
	calls := arc.new_atomic(0)
	set_diagnostic_renderer(TestRenderer{ capture: capture.clone(), drops: drops.clone(), group_calls: calls.clone() }, mut host)
	capture.drop()
	editor.activate_diagnostics(1, snapshot.entry(0), mut host)
	assert calls.load() == 1 && host.inserted == 1 && editor.groups[0].blocks == [
		u64(10),
		20,
	]
	assert snapshot.storage.strong_count() == 2
	owner := global(mut host) or { panic('missing global') }
	exercise_renderer(&owner, &snapshot, mut editor, mut host)
	assert editor.scrollbar_dirty
	editor.dismiss_diagnostics(mut host)
	assert host.removed == [[u64(10), 20]]
	host.clear_renderers()
	assert drops.load() == 0
	assert_capture_alive(&weak)
	drop_owned(owner)
	assert drops.load() == 1
	assert weak.upgrade() == none
}

fn assert_capture_alive(weak &arc.Weak[int]) {
	value := weak.upgrade() or { panic('missing capture') }
	assert *value.get() == 42
}

fn test_refresh_active_requires_primary_start_nonempty_and_rendered_equality() {
	mut host := make_host(samples())
	entity := handle(1)
	mut editor := editor_state(&entity)
	snapshot := host.snapshot.clone()
	editor.activate_diagnostics(1, snapshot.entry(0), mut host)
	editor.refresh_active_diagnostics(mut host)
	assert editor.has_active_diagnostic_group() && host.equality_calls == 1
	assert snapshot.storage.strong_count() == 2
	host.rendered_same = false
	editor.refresh_active_diagnostics(mut host)
	assert !editor.any_active_diagnostics() && host.removed.len == 1
	editor.activate_diagnostics(1, snapshot.entry(0), mut host)
	host.snapshot = buffer_snapshot(handle(31), 100, [
		diagnostic(10, 10, 1, 'empty'.to_owned(), .error, true, false),
		diagnostic(10, 20, 1, 'secondary'.to_owned(), .error, false, false),
		diagnostic(11, 20, 1, 'shifted'.to_owned(), .error, true, false),
	])
	host.rendered_same = true
	editor.refresh_active_diagnostics(mut host)
	assert !editor.has_active_diagnostic_group()
}

fn test_diagnostic_flags_maximum_and_toggle_defaults() {
	mut host := make_host(samples())
	entity := handle(1)
	mut editor := editor_state(&entity)
	assert editor.diagnostics_enabled() && editor.inline_diagnostics_enabled() && editor.show_inline_diagnostics()
	editor.lsp_data_allowed = false
	editor.set_max_diagnostics_severity(.warning, mut host)
	assert editor.diagnostics_max_severity == .off && host.display_max == [Severity.off]
	editor.lsp_data_allowed = true
	host.configured = Severity.off
	editor.toggle_diagnostics(mut host)
	assert editor.diagnostics_allowed && editor.diagnostics_max_severity == .hint && host.inline_tasks.len == 1
	editor.toggle_diagnostics(mut host)
	assert !editor.diagnostics_enabled() && editor.diagnostics_max_severity == .off && host.cancellations.load() == 1
	host.configured = Severity.error
	editor.toggle_diagnostics(mut host)
	assert editor.diagnostics_max_severity == .error
	editor.disable_inline_diagnostics()
	assert !editor.inline_diagnostics_enabled()
	editor.disable_diagnostics(mut host)
	assert editor.diagnostics_max_severity == .off
}

fn test_inline_computation_sorts_anchors_preserves_binary_search_ties_and_all_severities() {
	mut host := make_host([
		diagnostic(30, 40, 1, 'line one\nline two'.to_owned(), .hint, false, true),
		diagnostic(10, 20, 2, 'first'.to_owned(), .error, true, false),
		diagnostic(10, 21, 3, '\nsecond'.to_owned(), .warning, false, false),
		diagnostic(10, 22, 4, 'fourth'.to_owned(), .information, true, false),
	])
	entity := handle(1)
	mut editor := editor_state(&entity)
	host.inline_config = InlineSettings{ max_severity: Severity.error, update_debounce_ms: 12 }
	editor.refresh_inline_diagnostics(true, mut host)
	mut task := host.take_inline()
	completion := complete_inline_task(mut task, mut host) or { panic('missing') }
	assert host.snapshot.storage.strong_count() == 1
	finish_inline(mut editor, completion, mut host)
	assert entity.strong_count() == 1
	assert host.timers == [u64(12)] && host.background_runs == 1
	assert editor.inline_diagnostics.len == 4
	assert editor.inline_diagnostics[0].diagnostic.group_id == 3
	assert editor.inline_diagnostics[1].diagnostic.group_id == 4
	assert editor.inline_diagnostics[2].diagnostic.group_id == 2
	assert editor.inline_diagnostics[0].diagnostic.message == ''
	assert editor.inline_diagnostics[3].diagnostic.message == 'line one'
	assert editor.inline_diagnostics[3].diagnostic.severity == .hint
	assert editor.inline_diagnostics[3].diagnostic.start == Point{ row: 3, column: 0 }
}

fn test_inline_cancellation_debounce_and_completion_guards() {
	mut host := make_host(samples())
	entity := handle(1)
	other := handle(1)
	mut editor := editor_state(&entity)
	mut unrelated := editor_state(&other)
	editor.refresh_inline_diagnostics(true, mut host)
	mut old := host.take_inline()
	editor.refresh_inline_diagnostics(false, mut host)
	mut current := host.take_inline()
	assert old.cancelled.load() && host.cancellations.load() == 1
	assert complete_inline_task(mut old, mut host) == none && host.timers.len == 0
	completion := complete_inline_task(mut current, mut host) or { panic('missing') }
	finish_inline(mut unrelated, completion, mut host)
	assert unrelated.inline_diagnostics.len == 0 && host.notifications == 0
	editor.refresh_inline_diagnostics(false, mut host)
	mut cancelled := host.take_inline()
	host.cancel_in_background = [cancelled.cancelled.clone()]
	assert complete_inline_task(mut cancelled, mut host) == none
	editor.show_inline = false
	editor.refresh_inline_diagnostics(true, mut host)
	assert host.notifications == 1 && host.cancellations.load() == 3
}

fn test_inline_weak_editor_expiry_after_timer_and_zero_debounce() {
	mut host := make_host(samples())
	mut entity := handle(1)
	mut editor := editor_state(&entity)
	editor.refresh_inline_diagnostics(true, mut host)
	mut task := host.take_inline()
	entity.drop()
	assert complete_inline_task(mut task, mut host) == none
	assert host.timers == [u64(12)] && host.snapshot_reads == 0 && host.background_runs == 0
	second := handle(2)
	mut state := editor_state(&second)
	host.inline_config = InlineSettings{ update_debounce_ms: 0 }
	state.refresh_inline_diagnostics(true, mut host)
	mut zero := host.take_inline()
	completion := complete_inline_task(mut zero, mut host) or { panic('missing') }
	finish_inline(mut state, completion, mut host)
	assert host.timers == [u64(12)]
}

fn inline_value(anchor Anchor, group u64) InlineEntry {
	return InlineEntry{ anchor: anchor, diagnostic: InlineDiagnostic{ message: 'x'.to_owned(), group_id: group } }
}

fn test_remove_invalid_inline_entries_short_circuits_unaffected_anchors() {
	mut host := make_host(samples())
	entity := handle(1)
	mut editor := editor_state(&entity)
	snapshot := host.snapshot.clone()
	editor.inline_diagnostics = [inline_value(Anchor{ id: 0 }, 0),
		inline_value(Anchor{ id: 1, buffer_id: u64(2), raw_text_anchor: u64(91) }, 1),
		inline_value(Anchor{ id: 2, buffer_id: u64(1) }, 2),
		inline_value(Anchor{ id: 3, buffer_id: u64(1), raw_text_anchor: u64(90) }, 3),
		inline_value(Anchor{ id: 4, buffer_id: u64(1), raw_text_anchor: u64(91) }, 4)]
	host.invalid_anchors = [u64(91)]
	editor.remove_invalid_inline_diagnostics(&[u64(1), 1], false, &snapshot, mut host)
	assert editor.inline_diagnostics.len == 4 && host.excerpt_queries == [u64(90), 91] && host.notifications == 1
	editor.remove_invalid_inline_diagnostics(&[u64(1)], true, &snapshot, mut host)
	assert editor.inline_diagnostics.len == 2 && host.excerpt_queries == [u64(90), 91] && host.notifications == 2
	editor.remove_invalid_inline_diagnostics(&[u64(99)], false, &snapshot, mut host)
	assert host.notifications == 2
}

fn test_pull_guard_branches_and_weak_project_capture() {
	mut host := make_host(samples())
	entity := handle(1)
	mut editor := editor_state(&entity)
	editor.active = .all
	assert editor.pull_diagnostics(1, mut host) == none
	editor.active = .none
	editor.diagnostics_allowed = false
	assert editor.pull_diagnostics(1, mut host) == none
	editor.diagnostics_allowed = true
	host.pull_config = PullSettings{ enabled: false }
	assert editor.pull_diagnostics(1, mut host) == none
	host.pull_config = PullSettings{ enabled: true, debounce_ms: 0 }
	assert editor.pull_diagnostics(1, mut host) != none
	assert host.projects[0].strong_count() == 1 && host.spawned_pulls == 1
	mut task := host.take_pull()
	complete_pull_task(mut task, mut host)
	assert host.timers == [u64(0)] && host.begin_pulls == 1 && host.document_pulls == [u64(1)]
	assert host.projects[0].strong_count() == 1
	host.clear_buffers()
	assert editor.pull_diagnostics(1, mut host) == none
	host.clear_projects()
	assert editor.pull_diagnostics(1, mut host) == none
}

fn test_pull_failure_still_updates_document_and_releases_buffer_capture() {
	mut host := make_host(samples())
	entity := handle(1)
	mut editor := editor_state(&entity)
	weak := host.buffers[0].downgrade()
	host.pull_failure = true
	editor.pull_diagnostics(1, mut host) or { panic('not scheduled') }
	assert host.buffers[0].strong_count() == 2
	host.clear_buffers()
	mut task := host.take_pull()
	complete_pull_task(mut task, mut host)
	assert host.errors == ['pull failed'] && host.document_pulls == [u64(1)] && host.pull_drops.load() == 1
	assert weak.upgrade() == none
	complete_pull_task(mut task, mut host)
	assert host.document_pulls.len == 1
}

fn test_expired_project_skips_first_update_and_logs_second_update_failure() {
	mut host := make_host(samples())
	entity := handle(1)
	mut editor := editor_state(&entity)
	weak := host.projects[0].downgrade()
	editor.pull_diagnostics(1, mut host) or { panic('not scheduled') }
	host.drop_project_on_timer = true
	mut task := host.take_pull()
	complete_pull_task(mut task, mut host)
	assert weak.upgrade() == none && host.begin_pulls == 0 && host.expired_logs == 1
	assert host.document_pulls.len == 0 && host.errors.len == 0
}

fn test_update_state_and_inline_toggle_notify_and_mark_scrollbar() {
	mut host := make_host(samples())
	entity := handle(1)
	mut editor := editor_state(&entity)
	editor.diagnostics_allowed = false
	editor.update_diagnostics_state(mut host)
	assert !editor.scrollbar_dirty && host.notifications == 0
	editor.diagnostics_allowed = true
	editor.update_diagnostics_state(mut host)
	assert editor.scrollbar_dirty && host.notifications == 1 && host.inline_tasks.len == 1
	editor.toggle_inline_diagnostics(mut host)
	assert !editor.show_inline_diagnostics() && host.notifications == 2 && host.cancellations.load() == 1
}
