// vtest vflags: -ownership
// SPDX-License-Identifier: GPL-3.0-or-later
module textdiffview

import sync.arc

struct NoRelease implements Drop, NativeRelease {}

fn (mut _ NoRelease) release(_ u64) {}

fn (mut _ NoRelease) drop() {}

fn handle(id u64) arc.Arc[NativeHandle] { return native_handle(id, NoRelease{}) }

struct CounterRelease implements Drop, NativeRelease {
mut:
	count arc.Atomic[int]
}

fn (mut release CounterRelease) release(_ u64) { release.count.add(1) }

@[markused]
fn (mut release CounterRelease) drop() { release.count.drop() }

enum TrackedOwner {
	source_editor
	source_buffer
	clipboard
	diff
	splittable
	rhs
}

struct OwnerProbe implements Drop {
	kind     TrackedOwner
	weak     arc.Weak[NativeHandle]
	releases arc.Atomic[int]
}

@[markused]
fn (mut probe OwnerProbe) drop() {
	probe.weak.drop()
	probe.releases.drop()
}

struct OwnedRelease implements NativeRelease, Drop {
mut:
	owners   []arc.Arc[NativeHandle]
	releases arc.Atomic[int]
}

fn (mut release OwnedRelease) release(_ u64) { release.releases.add(1) }

@[markused]
fn (mut release OwnedRelease) drop() {
	release_handles(mut release.owners)
	release.releases.drop()
	unsafe { release.owners.free() }
}

struct UpdateRelease implements Drop, NativeRelease {
mut:
	owners []arc.Arc[NativeHandle]
	text   arc.Arc[string]
	count  arc.Atomic[int]
}

fn (mut release UpdateRelease) release(_ u64) { release.count.add(1) }

@[markused]
fn (mut release UpdateRelease) drop() {
	release_handles(mut release.owners)
	release.text.drop()
	release.count.drop()
	unsafe { release.owners.free() }
}

struct JobBox implements Drop {
	wake arc.Atomic[bool]
mut:
	tasks []RecalculateTask
}

@[markused]
fn (mut box JobBox) drop() {
	for box.tasks.len > 0 {
		mut task := box.tasks.pop()
		task.drop()
	}
	unsafe { box.tasks.free() }
	box.wake.drop()
}

struct JobRelease implements Drop, NativeRelease {
mut:
	box   arc.Arc[JobBox]
	count arc.Atomic[int]
}

fn (mut release JobRelease) release(_ u64) { release.count.add(1) }

@[markused]
fn (mut release JobRelease) drop() {
	release.box.drop()
	release.count.drop()
}

struct MockHost {
mut:
	probes           []OwnerProbe
	next_id          u64            = 100
	texts            map[u64]string = {
		u64(2): 'one\ntwo\nthree\n'.to_owned()
	}
	snapshots        map[u64]string
	selection        PointRange = PointRange{ start: Point{ column: 1 }, end: Point{ row: 1, column: 2 } }
	max_point        Point      = Point{ row: 3 }
	has_selection    bool       = true
	maps_selection   bool       = true
	selected         []PointRange
	clipboard_id     u64
	language         bool = true
	registry         bool = true
	languages        []u64
	registries       []u64
	read_only        []u64
	restores         []u64
	anchors          PointRange
	rebased          PointRange = PointRange{ start: Point{ row: 5 }, end: Point{ row: 7 } }
	update_ready     bool       = true
	update_count     int
	snapshot_sets    int
	update_sources   []string
	update_bases     []string
	update_texts     []arc.Weak[string]
	update_releases  arc.Atomic[int] = arc.new_atomic(0)
	views            []TextDiffView
	view_ids         []u64
	active_views     []arc.Arc[NativeHandle]
	add_flags        []bool
	excerpt_ranges   []PointRange
	context_lines    u32       = 999
	style            DiffStyle = .split
	hidden_renderers []u64
	version_matches  bool = true
	sends            int
	watch_ready      bool
	watch_values     []WatchPoll
	watch_index      int
	watch_polls      int
	subscriptions    []SourceSubscription
	source_title     string      = 'source.rs'.to_owned()
	first_selection  ?PointRange = PointRange{ start: Point{ row: 1, column: 2 }, end: Point{ row: 1, column: 4 } }
	compact_path     ?string     = '~/source.rs'.to_owned()
	jobs             []arc.Weak[JobBox]
	job_releases     arc.Atomic[int] = arc.new_atomic(0)
	timer_ready      bool
	timers           []u64
	timer_polls      int
	timer_registered bool
	requeue_requests int
	timer_releases   arc.Atomic[int] = arc.new_atomic(0)
	logs             []string
	delegations      []string
	last_save        SaveOptions
}

fn (mut host MockHost) next() u64 {
	host.next_id++
	return host.next_id
}

fn (mut host MockHost) tracked_owner(kind TrackedOwner, id u64, owners []arc.Arc[NativeHandle]) arc.Arc[NativeHandle] {
	releases := arc.new_atomic(0)
	value := native_handle(id, OwnedRelease{ owners: owners, releases: releases.clone() })
	host.probes << OwnerProbe{ kind: kind, weak: value.downgrade(), releases: releases }
	return value
}

fn (host &MockHost) owner_alive(kind TrackedOwner) bool {
	mut found := false
	for index in 0 .. host.probes.len {
		if host.probes[index].kind == kind {
			found = true
			mut value := host.probes[index].weak.upgrade() or { continue }
			value.drop()
			return true
		}
	}
	assert found
	return false
}

fn (host &MockHost) owner_releases(kind TrackedOwner) int {
	mut count := 0
	for index in 0 .. host.probes.len {
		if host.probes[index].kind == kind { count += host.probes[index].releases.load() }
	}
	return count
}

fn (mut host MockHost) newest_buffer_selection(_ u64) ?SelectionData {
	if !host.has_selection { return none }
	return SelectionData{ buffer: host.tracked_owner(.source_buffer, 2, []arc.Arc[NativeHandle]{}), range: host.selection, max_point: host.max_point }
}

fn (mut host MockHost) buffer_range_in_multibuffer(_ u64, _ u64, range PointRange) ?PointRange {
	if !host.maps_selection { return none }
	return range
}

fn (mut host MockHost) select_source_range(_ u64, range PointRange) { host.selected << range }

fn (mut host MockHost) snapshot(buffer_id u64) arc.Arc[NativeHandle] {
	id := host.next()
	host.snapshots[id] = host.texts[buffer_id].clone()
	return handle(id)
}

fn (mut host MockHost) snapshot_text(id u64) string { return host.snapshots[id].clone() }

fn (mut host MockHost) snapshot_point_to_offset(id u64, point Point) int {
	text := host.snapshots[id].clone()
	mut row := u32(0)
	mut offset := 0
	for offset < text.len && row < point.row {
		if text[offset] == `\n` { row++ }
		offset++
	}
	return offset + int(point.column)
}

fn (mut host MockHost) snapshot_anchor_range_outside(_ u64, range PointRange) AnchorRange {
	host.anchors = range
	return AnchorRange{ start: 10, end: 20 }
}

fn (mut host MockHost) anchor_range_to_points(_ u64, range AnchorRange) PointRange {
	assert range.start == 10 && range.end == 20
	return host.rebased
}

fn (mut host MockHost) new_local_buffer(text string) arc.Arc[NativeHandle] {
	id := host.next()
	host.texts[id] = text
	host.clipboard_id = id
	return host.tracked_owner(.clipboard, id, []arc.Arc[NativeHandle]{})
}

fn (mut host MockHost) buffer_language(_ u64) ?arc.Arc[NativeHandle] {
	if !host.language { return none }
	return handle(70)
}

fn (mut host MockHost) buffer_language_registry(_ u64) ?arc.Arc[NativeHandle] {
	if !host.registry { return none }
	return handle(71)
}

fn (mut host MockHost) set_language_registry(_ u64, registry arc.Arc[NativeHandle]) {
	defer { drop_owned(registry) }
	host.registries << registry.get().id
}

fn (mut host MockHost) set_language(_ u64, language ?arc.Arc[NativeHandle]) {
	if mut value := language {
		defer { value.drop() }
		host.languages << value.get().id
	} else {
		host.languages << u64(0)
	}
}

fn (mut host MockHost) edit_buffer(id u64, range OffsetRange, text string) {
	source := host.texts[id].clone()
	host.texts[id] = source[..range.start] + text + source[range.end..]
}

fn (mut host MockHost) set_capability(id u64, capability Capability) {
	assert capability == .read_only
	host.read_only << id
}

fn (mut host MockHost) new_diff(source &NativeHandle, clipboard arc.Arc[NativeHandle]) arc.Arc[NativeHandle] {
	assert host.snapshots[source.id] == 'one\ntwo\nthree\n'
	assert clipboard.get().id == host.clipboard_id
	return host.tracked_owner(.diff, host.next(), [clipboard])
}

fn (mut host MockHost) set_restore_operations(id u64) { host.restores << id }

fn (mut host MockHost) start_diff_update(_ u64, source arc.Arc[NativeHandle], base arc.Arc[NativeHandle], text arc.Arc[string]) arc.Arc[NativeHandle] {
	host.update_count++
	host.update_sources << host.snapshots[source.get().id].clone()
	host.update_bases << host.snapshots[base.get().id].clone()
	assert *text.get() == host.snapshots[base.get().id]
	host.update_texts << text.downgrade()
	return native_handle(host.next(), UpdateRelease{ owners: [source, base], text: text, count: host.update_releases.clone() })
}

fn (mut host MockHost) poll_diff_update(_ u64) UpdatePoll {
	if !host.update_ready { return UpdatePoll{} }
	return UpdatePoll{ ready: true, updates: [handle(host.next())] }
}

fn (mut host MockHost) set_diff_snapshot(_ u64, update arc.Arc[NativeHandle]) {
	host.snapshot_sets++
	drop_owned(update)
}

fn (mut _ MockHost) workspace_project(_ u64) arc.Arc[NativeHandle] { return handle(4) }

fn (mut host MockHost) allocate_view_identity() arc.Arc[NativeHandle] { return handle(host.next()) }

fn (mut host MockHost) install_view(identity &NativeHandle, view TextDiffView) {
	host.view_ids << identity.id
	host.views << view
}

fn (mut host MockHost) add_to_active_pane(_ u64, view arc.Arc[NativeHandle], activate bool, focus bool) {
	host.active_views << view
	host.add_flags << activate
	host.add_flags << focus
}

fn (mut host MockHost) new_multibuffer(capability Capability) arc.Arc[NativeHandle] {
	assert capability == .read_write
	return handle(host.next())
}

fn (mut host MockHost) set_excerpts(_ u64, buffer arc.Arc[NativeHandle], ranges []PointRange, context u32) {
	defer { drop_owned(buffer) }
	host.excerpt_ranges = ranges
	host.context_lines = context
}

fn (mut _ MockHost) add_diff(_ u64, diff arc.Arc[NativeHandle]) { drop_owned(diff) }

fn (mut host MockHost) diff_view_style() DiffStyle { return host.style }

fn (mut host MockHost) new_splittable_editor(style DiffStyle, multibuffer arc.Arc[NativeHandle], project arc.Arc[NativeHandle], workspace arc.Arc[NativeHandle]) arc.Arc[NativeHandle] {
	assert style == host.style
	return host.tracked_owner(.splittable, host.next(), [multibuffer, project, workspace])
}

fn (mut host MockHost) set_hidden_unstaged_renderer(id u64) { host.hidden_renderers << id }

fn (mut host MockHost) new_watch_channel() WatchChannel {
	return watch_channel(handle(host.next()), handle(host.next()))
}

fn (mut host MockHost) diff_version_matches_source(_ u64, _ u64) bool {
	return host.version_matches
}

fn (mut host MockHost) send_buffer_changes(_ u64) bool {
	host.sends++
	host.watch_ready = true
	return true
}

fn (mut host MockHost) poll_buffer_changes(_ u64) WatchPoll {
	host.watch_polls++
	if host.watch_index < host.watch_values.len {
		index := host.watch_index
		host.watch_index++
		return host.watch_values[index]
	}
	if host.watch_ready {
		host.watch_ready = false
		return .changed
	}
	return .pending
}

fn (mut host MockHost) subscribe_source_buffer(_ u64, subscription SourceSubscription) {
	host.subscriptions << subscription
}

fn (mut host MockHost) source_editor_title(_ u64) string { return host.source_title.clone() }

fn (mut host MockHost) first_disjoint_selection(_ u64) ?PointRange { return host.first_selection }

fn (mut host MockHost) singleton_compact_file_path(_ u64) ?string {
	if path := host.compact_path { return path.clone() }
	return none
}

fn (mut _ MockHost) default_multibuffer_title() string { return 'untitled'.to_owned() }

fn (mut host MockHost) spawn_recalculate(task RecalculateTask) arc.Arc[NativeHandle] {
	box := arc.new(JobBox{ tasks: [task], wake: arc.new_atomic(true) })
	host.jobs << box.downgrade()
	return native_handle(host.next(), JobRelease{ box: box, count: host.job_releases.clone() })
}

fn (mut host MockHost) poll_job() bool {
	mut owner := host.jobs[0].upgrade() or { return true }
	mut box := unsafe { owner.get() }
	box.wake.store(false)
	if box.tasks.len == 0 {
		owner.drop()
		return true
	}
	ready := box.tasks[0].poll(mut host)
	if ready {
		mut task := box.tasks.pop()
		task.drop()
	}
	owner.drop()
	return ready
}

fn (mut host MockHost) wake_job() {
	mut owner := host.jobs[0].upgrade() or { return }
	defer { owner.drop() }
	owner.get().wake.store(true)
}

fn (mut host MockHost) wake_current_task() {
	host.requeue_requests++
	host.wake_job()
}

fn (mut host MockHost) poll_woken_job() ?bool {
	mut owner := host.jobs[0].upgrade() or { return none }
	if !owner.get().wake.load() {
		owner.drop()
		return none
	}
	owner.drop()
	return host.poll_job()
}

fn (mut host MockHost) deliver_timer_wakeup() {
	assert host.timer_registered
	host.timer_ready = true
	host.wake_job()
}

fn (mut host MockHost) start_timer(milliseconds u64) arc.Arc[NativeHandle] {
	assert milliseconds == 250
	id := host.next()
	host.timers << id
	host.timer_registered = false
	return native_handle(id, CounterRelease{ count: host.timer_releases.clone() })
}

fn (mut host MockHost) poll_timer(_ u64) bool {
	host.timer_polls++
	if !host.timer_ready { host.timer_registered = true }
	return host.timer_ready
}

fn (mut host MockHost) focus_handle(id u64) arc.Arc[NativeHandle] {
	host.delegations << 'focus:${id}'
	return handle(800)
}

fn (mut host MockHost) editor_item_events(_ &NativeHandle, mut sink ItemEventSink) {
	host.delegations << 'events'
	sink.emit(.edit)
}

fn (mut host MockHost) deactivate_editor(id u64) { host.delegations << 'deactivate:${id}' }

fn (mut host MockHost) rhs_editor(id u64) arc.Arc[NativeHandle] {
	host.delegations << 'rhs:${id}'
	return host.tracked_owner(.rhs, 900, []arc.Arc[NativeHandle]{})
}

fn (mut host MockHost) for_each_project_item(id u64, mut visitor ProjectItemVisitor) {
	host.delegations << 'items:${id}'
	item := handle(901)
	visitor.visit(99, item.get())
}

fn (mut host MockHost) active_project_path(id u64) ?ProjectPath {
	host.delegations << 'path:${id}'
	return ProjectPath{ worktree_id: 12, path: arc.new('src/main.rs'.to_owned()) }
}

fn (mut host MockHost) set_editor_nav_history(id u64, history arc.Arc[NativeHandle]) {
	defer { drop_owned(history) }
	host.delegations << 'history:${id}:${history.get().id}'
}

fn (mut host MockHost) navigate_editor(id u64, data arc.Arc[NativeHandle]) bool {
	host.delegations << 'navigate:${id}:${data.get().id}'
	return true
}

fn (mut host MockHost) editor_added_to_workspace(id u64, workspace u64) {
	host.delegations << 'workspace:${id}:${workspace}'
}

fn (mut host MockHost) editor_can_save(id u64) bool {
	host.delegations << 'can_save:${id}'
	return true
}

fn (mut host MockHost) save_editor(id u64, options SaveOptions, project arc.Arc[NativeHandle]) arc.Arc[NativeHandle] {
	host.last_save = options
	host.delegations << 'save:${id}:${project.get().id}'
	return handle(902)
}

fn (mut host MockHost) log(_ LogLevel, message string) { host.logs << message }

struct EventSink {
mut:
	values []ItemEvent
}

fn (mut sink EventSink) emit(event ItemEvent) { sink.values << event }

struct Visitor {
mut:
	ids []u64
}

fn (mut visitor Visitor) visit(id u64, item &NativeHandle) {
	visitor.ids << id
	visitor.ids << item.id
}

fn make_view(identity &arc.Arc[NativeHandle], mut host MockHost) TextDiffView {
	return new_text_diff_view(handle(2), handle(1), handle(2), PointRange{}, handle(5), handle(4), handle(3), identity, mut host)
}

fn test_expansion_covers_empty_lines_and_clamps_at_end() {
	maximum := Point{ row: 8, column: 4 }
	assert expand_selection(PointRange{ start: Point{ row: 2, column: 3 }, end: Point{ row: 2, column: 3 } }, maximum) == PointRange{ end: maximum }
	assert expand_selection(PointRange{ start: Point{ row: 2, column: 3 }, end: Point{ row: 4 } }, maximum) == PointRange{ start: Point{ row: 2 }, end: Point{ row: 4 } }
	assert expand_selection(PointRange{ start: Point{ row: 2, column: 3 }, end: Point{ row: 4, column: 1 } }, maximum) == PointRange{ start: Point{ row: 2 }, end: Point{ row: 5 } }
	assert expand_selection(PointRange{ start: Point{ row: 7, column: 3 }, end: maximum }, maximum) == PointRange{ start: Point{ row: 7 }, end: maximum }
}

fn test_open_without_selection_warns_and_does_not_construct() {
	mut host := MockHost{ has_selection: false }
	data := DiffClipboardData{ editor: handle(1), clipboard_text: 'clipboard'.to_owned() }
	workspace := handle(3)
	assert open(&data, &workspace, mut host) == none
	assert host.clipboard_id == 0 && host.views.len == 0
	assert host.logs == ['There should always be at least one selection in Zed. This is a bug.']
}

fn test_open_copies_full_buffer_and_appends_exactly_one_missing_newline() {
	mut host := MockHost{ update_ready: false }
	data := DiffClipboardData{ editor: handle(1), clipboard_text: 'replacement'.to_owned() }
	workspace := handle(3)
	mut task := open(&data, &workspace, mut host) or { panic('open') }
	assert host.texts[host.clipboard_id] == 'replacement\nthree\n'
	assert host.selected == [PointRange{ end: Point{ row: 2 } }]
	assert host.anchors == PointRange{ end: Point{ row: 2 } }
	assert host.languages == [u64(70)] && host.registries == [u64(71)]
	assert host.read_only == [host.clipboard_id] && host.restores.len == 1
	assert !(task.poll(mut host) or { panic(err) })
	assert host.views.len == 0 && host.update_count == 1
	assert host.update_sources == ['one\ntwo\nthree\n']
	assert host.update_bases == ['replacement\nthree\n']
	task.drop()
	assert host.update_releases.load() == 1
	assert host.update_texts[0].upgrade() == none
}

fn test_existing_clipboard_newline_empty_selection_and_mapping_failure() {
	mut host := MockHost{ maps_selection: false, selection: PointRange{}, language: false, registry: false }
	data := DiffClipboardData{ editor: handle(1), clipboard_text: 'replacement\n'.to_owned() }
	workspace := handle(3)
	mut task := open(&data, &workspace, mut host) or { panic('open') }
	assert host.texts[host.clipboard_id] == 'replacement\n'
	assert host.selected.len == 0 && host.languages == [u64(0)] && host.registries.len == 0
	task.drop()
}

fn test_async_open_rebases_anchors_and_uses_current_first_selection_for_title() {
	mut host := MockHost{ update_ready: false }
	data := DiffClipboardData{ editor: handle(1), clipboard_text: 'replacement'.to_owned() }
	workspace := handle(3)
	mut task := open(&data, &workspace, mut host) or { panic('open') }
	assert !(task.poll(mut host) or { panic(err) })
	host.source_title = 'renamed.rs'.to_owned()
	host.first_selection = PointRange{ start: Point{ row: 4, column: 1 }, end: Point{ row: 6, column: 3 } }
	host.update_ready = true
	assert task.poll(mut host) or { panic(err) }
	entity := task.take_result() or { panic(err) }
	assert host.views.len == 1 && host.view_ids == [entity.get().id]
	assert host.excerpt_ranges == [host.rebased] && host.context_lines == 0
	assert host.hidden_renderers.len == 1 && host.add_flags == [true, true]
	assert host.snapshot_sets == 1 && host.update_releases.load() == 1
	assert host.update_texts[0].upgrade() == none
	mut view := host.views.pop()
	title := view.tab_content_text(0)
	assert *title.get() == 'Clipboard ↔ renamed.rs @ L5:2-L7:4'
	path := view.tab_tooltip_text() or { panic('tooltip') }
	assert *path.get() == 'Clipboard ↔ ~/source.rs @ L5:2-L7:4'
	view.drop()
	assert *title.get() == 'Clipboard ↔ renamed.rs @ L5:2-L7:4'
	assert host.job_releases.load() == 1 && host.jobs[0].upgrade() == none
}

fn test_open_holds_only_weak_workspace_during_await() {
	mut host := MockHost{ update_ready: false }
	data := DiffClipboardData{ editor: handle(1), clipboard_text: 'clipboard'.to_owned() }
	mut workspace := handle(3)
	weak := workspace.downgrade()
	mut task := open(&data, &workspace, mut host) or { panic('open') }
	assert !(task.poll(mut host) or { panic(err) })
	workspace.drop()
	assert weak.upgrade() == none
	host.update_ready = true
	mut message := ''.to_owned()
	task.poll(mut host) or { message = err.msg() }
	assert message == 'workspace is closed' && host.views.len == 0
	assert host.update_releases.load() == 1 && host.update_texts[0].upgrade() == none
}

fn open_tracked_data(workspace &arc.Arc[NativeHandle], mut host MockHost) OpenTask {
	data := DiffClipboardData{ editor: host.tracked_owner(.source_editor, 1, []arc.Arc[NativeHandle]{}), clipboard_text: 'clipboard'.to_owned() }
	return open(&data, workspace, mut host) or { panic('open') }
}

fn test_successful_open_releases_original_capture_after_view_and_job_destruction() {
	mut host := MockHost{ update_ready: false }
	workspace := handle(3)
	mut task := open_tracked_data(&workspace, mut host)
	assert !(task.poll(mut host) or { panic(err) })
	for kind in [TrackedOwner.source_editor, .source_buffer, .clipboard, .diff] {
		assert host.owner_alive(kind)
		assert host.owner_releases(kind) == 0
	}
	host.update_ready = true
	assert task.poll(mut host) or { panic(err) }
	assert !host.owner_alive(.source_editor) && host.owner_releases(.source_editor) == 1
	for kind in [TrackedOwner.source_buffer, .clipboard, .diff] {
		assert host.owner_alive(kind)
	}
	mut view := host.views.pop()
	view.drop()
	assert host.job_releases.load() == 1 && host.jobs[0].upgrade() == none
	for kind in [TrackedOwner.source_editor, .source_buffer, .clipboard, .diff] {
		assert !host.owner_alive(kind)
		assert host.owner_releases(kind) == 1
	}
	task.drop()
	for kind in [TrackedOwner.source_editor, .source_buffer, .clipboard, .diff] {
		assert host.owner_releases(kind) == 1
	}
}

fn test_workspace_closed_open_releases_every_popped_capture() {
	mut host := MockHost{ update_ready: false }
	mut workspace := handle(3)
	mut task := open_tracked_data(&workspace, mut host)
	assert !(task.poll(mut host) or { panic(err) })
	workspace.drop()
	host.update_ready = true
	mut failed := false
	task.poll(mut host) or {
		assert err.msg() == 'workspace is closed'
		failed = true
		false
	}
	assert failed && host.views.len == 0
	for kind in [TrackedOwner.source_editor, .source_buffer, .clipboard, .diff] {
		assert !host.owner_alive(kind)
		assert host.owner_releases(kind) == 1
	}
	task.drop()
	for kind in [TrackedOwner.source_editor, .source_buffer, .clipboard, .diff] {
		assert host.owner_releases(kind) == 1
	}
}

fn test_build_clipboard_buffer_replaces_only_requested_bytes() {
	mut host := MockHost{}
	source := handle(2)
	buffer := build_clipboard_buffer('x'.to_owned(), &source, PointRange{ start: Point{ row: 1, column: 1 }, end: Point{ row: 1, column: 2 } }, mut host)
	assert host.texts[buffer.get().id] == 'one\ntxo\nthree\n'
	assert host.read_only == [buffer.get().id]
}

fn test_selection_location_uses_byte_columns_and_optional_selection() {
	mut host := MockHost{ first_selection: none }
	assert selection_location_text(1, mut host) == none
	host.first_selection = PointRange{ start: Point{ column: 4 }, end: Point{ column: 8 } }
	assert selection_location_text(1, mut host) or { '' } == 'L1:5-9'
	host.first_selection = PointRange{ start: Point{ row: 1, column: 2 }, end: Point{ row: 3, column: 4 } }
	assert selection_location_text(1, mut host) or { '' } == 'L2:3-L4:5'
}

fn test_titles_without_selection_and_fallback_path() {
	mut host := MockHost{ first_selection: none, compact_path: none }
	identity := handle(50)
	view := make_view(&identity, mut host)
	title := view.tab_content_text(7)
	path := view.tab_tooltip_text() or { panic('path') }
	assert *title.get() == 'Clipboard ↔ source.rs'
	assert *path.get() == 'Clipboard ↔ untitled'
	assert view.tab_icon() or { TabIcon{} } == TabIcon{ diff: true, muted: true }
	assert view.telemetry_event_text() or { '' } == 'Selection Diff View Opened'
}

fn test_version_mismatch_and_only_three_source_events_send_changes() {
	mut host := MockHost{ version_matches: false }
	mut identity := handle(50)
	weak := identity.downgrade()
	mut view := make_view(&identity, mut host)
	assert host.sends == 1 && host.subscriptions.len == 1
	subscription := host.subscriptions.pop()
	for event in [BufferEvent.edited, .language_changed, .reparsed, .other] {
		assert subscription.apply(event, mut view, mut host)
	}
	assert host.sends == 4
	identity.drop()
	assert weak.upgrade() == none
}

fn test_detached_subscription_does_not_retain_view_identity() {
	mut host := MockHost{}
	mut identity := handle(50)
	mut view := make_view(&identity, mut host)
	subscription := host.subscriptions.pop()
	identity.drop()
	assert !subscription.apply(.edited, mut view, mut host)
	assert host.sends == 0
}

fn test_debounce_restarts_timer_and_keeps_inner_closed_receive_semantics() {
	mut host := MockHost{ watch_values: [.changed, .changed, .closed, .pending] }
	identity := handle(50)
	mut view := make_view(&identity, mut host)
	assert !host.poll_job()
	assert host.timers.len == 2 && host.timer_releases.load() == 1
	assert !host.poll_job()
	assert host.timers.len == 3 && host.timer_releases.load() == 2
	assert host.requeue_requests == 2
	assert !host.poll_job() && host.update_count == 0
	view.drop()
	assert host.timer_releases.load() == 3 && host.job_releases.load() == 1
	assert host.jobs[0].upgrade() == none
}

fn test_restarted_timer_is_repolled_through_a_real_scheduler_wakeup() {
	mut host := MockHost{ watch_values: [.changed, .changed, .pending], update_ready: false }
	identity := handle(50)
	mut view := make_view(&identity, mut host)
	assert !(host.poll_woken_job() or { panic('initial job was not scheduled') })
	assert host.timers.len == 2 && host.timer_polls == 1
	assert host.requeue_requests == 1 && !host.timer_registered
	// The ready receive has no future wake registered; the translated restart
	// explicitly schedules this second poll, which registers the replacement.
	assert !(host.poll_woken_job() or { panic('restart wake was lost') })
	assert host.timer_polls == 2 && host.timer_registered
	assert host.poll_woken_job() == none
	host.deliver_timer_wakeup()
	assert !(host.poll_woken_job() or { panic('timer wake was lost') })
	assert host.update_count == 1 && host.watch_index == 3
	assert host.logs == ['start recalculating']
	view.drop()
	assert host.job_releases.load() == 1 && host.update_releases.load() == 1
	assert host.jobs[0].upgrade() == none
}

fn test_debounce_timer_wins_without_consuming_ready_watch_event() {
	mut host := MockHost{ watch_values: [.changed, .pending, .changed], update_ready: false }
	identity := handle(50)
	view := make_view(&identity, mut host)
	assert !host.poll_job() && host.watch_index == 2
	host.timer_ready = true
	assert !host.poll_job()
	assert host.watch_index == 2 && host.update_count == 1
	assert host.logs == ['start recalculating']
	host.update_ready = true
	host.timer_ready = false
	assert !host.poll_job()
	assert host.watch_index == 3 && host.timers.len == 2
	assert host.logs == ['start recalculating', 'finish recalculating']
	assert host.snapshot_sets == 1 && host.update_releases.load() == 1
	assert host.update_texts[0].upgrade() == none
}

fn test_outer_closed_watch_finishes_without_timer_or_update() {
	mut host := MockHost{ watch_values: [.closed] }
	identity := handle(50)
	view := make_view(&identity, mut host)
	assert host.poll_job()
	assert host.timers.len == 0 && host.update_count == 0
}

fn test_pending_recalculation_cancellation_releases_native_operation_and_text() {
	mut host := MockHost{ watch_values: [.changed], timer_ready: true, update_ready: false }
	identity := handle(50)
	mut view := make_view(&identity, mut host)
	assert !host.poll_job() && host.update_count == 1
	view.drop()
	assert host.job_releases.load() == 1 && host.update_releases.load() == 1
	assert host.jobs[0].upgrade() == none && host.update_texts[0].upgrade() == none
}

fn test_update_task_owns_entities_until_cancelled() {
	mut host := MockHost{ update_ready: false }
	mut diff := handle(5)
	mut source := handle(2)
	mut clipboard := handle(2)
	weak := diff.downgrade()
	mut task := update_diff_buffer(&diff, &source, &clipboard)
	diff.drop()
	source.drop()
	clipboard.drop()
	assert !task.poll(mut host)
	assert host.update_count == 1
	task.drop()
	assert weak.upgrade() == none && host.update_releases.load() == 1
	assert host.update_texts[0].upgrade() == none
}

fn test_item_delegates_preserve_rhs_navigation_and_splittable_save() {
	mut host := MockHost{}
	identity := handle(50)
	mut view := make_view(&identity, mut host)
	editor := view.render()
	editor_id := editor.get().id
	focus := view.focus_handle(mut host)
	assert focus.get().id == 800
	self_view := view.act_as_type(.text_diff_view, &identity, mut host) or { panic('self') }
	split_view := view.act_as_type(.splittable_editor, &identity, mut host) or { panic('splittable') }
	rhs_view := view.act_as_type(.editor, &identity, mut host) or { panic('editor') }
	assert self_view.get().id == 50 && split_view.get().id == editor_id && rhs_view.get().id == 900
	assert view.act_as_type(.other, &identity, mut host) == none
	search := view.as_searchable() or { panic('search') }
	assert search.editor.get().id == editor_id
	mut sink := EventSink{}
	event := handle(22)
	to_item_events(event.get(), mut sink, mut host)
	assert sink.values == [ItemEvent.edit]
	mut visitor := Visitor{}
	view.for_each_project_item(mut visitor, mut host)
	assert visitor.ids == [u64(99), 901]
	path := view.active_project_path(mut host) or { panic('project path') }
	assert path.worktree_id == 12 && *path.path.get() == 'src/main.rs'
	view.set_nav_history(handle(44), mut host)
	assert view.navigate(handle(45), mut host)
	view.added_to_workspace(46, mut host)
	view.deactivated(mut host)
	assert view.can_save(mut host)
	save := view.save(SaveOptions{ format: false, force_format: true, autosave: true }, handle(4), mut host)
	assert save.get().id == 902
	assert host.last_save == SaveOptions{ format: false, force_format: true, autosave: true }
	assert 'history:900:44' in host.delegations
	assert 'navigate:${editor_id}:45' in host.delegations && 'save:${editor_id}:4' in host.delegations
	assert 'workspace:${editor_id}:46' in host.delegations && 'deactivate:${editor_id}' in host.delegations
}

fn test_navigation_history_releases_its_temporary_rhs_native_owner() {
	mut host := MockHost{}
	identity := handle(50)
	mut view := make_view(&identity, mut host)
	view.set_nav_history(handle(44), mut host)
	assert 'history:900:44' in host.delegations
	assert !host.owner_alive(.rhs) && host.owner_releases(.rhs) == 1
	view.drop()
	assert host.owner_releases(.rhs) == 1
}
