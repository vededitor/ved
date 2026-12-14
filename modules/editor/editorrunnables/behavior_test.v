// vtest vflags: -ownership
// SPDX-License-Identifier: GPL-3.0-or-later
module editorrunnables

struct TestResource {
	id u64
}

fn (value &TestResource) identity() u64 { return value.id }

fn (mut value TestResource) drop() {}

fn fake_handle(id u64) NativeHandle { return native_handle(TestResource{id}) }

fn make_template(id u64, tags []string) TaskTemplate {
	return TaskTemplate{ native: fake_handle(id), tags: tags }
}

fn make_binding(kind SourceClass, id u64, tag string) TemplateBinding {
	return TemplateBinding{ kind: TaskSourceKind{ kind: kind, worktree_id: id, id_base: 'source', path: 'path', language: 'V' }, template: make_template(id, [tag]) }
}

fn buffer_info(id u64) BufferInfo {
	return BufferInfo{ native: fake_handle(id), id: id, version: Global{ values: [u32(1)] }, has_file: true, language: [fake_handle(90)], lsp_source: 'vls', visible: true, lsp_relevant: true }
}

fn make_location(buffer_id u64, start u64, end u64) Location {
	return Location{ buffer: buffer_info(buffer_id), range: OffsetRange{start, end}, start: Point{u32(start / 10), u32(start % 10)}, end: Point{u32(end / 10), u32(end % 10)}, start_anchor: Anchor{ buffer_id: buffer_id, offset: start } }
}

fn make_runnable(start u64, end u64, tags []string) RunnableRange {
	return RunnableRange{
		run_range:      AnchorRange{ start: Anchor{ buffer_id: 1, offset: start }, end: Anchor{ buffer_id: 1, offset: end } }
		full_range:     OffsetRange{start, end}
		buffer_id:      1
		runnable:       Runnable{ buffer_id: 1, language: fake_handle(90), tags: tags }
		extra_captures: {
			'name': 'runnable'
		}
	}
}

fn make_tasks(start u64, end u64) RunnableTasks {
	return RunnableTasks{ templates: [make_binding(.language, 10, 'test')], offset: Anchor{ buffer_id: 1, offset: start }, context_range: OffsetRange{start, end} }
}

struct PendingRefresh implements Owned {
	ticket int
mut:
	job RefreshJob
}

struct TestNode implements Copy {
	parent int
	range  OffsetRange
}

struct Probe {
mut:
	workspaces        []NativeHandle
	snapshots         []Snapshot
	locations         []Location
	ranges            []RunnableRange
	lsp               []LspTask
	templates         []TemplateBinding
	contexts          []TaskContext
	nodes             []TestNode
	queue             []PendingRefresh
	spawns            []SpawnTask
	callbacks         []CompletionCallback
	scheduled         []ResolvedBinding
	variables         map[string]string
	events            []string
	next_ticket       int
	timer_ready       bool = true
	lsp_pending       bool
	scan_pending      bool
	templates_pending bool
	context_pending   bool
	context_failed    bool
	collab            bool
	prefer            bool
	inventory         bool = true
	template_calls    int
	scan_calls        int
	lsp_calls         int
	scheduled_drops   int
	notifications     int
	last_query        AnchorRange
}

struct TestServices implements Drop {
	probe SharedCell[Probe]
}

fn (mut api TestServices) drop() { api.probe.drop() }

fn (api &TestServices) snapshot(_ &NativeHandle) !Snapshot {
	mut read := read_recover(&api.probe)
	defer { read.drop() }
	return read.get().snapshots[0].clone()
}

fn (api &TestServices) buffer_for_id(_ &NativeHandle, id u64) ?BufferInfo {
	mut read := read_recover(&api.probe)
	defer { read.drop() }
	for b in &read.get().snapshots[0].buffers { if b.id == id { return b.clone() } }
	return none
}

fn (api &TestServices) selected_location(_ &Snapshot) ?Location {
	mut read := read_recover(&api.probe)
	defer { read.drop() }
	if read.get().locations.len == 0 { return none }
	return read.get().locations[0].clone()
}

fn (api &TestServices) refresh_location(value &Location) !Location { return value.clone() }

fn (api &TestServices) prefer_lsp(_ &NativeHandle) bool {
	mut read := read_recover(&api.probe)
	defer { read.drop() }
	return read.get().prefer
}

fn (api &TestServices) buffer_position(snapshot &Snapshot, anchor Anchor) ?BufferPosition {
	for b in &snapshot.buffers {
		if b.id == anchor.buffer_id {
			return BufferPosition{ buffer: b.clone(), offset: anchor.offset }
		}
	}
	return none
}

fn (api &TestServices) point(_ &Snapshot, anchor Anchor) Point {
	return Point{u32(anchor.offset / 10), u32(anchor.offset % 10)}
}

fn (api &TestServices) offset_to_point(_ &BufferInfo, offset u64) Point {
	return Point{u32(offset / 10), u32(offset % 10)}
}

fn (api &TestServices) buffer_line_for_row(snapshot &Snapshot, row u32) ?BufferLine {
	if snapshot.buffers.len == 0 || row >= 1000 { return none }
	return BufferLine{ buffer_id: snapshot.buffers[0].id, start: Point{row, 0}, end: Point{row, 10} }
}

fn (api &TestServices) display_row_to_buffer_line(snapshot &Snapshot, row u32) ?BufferLine {
	return api.buffer_line_for_row(snapshot, row + 10)
}

fn (api &TestServices) anchor_in_excerpt(_ &Snapshot, anchor Anchor) ?Anchor {
	if anchor.excerpt_id == 999 { return none }
	return anchor
}

fn (api &TestServices) syntax_cursor(_ &BufferInfo, _ u64) ?SyntaxCursor {
	mut read := read_recover(&api.probe)
	defer { read.drop() }
	if read.get().nodes.len == 0 { return none }
	return TestCursor{ nodes: read.get().nodes.clone() }
}

struct TestCursor implements Drop {
mut:
	nodes []TestNode
	index int
}

fn (cursor &TestCursor) node() SyntaxNode {
	return SyntaxNode{ range: cursor.nodes[cursor.index].range }
}

fn (mut cursor TestCursor) goto_first_child_for_byte(offset u64) bool {
	for i, n in cursor.nodes {
		if n.parent == cursor.index && n.range.end >= offset {
			cursor.index = i
			return true
		}
	}
	return false
}

fn (mut cursor TestCursor) goto_next_sibling() bool {
	parent := cursor.nodes[cursor.index].parent
	for i in cursor.index + 1 .. cursor.nodes.len {
		if cursor.nodes[i].parent == parent {
			cursor.index = i
			return true
		}
	}
	return false
}

fn (mut cursor TestCursor) goto_parent() bool {
	parent := cursor.nodes[cursor.index].parent
	if parent < 0 { return false }
	cursor.index = parent
	return true
}

fn (mut cursor TestCursor) drop() {
	unsafe { cursor.nodes.free() }
}

fn (api &TestServices) is_via_collab(_ &NativeHandle) bool {
	mut read := read_recover(&api.probe)
	defer { read.drop() }
	return read.get().collab
}

struct TestTimer implements Drop {
	probe SharedCell[Probe]
}

fn (mut future TestTimer) ready() bool {
	mut read := read_recover(&future.probe)
	defer { read.drop() }
	return read.get().timer_ready
}

fn (mut future TestTimer) drop() { future.probe.drop() }

fn (api &TestServices) timer(milliseconds u64) TimerFuture {
	assert milliseconds == 50
	return TestTimer{ probe: api.probe.clone() }
}

struct TestLsp implements Drop {
	probe SharedCell[Probe]
}

fn (mut future TestLsp) poll() LspPoll {
	mut read := read_recover(&future.probe)
	defer { read.drop() }
	return LspPoll{ pending: read.get().lsp_pending, tasks: read.get().lsp.clone() }
}

fn (mut future TestLsp) drop() { future.probe.drop() }

fn (api &TestServices) lsp_tasks(project NativeHandle, sources map[string][]u64) !LspFuture {
	drop_owned(project)
	drop_owned(sources)
	mut write := write_recover(&api.probe)
	mut p := unsafe { write.get() }
	p.lsp_calls++
	write.drop()
	return TestLsp{ probe: api.probe.clone() }
}

struct TestScan implements Drop {
	probe SharedCell[Probe]
}

fn (mut future TestScan) poll() ScanPoll {
	mut read := read_recover(&future.probe)
	defer { read.drop() }
	return ScanPoll{ pending: read.get().scan_pending, ranges: read.get().ranges.clone() }
}

fn (mut future TestScan) drop() { future.probe.drop() }

fn (api &TestServices) scan_runnables(snapshot Snapshot, query AnchorRange) ScanFuture {
	drop_owned(snapshot)
	mut write := write_recover(&api.probe)
	mut p := unsafe { write.get() }
	p.scan_calls++
	p.last_query = query
	write.drop()
	return TestScan{ probe: api.probe.clone() }
}

fn (api &TestServices) inventory_selection(_ &NativeHandle, _ u64) !InventorySelection {
	mut read := read_recover(&api.probe)
	defer { read.drop() }
	if !read.get().inventory { return InventorySelection{} }
	return InventorySelection{ inventory: [fake_handle(500)], buffer: [fake_handle(1)], worktree_id: 1 }
}

struct TestTemplates implements Drop {
	probe SharedCell[Probe]
}

fn (mut future TestTemplates) poll() TemplatesPoll {
	mut read := read_recover(&future.probe)
	defer { read.drop() }
	return TemplatesPoll{ pending: read.get().templates_pending, templates: read.get().templates.clone() }
}

fn (mut future TestTemplates) drop() { future.probe.drop() }

fn (api &TestServices) list_tasks(_ &NativeHandle, _ &[]NativeHandle, _ &NativeHandle, _ ?u64) TemplatesFuture {
	mut write := write_recover(&api.probe)
	mut p := unsafe { write.get() }
	p.template_calls++
	write.drop()
	return TestTemplates{ probe: api.probe.clone() }
}

fn compare_text(a string, b string) int {
	return if a == b {
		0
	} else if a < b {
		-1
	} else {
		1
	}
}

fn (api &TestServices) compare_sources(a &TaskSourceKind, b &TaskSourceKind) int {
	if a.kind != b.kind { return if int(a.kind) < int(b.kind) { -1 } else { 1 } }
	if a.worktree_id != b.worktree_id { return if a.worktree_id < b.worktree_id { -1 } else { 1 } }
	x := compare_text(a.path, b.path)
	if x != 0 { return x }
	x2 := compare_text(a.id_base, b.id_base)
	if x2 != 0 { return x2 }
	return compare_text(a.language, b.language)
}

fn (api &TestServices) source_id_base(source &TaskSourceKind) string {
	return source.id_base.clone()
}

fn (api &TestServices) resolve_template(value &TaskTemplate, _ &string, _ &TaskContext) ?ResolvedTask {
	if value.native.identity() == 0 { return none }
	return ResolvedTask{ native: value.native.clone() }
}

struct TestContext implements Drop {
	probe SharedCell[Probe]
}

fn (mut future TestContext) poll() ContextPoll {
	mut read := read_recover(&future.probe)
	defer { read.drop() }
	return ContextPoll{ pending: read.get().context_pending, failed: read.get().context_failed, contexts: read.get().contexts.clone() }
}

fn (mut future TestContext) drop() { future.probe.drop() }

fn (api &TestServices) task_context_for_location(project NativeHandle, variables map[string]string, location Location) ContextFuture {
	drop_owned(project)
	drop_owned(location)
	mut write := write_recover(&api.probe)
	mut p := unsafe { write.get() }
	p.variables = variables
	write.drop()
	return TestContext{ probe: api.probe.clone() }
}

fn (api &TestServices) build_tasks_context(_ &NativeHandle, _ &BufferInfo, _ u32, value &RunnableTasks) ContextFuture {
	mut write := write_recover(&api.probe)
	mut p := unsafe { write.get() }
	p.variables = value.extra_variables.clone()
	write.drop()
	return TestContext{ probe: api.probe.clone() }
}

struct TestScheduled implements Drop {
	probe  SharedCell[Probe]
	ticket int
}

fn (mut scheduled TestScheduled) drop() {
	mut write := write_recover(&scheduled.probe)
	mut p := unsafe { write.get() }
	p.scheduled_drops++
	for i in 0 .. p.queue.len {
		if p.queue[i].ticket == scheduled.ticket {
			p.queue.delete(i)
			break
		}
	}
	write.drop()
	scheduled.probe.drop()
}

fn (api &TestServices) schedule_refresh(job RefreshJob) ScheduledTask {
	mut write := write_recover(&api.probe)
	mut p := unsafe { write.get() }
	p.next_ticket++
	ticket := p.next_ticket
	p.queue << PendingRefresh{ ticket: ticket, job: job }
	write.drop()
	return TestScheduled{ probe: api.probe.clone(), ticket: ticket }
}

fn (api &TestServices) detach_spawn(job SpawnTask) {
	mut write := write_recover(&api.probe)
	mut p := unsafe { write.get() }
	p.spawns << job
	write.drop()
}

fn (api &TestServices) schedule_resolved_task(_ &NativeHandle, kind TaskSourceKind, task ResolvedTask, omit bool, completion CompletionCallback) {
	assert !omit
	mut write := write_recover(&api.probe)
	mut p := unsafe { write.get() }
	p.scheduled << ResolvedBinding{ kind: kind, task: task }
	p.callbacks << completion
	write.drop()
}

fn (api &TestServices) notify() {
	mut write := write_recover(&api.probe)
	mut p := unsafe { write.get() }
	p.notifications++
	write.drop()
}

fn event(probe &SharedCell[Probe], name string) {
	mut write := write_recover(probe)
	mut p := unsafe { write.get() }
	p.events << name
	write.drop()
}

fn (api &TestServices) focus_editor() { event(&api.probe, 'focus') }

fn (api &TestServices) toggle_code_actions(row u32, quick bool) {
	event(&api.probe, 'toggle:${row}:${quick}')
}

fn (api &TestServices) gutter_context_menu(row u32, breakpoint ?Anchor, position ScreenPoint) {
	event(&api.probe, 'gutter:${row}:${breakpoint != none}:${int(position.x)}')
}

fn setup() (SharedCell[Editor], SharedCell[Probe]) {
	snapshot := Snapshot{ native: fake_handle(800), buffers: [buffer_info(1)], singleton: 1, cursor: Anchor{ buffer_id: 1, offset: 25 }, cursor_row: 2, visible_range: AnchorRange{ start: Anchor{ offset: 10 }, end: Anchor{ offset: 90 } } }
	probe := shared_cell(Probe{ snapshots: [snapshot], contexts: [TaskContext{ native: fake_handle(700) }], templates: [make_binding(.language, 10, 'test')] })
	workspace := fake_handle(602)
	{
		mut write := write_recover(&probe)
		mut p := unsafe { write.get() }
		p.workspaces << workspace.clone()
		write.drop()
	}
	owner := new_editor(TestServices{ probe: probe.clone() }, fake_handle(600), [fake_handle(601)], [workspace.downgrade()])
	return owner, probe
}

fn poll_refresh(probe &SharedCell[Probe]) bool {
	mut write := write_recover(probe)
	mut p := unsafe { write.get() }
	mut pending := p.queue.pop()
	write.drop()
	done := pending.job.poll()
	if !done {
		mut w := write_recover(probe)
		mut q := unsafe { w.get() }
		q.queue << pending
		w.drop()
	}
	return done
}

fn poll_spawn(probe &SharedCell[Probe]) bool {
	mut write := write_recover(probe)
	mut p := unsafe { write.get() }
	mut pending := p.spawns.pop()
	write.drop()
	done := pending.poll()
	if !done {
		mut w := write_recover(probe)
		mut q := unsafe { w.get() }
		q.spawns << pending
		w.drop()
	}
	return done
}

fn test_versions_sorted_ranges_and_status_cleanup() {
	owner, probe := setup()
	mut guard := write_recover(&owner)
	mut editor := unsafe { guard.get() }
	editor.insert_runnables(1, Global{ values: [u32(2), 1] }, 5, make_tasks(50, 70))
	editor.insert_runnables(1, Global{ values: [u32(2), 1] }, 1, make_tasks(10, 40))
	editor.insert_runnables(1, Global{ values: [u32(1), 2] }, 1, make_tasks(100, 200))
	assert editor.runnables.runnables(TaskKey{1, 1})?.context_range.start == 10
	assert editor.runnables.has_cached(1, &Global{ values: [u32(1), 1] })
	assert !editor.runnables.has_cached(1, &Global{ values: [u32(2), 2] })
	assert editor.runnable_task_key_for_offset(1, 30)? == TaskKey{1, 1}
	assert editor.runnable_task_key_for_offset(1, 40)? == TaskKey{1, 5}
	assert editor.runnable_task_key_for_offset(1, 70) == none
	mut iterator := editor.runnables.all_runnables()
	assert iterator.next()?.context_range.start == 10
	assert iterator.next()?.context_range.start == 50
	assert iterator.next() == none
	editor.set_runnable_task_status(1, 1, .running)
	editor.set_runnable_task_status(2, 1, .passed)
	editor.clear_runnables(1)
	assert editor.runnable_task_status(1, 1) == none
	assert editor.runnable_task_status(2, 1)? == .passed
	editor.clear_runnables(none)
	assert editor.runnables.statuses.len == 0
	guard.drop()
	mut read := read_recover(&probe)
	assert read.get().notifications == 2
	read.drop()
}

fn test_templates_stable_priority_duplicates_and_consumed_tags() {
	owner, probe := setup()
	{
		mut write := write_recover(&probe)
		mut p := unsafe { write.get() }
		p.templates = [make_binding(.language, 10, 'test'), make_binding(.worktree, 2, 'test'),
			make_binding(.abs_path, 3, 'test'), make_binding(.worktree, 1, 'test')]
		write.drop()
	}
	mut read := read_recover(&owner)
	editor := read.get()
	mut value := Runnable{ buffer_id: 1, language: fake_handle(90), tags: ['test', 'test'] }
	mut pending := templates_with_tags(editor.services.clone(), &editor.project[0], mut value)!
	read.drop()
	assert value.tags.len == 0
	result := pending.poll()
	assert !result.pending && result.templates.len == 2
	assert result.templates[0].kind.worktree_id == 1 && result.templates[1].kind.worktree_id == 1
	mut probe_read := read_recover(&probe)
	assert probe_read.get().template_calls == 2
	probe_read.drop()
}

fn test_lsp_source_filters_display_rows_and_nested_capture_context() {
	owner, probe := setup()
	{
		mut write := write_recover(&probe)
		mut p := unsafe { write.get() }
		p.locations = [make_location(1, 25, 25)]
		p.snapshots = [Snapshot{
			native:  fake_handle(800)
			buffers: [buffer_info(1),
				BufferInfo{ native: fake_handle(2), id: 2, has_file: true, lsp_source: 'vls', visible: false, lsp_relevant: true },
				BufferInfo{ native: fake_handle(3), id: 3, has_file: true, lsp_source: 'off', visible: true, lsp_relevant: true }]
			cursor:  Anchor{ buffer_id: 1, offset: 25 }
		}]
		write.drop()
	}
	mut guard := write_recover(&owner)
	mut editor := unsafe { guard.get() }
	editor.lsp_enabled['off'] = false
	assert editor.lsp_task_sources(true, false)['vls'] == [u64(1)]
	assert editor.lsp_task_sources(false, false)['vls'] == [u64(1), 2]
	editor.insert_runnables(1, Global{ values: [u32(1)] }, 0, RunnableTasks{
		context_range:   OffsetRange{0, 100}
		extra_variables: {
			'name':  'outer'
			'other': 'keep'
		}
	})
	editor.insert_runnables(1, Global{ values: [u32(1)] }, 2, RunnableTasks{
		context_range:   OffsetRange{20, 30}
		extra_variables: {
			'name': 'inner'
		}
	})
	assert editor.lsp_task_sources(true, true).len == 0
	assert editor.runnable_task_key_for_display_row(2)? == TaskKey{1, 12}
	mut context := editor.task_context()
	guard.drop()
	assert context.poll().contexts.len == 1
	mut p_read := read_recover(&probe)
	assert p_read.get().variables == {
		'name':  'inner'
		'other': 'keep'
	}
	p_read.drop()
}

fn test_enclosing_node_boundary_and_closest_fallback() {
	owner, probe := setup()
	{
		mut write := write_recover(&probe)
		mut p := unsafe { write.get() }
		p.nodes = [TestNode{-1, OffsetRange{0, 100}}, TestNode{0, OffsetRange{10, 25}},
			TestNode{0, OffsetRange{25, 40}}]
		write.drop()
	}
	mut guard := write_recover(&owner)
	mut editor := unsafe { guard.get() }
	editor.insert_runnables(1, Global{ values: [u32(1)] }, 1, make_tasks(10, 25))
	editor.insert_runnables(1, Global{ values: [u32(1)] }, 2, make_tasks(25, 40))
	assert editor.find_enclosing_node_task()?.row == 2
	assert editor.find_closest_task()?.row == 2
	guard.drop()
}

fn test_refresh_debounce_cache_lsp_merge_and_invalidation() {
	owner, probe := setup()
	{
		mut write := write_recover(&probe)
		mut p := unsafe { write.get() }
		p.timer_ready = false
		p.ranges = [make_runnable(20, 40, ['test'])]
		p.lsp = [LspTask{ kind: TaskSourceKind{ kind: .lsp, language: 'V' }, location: [make_location(1, 20, 40)], template: make_template(20, ['test']) }]
		write.drop()
	}
	refresh_runnables(&owner, none)
	assert !poll_refresh(&probe)
	{
		mut write := write_recover(&probe)
		mut p := unsafe { write.get() }
		assert p.scan_calls == 0
		p.timer_ready = true
		write.drop()
	}
	assert poll_refresh(&probe)
	assert owner.strong_count() == 1
	{
		mut read := read_recover(&owner)
		assert read.get().runnables.runnables(TaskKey{1, 2})?.templates.len == 2
		read.drop()
	}
	refresh_runnables(&owner, none)
	{
		mut read := read_recover(&probe)
		assert read.get().next_ticket == 1
		assert read.get().last_query.start.kind == .minimum
		assert read.get().last_query.end.kind == .maximum
		assert read.get().snapshots[0].native.strong_count() == 1
		assert read.get().snapshots[0].buffers[0].native.strong_count() == 1
		read.drop()
	}
	{
		mut guard := write_recover(&owner)
		mut editor := unsafe { guard.get() }
		editor.set_runnable_task_status(1, 2, .passed)
		guard.drop()
	}
	{
		mut write := write_recover(&probe)
		mut p := unsafe { write.get() }
		p.prefer = true
		p.snapshots = [Snapshot{ native: fake_handle(800), buffers: [BufferInfo{ native: fake_handle(1), id: 1, version: Global{ values: [u32(2)] }, has_file: true, language: [fake_handle(90)], lsp_source: 'vls', visible: true, lsp_relevant: true }], singleton: 1, cursor: Anchor{ buffer_id: 1, offset: 25 }, cursor_row: 2 }]
		write.drop()
	}
	refresh_runnables(&owner, 1)
	assert poll_refresh(&probe)
	{
		mut read := read_recover(&owner)
		assert read.get().runnable_task_status(1, 2) == none
		assert read.get().runnables.runnables(TaskKey{1, 2})?.templates.len == 1
		assert read.get().runnables.runnables(TaskKey{1, 2})?.templates[0].kind.kind == .lsp
		read.drop()
	}
}

fn test_refresh_collaboration_and_disabled_clear() {
	owner, probe := setup()
	{
		mut write := write_recover(&probe)
		mut p := unsafe { write.get() }
		p.collab = true
		write.drop()
	}
	refresh_runnables(&owner, none)
	assert poll_refresh(&probe)
	{
		mut read := read_recover(&probe)
		assert read.get().scan_calls == 0
		read.drop()
	}
	{
		mut guard := write_recover(&owner)
		mut editor := unsafe { guard.get() }
		editor.insert_runnables(1, Global{}, 1, make_tasks(10, 20))
		editor.full_mode = false
		guard.drop()
	}
	refresh_runnables(&owner, none)
	{
		mut read := read_recover(&owner)
		assert read.get().runnables.buffers.len == 0
		read.drop()
	}
}

fn test_spawn_completion_and_reveal_status() {
	owner, probe := setup()
	{
		mut guard := write_recover(&owner)
		mut editor := unsafe { guard.get() }
		editor.insert_runnables(1, Global{}, 2, make_tasks(20, 40))
		guard.drop()
	}
	spawn_nearest_task(&owner, .never)
	assert poll_spawn(&probe)
	assert owner.strong_count() == 1
	{
		mut read := read_recover(&owner)
		assert read.get().runnable_task_status(1, 2)? == .running
		read.drop()
	}
	mut write := write_recover(&probe)
	mut p := unsafe { write.get() }
	assert p.scheduled.len == 1
	assert p.scheduled[0].task.reveal == .never
	assert p.snapshots[0].native.strong_count() == 1
	assert p.snapshots[0].buffers[0].native.strong_count() == 1
	callback := p.callbacks.pop()
	write.drop()
	callback.complete(.cancelled)
	{
		mut read := read_recover(&owner)
		assert read.get().runnable_task_status(1, 2)? == .failed
		read.drop()
	}
	assert status_from_result(.success) == .passed
	assert status_from_result(.spawn_failed) == .failed
	{
		mut guard := write_recover(&probe)
		mut data := unsafe { guard.get() }
		data.workspaces.clear()
		guard.drop()
	}
	spawn_nearest_task(&owner, .never)
	assert poll_spawn(&probe)
	{
		mut read := read_recover(&probe)
		assert read.get().scheduled.len == 1
		read.drop()
	}
}

fn test_indicator_colors_and_click_dispatch() {
	owner, probe := setup()
	indicator := render_run_indicator(&owner, true, Anchor{ buffer_id: 1, offset: 10 }, .running, 3)
	assert indicator.icon == .play_outlined && indicator.color == .accent && indicator.active && indicator.square && indicator.extra_small
	indicator.click(ClickEvent{ kind: .keyboard })
	indicator.click(ClickEvent{ kind: .mouse, button: .right })
	indicator.right_click(ClickEvent{ kind: .mouse, button: .right, position: ScreenPoint{7, 8} })
	assert render_run_indicator(&owner, false, none, .passed, 1).icon == .check
	assert render_run_indicator(&owner, false, none, .failed, 1).color == .error
	assert render_run_indicator(&owner, false, none, none, 1).color == .muted
	mut read := read_recover(&probe)
	assert read.get().events == ['focus', 'toggle:3:true', 'focus', 'toggle:3:false', 'gutter:3:true:7']
	read.drop()
}

struct DropCount {
mut:
	count int
}

struct TrackedResource implements Drop {
	probe SharedCell[DropCount]
}

fn (value &TrackedResource) identity() u64 { return 777 }

fn (mut value TrackedResource) drop() {
	mut write := write_recover(&value.probe)
	mut p := unsafe { write.get() }
	p.count++
	write.drop()
	value.probe.drop()
}

fn create_weak(probe &SharedCell[DropCount]) WeakNativeHandle {
	mut handle := native_handle(TrackedResource{ probe: probe.clone() })
	mut copy := handle.clone()
	assert handle.strong_count() == 2
	weak := copy.downgrade()
	copy.drop()
	assert handle.strong_count() == 1
	handle.drop()
	return weak
}

fn test_native_owner_clone_final_drop_and_weak_expiry() {
	probe := shared_cell(DropCount{})
	weak := create_weak(&probe)
	assert weak.upgrade() == none
	mut read := read_recover(&probe)
	assert read.get().count == 1
	read.drop()
}
