// vtest vflags: -ownership
module filediffview

import sync.arc

#include "@VMODROOT/modules/git/filediffview/lease_probe.h"

fn C.zed_file_diff_view_allocate() u64
fn C.zed_file_diff_view_release(u64)
fn C.zed_file_diff_view_live() u64

fn release_probe(id u64) { C.zed_file_diff_view_release(id) }

fn probe_handle() Handle { return handle(C.zed_file_diff_view_allocate(), release_probe) }

fn probe_lease() NativeLease {
	return NativeLease{ id: C.zed_file_diff_view_allocate(), release: release_probe }
}

enum Key {
	workspace
	project
	old_buffer
	new_buffer
	editor
	rhs
	diff
	base
	registry
	language
	sender
	receiver
	focus
}

struct BaseUpdate implements IClone {
	old_text ?string
	new_text string
}

struct Fixture implements Drop {
mut:
	handles            []Handle
	calls              []string
	updates            []BaseUpdate
	language_callbacks []LanguageCallback
	change_callbacks   []ChangeCallback
	jobs               []RecalculateJob
	active_views       []arc.Arc[FileDiffView]
	font_weaks         []WeakHandle
	receive_events     []bool
	debounce_events    []DebounceEvent
	timer_first        []bool
	targets            []Point
	include_roots      []bool
	old_text           string = 'old'.to_owned()
	new_text           string = 'new'.to_owned()
	worktrees          int    = 2
	missing_old_path   bool
	missing_new_path   bool
	missing_filename   bool
	with_language      bool = true
	fail_open          string
	fail_snapshot      bool
	close_workspace_on string
	can_save_value     bool = true
	sends              int
	language_sets      int
	released           bool
}

fn fixture() Fixture {
	mut handles := []Handle{}
	for _ in 0 .. 13 { handles << probe_handle() }
	return Fixture{ handles: handles }
}

fn (host &'a Fixture) held['a](key Key) &'a Handle { return &host.handles[int(key)] }

fn (mut host Fixture) start_span(name &string) NativeLease {
	host.calls << 'span:${*name}'
	return probe_lease()
}

fn (mut host Fixture) workspace_project(workspace &Handle) !Handle {
	assert workspace.id() == host.held(.workspace).id()
	host.calls << 'project'
	return host.held(.project).clone()
}

fn (mut host Fixture) open_local_buffer(project &Handle, path &string) !Handle {
	assert project.id() == host.held(.project).id()
	host.calls << 'open:${*path}'
	if *path == host.close_workspace_on {
		closing := host.handles.pop_left()
		host.handles.prepend(handle(0, missing_release))
		drop_owned(closing)
	}
	if *path == host.fail_open { return error('open failed') }
	return if *path == 'old-path' {
		host.held(.old_buffer).clone()
	} else {
		host.held(.new_buffer).clone()
	}
}

fn (mut host Fixture) snapshot(buffer &Handle) !Snapshot {
	old := buffer.id() == host.held(.old_buffer).id()
	host.calls << if old { 'snapshot:old' } else { 'snapshot:new' }
	if !old && host.fail_snapshot { return error('snapshot failed') }
	return Snapshot{
		native:    probe_lease()
		text:      arc.new(if old { host.old_text.clone() } else { host.new_text.clone() })
		languages: if host.with_language { [host.held(.language).clone()] } else { []Handle{} }
	}
}

fn (mut host Fixture) language_registry(buffer &Handle) Handle {
	assert buffer.id() == host.held(.new_buffer).id()
	host.calls << 'registry'
	return host.held(.registry).clone()
}

fn (mut host Fixture) new_buffer_diff(text &arc.Arc[string], language ?Handle, registry Handle) Handle {
	assert *text.get() == host.new_text
	assert registry.id() == host.held(.registry).id()
	if value := language {
		assert value.id() == host.held(.language).id()
		drop_owned(value)
	} else {
		assert !host.with_language
	}
	drop_owned(registry)
	host.calls << 'new_diff'
	return host.held(.diff).clone()
}

fn (mut host Fixture) set_restore_operations(diff &Handle) {
	assert diff.id() == host.held(.diff).id()
	host.calls << 'restore'
}

fn (mut host Fixture) set_base_text(diff &Handle, old_text ?string, new_text arc.Arc[string]) {
	assert diff.id() == host.held(.diff).id()
	host.calls << 'set_base'
	host.updates << BaseUpdate{ old_text: old_text, new_text: new_text.get().clone() }
	drop_owned(new_text)
}

fn (mut host Fixture) new_singleton_multibuffer(buffer Handle) Handle {
	assert buffer.id() == host.held(.new_buffer).id()
	drop_owned(buffer)
	host.calls << 'singleton'
	return probe_handle()
}

fn (mut host Fixture) add_diff(_ &Handle, diff Handle) {
	assert diff.id() == host.held(.diff).id()
	drop_owned(diff)
	host.calls << 'add_diff'
}

fn (mut host Fixture) global_diff_view_style() DiffViewStyle {
	host.calls << 'style'
	return DiffViewStyle{ native_value: 9 }
}

fn (mut host Fixture) new_splittable_editor(style DiffViewStyle, multibuffer Handle, project Handle, workspace Handle) Handle {
	assert style.native_value == 9 && project.id() == host.held(.project).id() && workspace.id() == host.held(.workspace).id()
	drop_owned(multibuffer)
	drop_owned(project)
	drop_owned(workspace)
	host.calls << 'editor'
	return host.held(.editor).clone()
}

fn (mut host Fixture) set_hidden_unstaged_hunk_renderer(editor &Handle) {
	assert editor.id() == host.held(.editor).id()
	host.calls << 'renderer'
}

fn (mut host Fixture) visible_worktree_count(project &Handle) int {
	assert project.id() == host.held(.project).id()
	return host.worktrees
}

fn (mut host Fixture) resolve_file_path(buffer &Handle, include_root bool) ?string {
	host.include_roots << include_root
	if buffer.id() == host.held(.old_buffer).id() {
		return if host.missing_old_path { none } else { 'old/path'.to_owned() }
	}
	return if host.missing_new_path { none } else { 'new/path'.to_owned() }
}

fn (mut host Fixture) rhs_editor(editor &Handle) Handle {
	assert editor.id() == host.held(.editor).id()
	host.calls << 'rhs'
	return host.held(.rhs).clone()
}

fn (mut host Fixture) set_breadcrumb_header(editor &Handle, text string) {
	assert editor.id() == host.held(.rhs).id()
	host.calls << 'header:${text}'
}

fn (mut host Fixture) watch_channel() WatchChannel {
	host.calls << 'watch'
	return WatchChannel{ sender: host.held(.sender).clone(), receiver: host.held(.receiver).clone() }
}

fn (mut host Fixture) base_text_buffer(diff &Handle) Handle {
	assert diff.id() == host.held(.diff).id()
	return host.held(.base).clone()
}

fn (mut host Fixture) subscribe_language(buffer &Handle, callback LanguageCallback) NativeLease {
	assert buffer.id() == host.held(.new_buffer).id()
	host.calls << 'subscribe_language'
	host.language_callbacks << callback
	return probe_lease()
}

fn (mut host Fixture) subscribe_changes(buffer &Handle, callback ChangeCallback) NativeLease {
	host.calls << if buffer.id() == host.held(.old_buffer).id() {
		'subscribe_old'
	} else {
		'subscribe_new'
	}
	host.change_callbacks << callback
	return probe_lease()
}

fn (mut host Fixture) detach_subscription(_ &NativeLease) { host.calls << 'detach' }

fn (mut host Fixture) buffer_language(_ &Handle) ?Handle {
	host.calls << 'language'
	return if host.with_language { host.held(.language).clone() } else { none }
}

fn (mut host Fixture) set_language_async(_ &Handle, language ?Handle) {
	host.language_sets++
	if value := language { drop_owned(value) }
}

fn (mut host Fixture) send_change(sender &Handle) bool {
	assert sender.id() == host.held(.sender).id()
	host.sends++
	return false
}

fn (mut host Fixture) spawn_recalculate(job RecalculateJob) NativeLease {
	host.calls << 'spawn'
	host.jobs << job
	return probe_lease()
}

fn (mut host Fixture) receive_change(receiver &Handle) bool {
	assert receiver.id() == host.held(.receiver).id()
	return if host.receive_events.len > 0 { host.receive_events.pop_left() } else { false }
}

fn (mut host Fixture) new_timer(milliseconds int) NativeLease {
	assert milliseconds == 250
	host.calls << 'timer'
	return probe_lease()
}

fn (mut host Fixture) select_timer_or_change(_ &NativeLease, receiver &Handle, timer_first bool) DebounceEvent {
	assert receiver.id() == host.held(.receiver).id()
	host.timer_first << timer_first
	return host.debounce_events.pop_left()
}

fn (mut host Fixture) trace(message &string) { host.calls << message.clone() }

fn (mut host Fixture) add_to_active_pane(workspace &Handle, view arc.Arc[FileDiffView], activate bool, focus bool) ! {
	assert workspace.id() == host.held(.workspace).id() && activate && focus
	host.calls << 'pane'
	host.active_views << view
}

fn (mut host Fixture) point_from_external_input(buffer &Handle, point Point) Point {
	assert buffer.id() == host.held(.new_buffer).id()
	host.calls << 'point'
	return Point{ row: point.row - 1, column: point.column - 1 }
}

fn (mut host Fixture) go_to_singleton_buffer_point(editor &Handle, point Point) {
	assert editor.id() == host.held(.rhs).id()
	host.calls << 'goto'
	host.targets << point
}

fn (mut host Fixture) focus_handle(editor &Handle) Handle {
	assert editor.id() == host.held(.editor).id()
	host.calls << 'focus'
	return host.held(.focus).clone()
}

fn (mut host Fixture) full_path(buffer &Handle) ?string {
	if buffer.id() == host.held(.old_buffer).id() {
		return if host.missing_old_path { none } else { '/old/file.txt'.to_owned() }
	}
	return if host.missing_new_path { none } else { '/new/file.md'.to_owned() }
}

fn (mut host Fixture) file_name(path &string) ?string {
	if host.missing_filename { return none }
	return path.all_after_last('/')
}

fn (mut host Fixture) compact_path(path &string) string { return '~${*path}' }

fn (mut host Fixture) to_item_events(event &EditorEvent, mut sink ItemEventSink) {
	sink.emit(ItemEvent{ kind: event.kind + 1 })
}

fn (mut host Fixture) deactivated(editor &Handle) {
	assert editor.id() == host.held(.editor).id()
	host.calls << 'deactivated'
}

fn (mut host Fixture) act_as_type(editor &Handle, type_id u64) ?AnyEntity {
	assert editor.id() == host.held(.editor).id()
	host.calls << 'type:${type_id}'
	return AnyEntity(OtherEntity{ handle: host.held(.editor).clone() })
}

fn (mut host Fixture) for_each_project_item(editor &Handle, mut visitor ProjectItemVisitor) {
	visitor.visit(42, editor)
}

fn (mut host Fixture) active_project_path(editor &Handle) ?ProjectPath {
	assert editor.id() == host.held(.editor).id()
	return ProjectPath{ worktree_id: 19, path: 'relative' }
}

fn (mut host Fixture) set_nav_history(editor &Handle, history Handle) {
	assert editor.id() == host.held(.rhs).id()
	host.calls << 'history'
	drop_owned(history)
}

fn (mut host Fixture) navigate(editor &Handle, data Handle) bool {
	assert editor.id() == host.held(.rhs).id()
	host.calls << 'navigate'
	drop_owned(data)
	return true
}

fn (mut host Fixture) breadcrumbs(editor &Handle) ?Breadcrumbs {
	assert editor.id() == host.held(.editor).id()
	font_native := probe_handle()
	host.font_weaks << font_native.downgrade()
	return Breadcrumbs{ items: [HighlightedText{ text: 'crumb', highlights: [HighlightSpan{ range: HighlightRange{ start: 1, end: 3 }, style: probe_handle() }] }], font: Font{ native: font_native } }
}

fn (mut host Fixture) added_to_workspace(editor &Handle, workspace &Handle) {
	assert editor.id() == host.held(.rhs).id() && workspace.id() == host.held(.workspace).id()
	host.calls << 'added'
}

fn (mut host Fixture) can_save(editor &Handle) bool {
	assert editor.id() == host.held(.rhs).id()
	host.calls << 'can_save'
	return host.can_save_value
}

fn (mut host Fixture) save(editor &Handle, options SaveOptions, project Handle) Handle {
	assert editor.id() == host.held(.editor).id() && options.format && options.force_format && options.autosave && project.id() == host.held(.project).id()
	host.calls << 'save'
	drop_owned(project)
	return probe_handle()
}

fn (mut host Fixture) act_as_file_diff(_ &Handle) ?arc.Arc[FileDiffView] {
	if host.active_views.len == 0 { return none }
	return host.active_views[0].clone()
}

fn (mut host Fixture) drop() {
	if host.released { return }
	host.released = true
	for host.active_views.len > 0 {
		mut view := host.active_views.pop()
		view.drop()
	}
	for host.font_weaks.len > 0 { drop_owned(host.font_weaks.pop()) }
	for host.jobs.len > 0 { drop_owned(host.jobs.pop()) }
	for host.language_callbacks.len > 0 { drop_owned(host.language_callbacks.pop()) }
	for host.change_callbacks.len > 0 { drop_owned(host.change_callbacks.pop()) }
	for host.handles.len > 0 {
		value := host.handles.pop()
		drop_owned(value)
	}
	for host.calls.len > 0 { drop_owned(host.calls.pop()) }
	for host.updates.len > 0 { drop_owned(host.updates.pop()) }
	unsafe {
		host.handles.free()
		host.calls.free()
		host.updates.free()
		host.language_callbacks.free()
		host.change_callbacks.free()
		host.jobs.free()
		host.active_views.free()
		host.font_weaks.free()
		host.receive_events.free()
		host.debounce_events.free()
		host.timer_first.free()
		host.targets.free()
		host.include_roots.free()
		host.old_text.free()
		host.new_text.free()
		host.fail_open.free()
		host.close_workspace_on.free()
	}
}

fn create_view(mut host Fixture) arc.Arc[FileDiffView] {
	old := host.held(.old_buffer).clone()
	new := host.held(.new_buffer).clone()
	diff := host.held(.diff).clone()
	project := host.held(.project).clone()
	workspace := host.held(.workspace).clone()
	return arc.new(new_view(old, new, diff, project, workspace, mut host))
}

struct Sink {
mut:
	events []u64
}

fn (mut sink Sink) emit(event ItemEvent) { sink.events << event.kind }

struct Visitor {
mut:
	ids     []u64
	handles []u64
}

fn (mut visitor Visitor) visit(id u64, item &Handle) {
	visitor.ids << id
	visitor.handles << item.id()
}

fn exercise_build() {
	mut host := fixture()
	old := host.held(.old_buffer).clone()
	new := host.held(.new_buffer).clone()
	diff := build_buffer_diff(&old, &new, mut host) or { panic(err) }
	assert diff.id() == host.held(.diff).id()
	assert host.calls == ['span:build_buffer_diff', 'snapshot:old', 'snapshot:new', 'registry',
		'new_diff', 'restore', 'set_base']
	assert host.updates.len == 1 && host.updates[0].old_text or { '' } == 'old'
	assert host.updates[0].new_text == 'new'
	drop_owned(diff)
	drop_owned(old)
	drop_owned(new)
}

fn test_build_diff_preserves_snapshot_order_language_restore_and_base_text() {
	exercise_build()
	assert C.zed_file_diff_view_live() == 0
}

fn exercise_open() {
	mut host := fixture()
	workspace := host.held(.workspace).clone()
	job := open('old-path'.to_owned(), 'new-path'.to_owned(), Point{ row: 3, column: 8 }, workspace.downgrade())
	mut view := job.run(mut host) or { panic(err) }
	assert host.calls.index('open:old-path') < host.calls.index('open:new-path')
	assert host.calls.index('restore') < host.calls.index('set_base')
	assert host.calls.index('set_base') < host.calls.index('singleton')
	assert host.calls.index('renderer') < host.calls.index('header:old/path ↔ new/path')
	assert host.calls.index('spawn') < host.calls.index('pane')
	assert host.calls.index('pane') < host.calls.index('point') && host.calls.index('point') < host.calls.index('goto')
	assert host.targets == [Point{ row: 2, column: 7 }]
	assert host.include_roots == [true, true]
	assert host.change_callbacks.len == 2 && host.language_callbacks.len == 1 && host.jobs.len == 1
	assert view.get().data.get().old_buffer.id() == host.held(.old_buffer).id()
	view.drop()
	drop_owned(workspace)
}

fn test_open_order_target_navigation_and_root_qualified_breadcrumbs() {
	exercise_open()
	assert C.zed_file_diff_view_live() == 0
}

fn exercise_debounce() {
	mut host := fixture()
	host.worktrees = 1
	host.missing_old_path = true
	mut view := create_view(mut host)
	assert host.include_roots == [false, false]
	assert host.calls.contains('header:untitled ↔ new/path')
	host.receive_events = [true, true, false]
	host.debounce_events = [.change, .change, .timer, .timer]
	host.old_text = 'old changed'
	host.new_text = 'new changed'
	job := host.jobs.pop()
	job.run(mut host) or { panic(err) }
	assert host.timer_first == [true, true, true, true]
	assert host.updates.len == 2 && host.updates[1].new_text == 'new changed'
	assert host.calls.filter(it == 'start recalculating').len == 2
	assert host.calls.filter(it == 'finish recalculating').len == 2
	drop_owned(job)
	view.drop()
}

fn test_debounce_restarts_timer_after_changes_and_prefers_timer_when_both_are_ready() {
	exercise_debounce()
	assert C.zed_file_diff_view_live() == 0
}

fn exercise_callbacks() {
	mut host := fixture()
	base := probe_handle()
	mut view_data := arc.new(ViewData{ editor: host.held(.editor).clone(), old_buffer: host.held(.old_buffer).clone(), new_buffer: host.held(.new_buffer).clone(), buffer_changes_tx: host.held(.sender).clone() })
	language := LanguageCallback{ view: view_data.downgrade(), base_text_buffer: base.downgrade() }
	buffer := host.held(.new_buffer).clone()
	for event in [BufferEvent.edited, .reparsed, .other] {
		language.dispatch(&buffer, event, mut host)
	}
	assert host.language_sets == 0
	language.dispatch(&buffer, .language_changed, mut host)
	assert host.language_sets == 1
	drop_owned(base)
	language.dispatch(&buffer, .language_changed, mut host)
	assert host.language_sets == 1
	change := ChangeCallback{ view: view_data.downgrade() }
	for event in [BufferEvent.edited, .language_changed, .reparsed, .other] {
		change.dispatch(event, mut host)
	}
	assert host.sends == 3
	view_data.drop()
	change.dispatch(.edited, mut host)
	language.dispatch(&buffer, .language_changed, mut host)
	assert host.sends == 3 && host.language_sets == 1
	drop_owned(language)
	drop_owned(change)
	drop_owned(buffer)
}

fn test_language_and_change_callbacks_filter_events_and_ignore_expired_base_buffer() {
	exercise_callbacks()
	assert C.zed_file_diff_view_live() == 0
}

fn exercise_toolbar() {
	mut host := fixture()
	mut view := create_view(mut host)
	host.active_views << view.clone()
	mut toolbar := new_toolbar()
	assert toolbar.render().empty
	item := host.held(.workspace).clone()
	assert toolbar.set_active_pane_item(item, mut host) == .primary_left
	mut current := toolbar.file_diff() or { panic('view') }
	assert current.get().data.get().editor.id() == host.held(.editor).id()
	current.drop()
	controls := toolbar.render()
	assert !controls.empty && controls.horizontal && controls.padding_left_rem == 0.125 && controls.gap_rem == 0.25 && controls.controls.len == 1
	assert controls.controls[0].id() == host.held(.editor).id()
	drop_owned(controls)
	for host.active_views.len > 0 {
		mut active := host.active_views.pop()
		active.drop()
	}
	view.drop()
	assert toolbar.render().empty
	assert toolbar.set_active_pane_item(none, mut host) == .hidden
	drop_owned(toolbar)
}

fn test_toolbar_uses_only_weak_view_ownership_and_clears_for_non_diff_items() {
	exercise_toolbar()
	assert C.zed_file_diff_view_live() == 0
}

fn native_font_alive(value &WeakHandle) bool {
	if owner := value.upgrade() {
		assert owner.id() != 0
		drop_owned(owner)
		return true
	}
	return false
}

fn exercise_items() {
	defaults := SaveOptions{}
	assert defaults.format && !defaults.force_format && !defaults.autosave
	mut host := fixture()
	mut view := create_view(mut host)
	focus := view.get().focus_handle(mut host)
	assert focus.id() == host.held(.focus).id()
	drop_owned(focus)
	icon := view.get().tab_icon() or { panic('icon') }
	assert icon.name == .diff && icon.color == .muted
	assert view.get().tab_content_text(99, mut host) == 'file.txt ↔ file.md'
	assert view.get().tab_tooltip_text(mut host) or { '' } == '~/old/file.txt ↔ ~/new/file.md'
	host.missing_old_path = true
	host.missing_filename = true
	assert view.get().tab_content_text(0, mut host) == 'untitled ↔ untitled'
	assert view.get().tab_tooltip_text(mut host) or { '' } == 'untitled ↔ ~/new/file.md'
	assert view.get().telemetry_event_text() or { '' } == 'Diff View Opened'
	view.get().deactivated(mut host)
	self_entity := view.get().act_as_type(file_diff_type_id, &view, mut host) or { panic('self') }
	if self_entity is FileDiffEntity {
		assert self_entity.view.strong_count() == 2
	} else {
		assert false
	}
	drop_owned(self_entity)
	other := view.get().act_as_type(17, &view, mut host) or { panic('other') }
	assert other is OtherEntity
	drop_owned(other)
	searchable := view.get().as_searchable()
	assert searchable.id() == host.held(.editor).id()
	drop_owned(searchable)
	mut visitor := Visitor{}
	view.get().for_each_project_item(mut visitor, mut host)
	assert visitor.ids == [u64(42)] && visitor.handles == [host.held(.editor).id()]
	path := view.get().active_project_path(mut host) or { panic('path') }
	assert path.worktree_id == 19 && path.path == 'relative'
	view.get().set_nav_history(probe_handle(), mut host)
	assert view.get().navigate(probe_handle(), mut host)
	assert view.get().breadcrumb_location() == .primary_left
	crumbs := view.get().breadcrumbs(mut host) or { panic('crumbs') }
	assert crumbs.items[0].text == 'crumb' && crumbs.font != none
	assert native_font_alive(&host.font_weaks[0])
	assert crumbs.items[0].highlights[0].range == HighlightRange{ start: 1, end: 3 }
	assert crumbs.items[0].highlights[0].style.id() != 0
	drop_owned(crumbs)
	assert !native_font_alive(&host.font_weaks[0])
	workspace := host.held(.workspace).clone()
	view.get().added_to_workspace(&workspace, mut host)
	drop_owned(workspace)
	assert view.get().can_save(mut host)
	host.can_save_value = false
	assert !view.get().can_save(mut host)
	project := host.held(.project).clone()
	saved := view.get().save(SaveOptions{ format: true, force_format: true, autosave: true }, project, mut host)
	drop_owned(saved)
	rendered := view.get().render()
	assert rendered.editor.id() == host.held(.editor).id()
	drop_owned(rendered)
	mut sink := Sink{}
	event := EditorEvent{ kind: 6 }
	to_item_events(&event, mut sink, mut host)
	assert sink.events == [u64(7)]
	assert host.calls.contains('history') && host.calls.contains('navigate') && host.calls.contains('added') && host.calls.contains('save')
	view.drop()
}

fn test_item_delegations_titles_search_events_and_rhs_navigation() {
	exercise_items()
	assert C.zed_file_diff_view_live() == 0
}

fn exercise_failures() {
	mut host := fixture()
	workspace := probe_handle()
	weak := workspace.downgrade()
	drop_owned(workspace)
	missing := open('old-path', 'new-path', none, weak)
	if _ := missing.run(mut host) {
		assert false
	} else {
		assert err.msg() == 'workspace was dropped'
	}
	assert host.calls == ['span:FileDiffView::open']
	host.fail_open = 'new-path'
	second := open('old-path', 'new-path', none, host.held(.workspace).downgrade())
	if _ := second.run(mut host) {
		assert false
	} else {
		assert err.msg() == 'open failed'
	}
	assert !host.calls.contains('pane')
	host.fail_snapshot = true
	old := host.held(.old_buffer).clone()
	new := host.held(.new_buffer).clone()
	if _ := build_buffer_diff(&old, &new, mut host) {
		assert false
	} else {
		assert err.msg() == 'snapshot failed'
	}
	drop_owned(old)
	drop_owned(new)
	host.fail_snapshot = false
	mut view := create_view(mut host)
	job := host.jobs.pop()
	view.drop()
	host.receive_events = [true]
	host.debounce_events = [.timer]
	if _ := job.run(mut host) {
		assert false
	} else {
		assert err.msg() == 'file diff view was dropped'
	}
	drop_owned(job)
}

fn test_errors_release_spans_snapshots_and_jobs_when_workspace_or_view_expires() {
	exercise_failures()
	assert C.zed_file_diff_view_live() == 0
}

fn exercise_workspace_closes_during_open() {
	mut host := fixture()
	host.close_workspace_on = 'old-path'
	job := open('old-path', 'new-path', none, host.held(.workspace).downgrade())
	if _ := job.run(mut host) {
		assert false
	} else {
		assert err.msg().contains('workspace')
	}
	assert host.calls.contains('open:old-path') && host.calls.contains('open:new-path')
	assert !host.calls.contains('pane')
}

fn test_open_keeps_workspace_weak_across_native_buffer_loads() {
	exercise_workspace_closes_during_open()
	assert C.zed_file_diff_view_live() == 0
}
