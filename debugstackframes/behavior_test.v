// vtest vflags: -ownership
module debugstackframes

import sync.arc

struct LeaseLifetime {}

struct FixtureRelease implements Drop {
	counter  arc.Atomic[int]
	lifetime arc.Arc[LeaseLifetime]
}

fn (hook &FixtureRelease) release(_ u64) { hook.counter.add(1) }

fn (mut hook FixtureRelease) drop() {
	hook.lifetime.drop()
	hook.counter.drop()
}

struct FixtureBackend {
mut:
	frames                []StackFrame
	snapshot              WorkspaceSnapshot
	thread_id             ?u64 = u64(9)
	stored                string
	read_key              string
	writes                []string
	jobs                  []RefreshJob
	leases                []arc.Weak[LeaseLifetime]
	subscription_releases arc.Atomic[int]
	task_releases         arc.Atomic[int]
	frame_error           bool
	workspace_error       bool
	unnamed_buffer        bool
	opened                int
	opened_pane           ?u64
	selected_pane         ?u64
	anchor_row            u32
	positions             []ActiveStackFrame
	restarted             []u64
	errors                []string
	debug_panics          []string
}

fn backend_fixture() FixtureBackend {
	return FixtureBackend{
		subscription_releases: arc.new_atomic(0)
		task_releases:         arc.new_atomic(0)
		snapshot:              WorkspaceSnapshot{
			database_id:       i64(42)
			visible_worktrees: ['/project'.clone()]
			panes:             [
				Pane{ id: 3, active_project_path: ProjectPath{ worktree_id: 1, path: 'target.rs'.clone() } },
				Pane{ id: 7 },
			]
		}
	}
}

fn (mut b FixtureBackend) new_focus_handle() arc.Arc[FocusHandle] {
	return arc.new(FocusHandle{ id: 22 })
}

fn (mut b FixtureBackend) subscribe(_ u64) Lease {
	lifetime := arc.new(LeaseLifetime{})
	b.leases << lifetime.downgrade()
	return Lease{ id: 1, hook: FixtureRelease{ counter: b.subscription_releases.clone(), lifetime: lifetime } }
}

fn (mut b FixtureBackend) workspace(_ u64) !WorkspaceSnapshot {
	if b.workspace_error { return error('closed') }
	return b.snapshot.clone()
}

fn (mut b FixtureBackend) running_state(_ u64) !RunningSnapshot {
	return RunningSnapshot{ thread_id: b.thread_id }
}

fn (mut b FixtureBackend) stack_frames(_ u64, _ u64) ![]StackFrame {
	if b.frame_error { return error('unknown goroutine') }
	return b.frames.clone()
}

fn (mut b FixtureBackend) read_kvp(key &string) !StoredValue {
	b.read_key = key.clone()
	return StoredValue{ present: b.stored.len > 0, value: b.stored.clone() }
}

fn (mut b FixtureBackend) write_kvp(key string, value string) { b.writes << key + '=' + value }

fn (mut b FixtureBackend) schedule_refresh(job RefreshJob) Lease {
	b.jobs << job
	lifetime := arc.new(LeaseLifetime{})
	b.leases << lifetime.downgrade()
	return Lease{ id: 100 + job.generation, hook: FixtureRelease{ counter: b.task_releases.clone(), lifetime: lifetime } }
}

fn (mut b FixtureBackend) find_or_create_worktree(_ u64, _ &string, visible bool) !ProjectPath {
	assert !visible
	return ProjectPath{ worktree_id: 1, path: 'target.rs'.clone() }
}

fn (mut b FixtureBackend) open_buffer(_ u64, path &ProjectPath) !arc.Arc[BufferIdentity] {
	return arc.new(BufferIdentity{
		id:           30
		project_path: if b.unnamed_buffer {
			none
		} else {
			?ProjectPath(path.clone())
		}
	})
}

fn (mut b FixtureBackend) anchor_after(_ u64, row u32, column u32) u64 {
	assert column == 0
	b.anchor_row = row
	return 31
}

fn (mut b FixtureBackend) open_path_preview(_ u64, _ &ProjectPath, pane ?u64, focus bool, activate bool, preview bool) !arc.Arc[OpenedItem] {
	assert focus && activate && preview
	b.opened++
	b.opened_pane = pane
	return arc.new(OpenedItem{ id: 40 })
}

fn (mut b FixtureBackend) pane_for(_ u64, _ u64) ?u64 { return u64(7) }

fn (mut b FixtureBackend) set_active_debug_pane(_ u64, id u64) { b.selected_pane = id }

fn (mut b FixtureBackend) set_active_position(_ u64, position ActiveStackFrame) {
	b.positions << position
}

fn (mut b FixtureBackend) restart_stack_frame(_ u64, id u64) { b.restarted << id }

fn (mut b FixtureBackend) log_error(message &string) { b.errors << message.clone() }

fn (mut b FixtureBackend) debug_panic(message &string) { b.debug_panics << message.clone() }

fn fixture_frame(id u64, path string, hint PresentationHint) StackFrame {
	return StackFrame{
		id:                id
		name:              'frame-${id}'
		line:              10
		presentation_hint: hint
		source:            Source{
			path:   if path.len > 0 {
				?string(path)
			} else {
				none
			}
			origin: 'runtime'.clone()
		}
	}
}

fn new_fixture_list(workspace &arc.Arc[WorkspaceIdentity], state &arc.Arc[RunningIdentity], mut backend FixtureBackend) StackFrameList {
	return new_stack_frame_list(workspace, arc.new(SessionIdentity{ id: 1, adapter: 'mock'.clone(), supports_restart_frame: true }), state, mut backend)
}

fn test_filter_persistence_constructor_and_weak_ownership() {
	mut backend := backend_fixture()
	backend.stored = 'user'
	workspace := arc.new(WorkspaceIdentity{ id: 2 })
	state := arc.new(RunningIdentity{ id: 3 })
	mut list := new_fixture_list(&workspace, &state, mut backend)
	assert backend.read_key == 'stack-frame-list-filter-mock-42'
	assert list.list_filter == .only_user_frames
	assert backend.jobs.len == 1 && backend.jobs[0].select_first && backend.jobs[0].delay_ms == 0
	assert workspace.strong_count() == 1 && state.strong_count() == 1
	unknown := 'unexpected'
	all := 'all'
	user := 'user'
	assert from_str_or_default(&unknown) == .all && from_str_or_default(&all) == .all && from_str_or_default(&user) == .only_user_frames
	assert StackFrameFilter.all.str() == 'all' && StackFrameFilter.only_user_frames.str() == 'user'
	list.toggle_frame_filter(none, mut backend)
	assert list.list_filter == .all && backend.writes == ['stack-frame-list-filter-mock-42=all']
	assert list.notifications == 0
}

fn test_entries_collapse_labels_filter_and_open_first_path() {
	mut backend := backend_fixture()
	backend.frames = [fixture_frame(1, '', .subtle), fixture_frame(2, '', .label),
		fixture_frame(3, '', .normal), fixture_frame(4, '/project/a.rs', .normal),
		fixture_frame(5, '/library/a.rs', .deemphasize)]
	workspace := arc.new(WorkspaceIdentity{ id: 2 })
	state := arc.new(RunningIdentity{ id: 3 })
	mut list := new_fixture_list(&workspace, &state, mut backend)
	list.build_entries(true, mut backend)
	assert list.entries.len == 5 && list.list_state.count == 5
	assert list.entries[0].kind == .label && list.entries[1].kind == .collapsed
	assert list.entries[2].frame.id == 3 && list.entries[3].frame.id == 4 && list.entries[4].kind == .collapsed
	assert list.filter_entries_indices == [3]
	assert list.selected_ix == ?int(3) && list.opened_stack_frame_id() == ?u64(4)
	assert backend.opened_pane == ?u64(3) && backend.selected_pane == ?u64(7)
	assert backend.anchor_row == 9 && backend.positions[0].thread_id == 9
	assert backend.positions[0].path.get().value == '/project/a.rs'
	assert list.events[0].kind == .selected_stack_frame_changed && list.events.last().kind == .built_entries
	assert workspace.strong_count() == 1 && state.strong_count() == 1
}

fn test_transient_error_clears_and_selection_survives_reordering() {
	mut backend := backend_fixture()
	backend.frames = [fixture_frame(1, '/project/a.rs', .normal),
		fixture_frame(2, '/project/b.rs', .normal)]
	workspace := arc.new(WorkspaceIdentity{ id: 2 })
	state := arc.new(RunningIdentity{ id: 3 })
	mut list := new_fixture_list(&workspace, &state, mut backend)
	list.build_entries(false, mut backend)
	list.select_ix(1)
	backend.frames = [fixture_frame(2, '/project/b.rs', .normal),
		fixture_frame(1, '/project/a.rs', .normal)]
	list.build_entries(false, mut backend)
	assert list.selected_ix == ?int(0)
	backend.frame_error = true
	list.build_entries(false, mut backend)
	assert list.entries.len == 0 && list.selected_ix == none && list.list_state.count == 0
	assert list.error_message == ?string('unknown goroutine')
	banner := list.render()
	assert banner.warning == ?string('unknown goroutine') && banner.vertical_scrollbar
	backend.frame_error = false
	list.build_entries(false, mut backend)
	assert list.error_message == none && list.entries.len == 2
}

fn test_expand_collapsed_adjusts_filter_indices_and_preserves_order() {
	mut backend := backend_fixture()
	backend.frames = [fixture_frame(1, '/lib/1', .subtle), fixture_frame(2, '/lib/2', .deemphasize),
		fixture_frame(3, '/project/a.rs', .normal)]
	workspace := arc.new(WorkspaceIdentity{ id: 2 })
	state := arc.new(RunningIdentity{ id: 3 })
	mut list := new_fixture_list(&workspace, &state, mut backend)
	list.build_entries(false, mut backend)
	assert list.filter_entries_indices == [1]
	collapsed := list.render_entry(0)
	assert collapsed.name == 'Show 2 more: runtime' && collapsed.clickable
	list.select_ix(0)
	list.confirm(mut backend)
	assert list.entries.len == 3 && list.filter_entries_indices == [2] && list.selected_ix == ?int(0)
	assert list.entries[0].frame.id == 1 && list.entries[1].frame.id == 2
	assert list.render_entry(0).name_color == 'muted' && list.list_state.count == 3
	list.expand_collapsed_entry(99)
	assert list.entries.len == 3
}

fn test_navigation_render_restart_and_selection_wrap() {
	mut backend := backend_fixture()
	backend.frames = [fixture_frame(1, '/project/a.rs', .normal),
		StackFrame{ id: 2, name: 'separator'.clone(), presentation_hint: .label },
		StackFrame{ id: 3, name: 'named'.clone(), source: Source{ name: 'named.rs'.clone() }, line: 4, can_restart: false }]
	workspace := arc.new(WorkspaceIdentity{ id: 2 })
	state := arc.new(RunningIdentity{ id: 3 })
	mut list := new_fixture_list(&workspace, &state, mut backend)
	list.build_entries(false, mut backend)
	list.select_previous()
	assert list.selected_ix == ?int(2)
	list.select_next()
	assert list.selected_ix == ?int(0)
	list.select_last()
	assert list.selected_ix == ?int(2)
	list.select_first()
	assert list.selected_ix == ?int(0)
	row := list.render_entry(0)
	assert row.selected && row.restart && row.source_label == ?string('/project/a.rs:10') && row.horizontal_scroll
	assert list.render_entry(1).name_bold && list.render_entry(1).name_color == 'info'
	assert !list.render_entry(2).restart && list.render_entry(2).source_label == ?string('named.rs:4')
	list.restart_stack_frame(1, mut backend)
	assert backend.restarted == [u64(1)]
	list.click_entry(1, mut backend)
	assert backend.debug_panics == ['You should not be able to select a label stack frame']
	list.click_entry(2, mut backend)
	assert backend.errors.len == 1 && backend.errors[0].contains('no absolute source path in stack frame 3')
	view := list.render()
	assert view.focus.get().id == 22 && view.list.rows.len == 3 && view.actions.len == 5
	list.entries = []StackFrameEntry{}
	list.select_first()
	assert list.selected_ix == none
	list.select_next()
	assert list.selected_ix == none
}

fn test_filter_stopped_resets_scroll_and_running_keeps_list_state() {
	mut backend := backend_fixture()
	backend.frames = [fixture_frame(1, '/other/a.rs', .normal),
		fixture_frame(2, '/project/b.rs', .normal)]
	workspace := arc.new(WorkspaceIdentity{ id: 2 })
	state := arc.new(RunningIdentity{ id: 3 })
	mut list := new_fixture_list(&workspace, &state, mut backend)
	list.build_entries(false, mut backend)
	list.select_ix(1)
	list.toggle_frame_filter(ThreadStatus.stopped, mut backend)
	assert list.list_state.count == 1 && list.list_state.scroll_to == ?int(0) && list.selected_ix == ?int(1)
	assert list.render_entry(0).frame_id == 2
	strip := list.render_control_strip()
	assert strip.toggled && strip.tooltip == 'Show all stack frames'
	list.toggle_frame_filter(ThreadStatus.stopped, mut backend)
	assert list.list_state.count == 2 && list.list_state.scroll_to == ?int(1)
	list.select_ix(0)
	list.toggle_frame_filter(ThreadStatus.stopped, mut backend)
	assert list.selected_ix == none && list.list_state.count == 1
	list.toggle_frame_filter(ThreadStatus.running, mut backend)
	assert list.list_state.count == 1
}

fn test_paths_pane_preference_and_failure_order() {
	for path in ['/unix/a', 'C:\\src\\a', '\\\\server\\share\\a'] {
		value := fixture_frame(1, path.clone(), .normal)
		absolute := abs_path_from_stack_frame(&value) or { panic(path.clone()) }
		assert absolute.get().value == path
	}
	for path in ['relative/a', 'C:relative', '\\rooted'] {
		value := fixture_frame(1, path.clone(), .normal)
		assert abs_path_from_stack_frame(&value) == none
	}
	mut backend := backend_fixture()
	backend.snapshot = WorkspaceSnapshot{
		active_debug_pane: u64(7)
		panes:             [
			Pane{ id: 3, active_project_path: ProjectPath{ worktree_id: 1, path: 'target.rs' } },
			Pane{ id: 7 },
		]
	}
	backend.frames = [fixture_frame(8, '/project/a.rs', .normal)]
	workspace := arc.new(WorkspaceIdentity{ id: 2 })
	state := arc.new(RunningIdentity{ id: 3 })
	mut list := new_fixture_list(&workspace, &state, mut backend)
	list.build_entries(false, mut backend)
	list.go_to_stack_frame(8, mut backend) or { panic(err) }
	assert backend.opened_pane == ?u64(7)
	mut failure := ''
	list.go_to_stack_frame(99, mut backend) or { failure = err.msg() }
	assert failure == 'No stack frame for ID'
	backend.unnamed_buffer = true
	list.go_to_stack_frame(8, mut backend) or { failure = err.msg() }
	assert failure == 'Could not select a stack frame for unnamed buffer'
	backend.unnamed_buffer = false
	backend.thread_id = none
	list.go_to_stack_frame(8, mut backend) or { failure = err.msg() }
	assert failure == 'No selected thread ID found' && backend.opened == 2
}

fn scoped_refreshes(mut backend FixtureBackend) {
	workspace := arc.new(WorkspaceIdentity{ id: 2 })
	state := arc.new(RunningIdentity{ id: 3 })
	mut list := new_fixture_list(&workspace, &state, mut backend)
	list.build_entries(false, mut backend)
	backend.frames = []StackFrame{}
	list.on_session_event(.threads, mut backend)
	old := list.refresh_job() or { panic('missing refresh') }
	assert old.delay_ms == 20 && !old.select_first
	list.on_session_event(.stopped, mut backend)
	current := list.refresh_job() or { panic('missing refresh') }
	assert current.select_first && current.generation == old.generation + 1
	assert backend.task_releases.load() == 2
	list.finish_refresh(old, mut backend)
	assert list.entries.len == 1
	list.finish_refresh(current, mut backend)
	assert list.entries.len == 0 && backend.task_releases.load() == 3
	assert backend.leases[1].upgrade() == none && backend.leases[2].upgrade() == none && backend.leases[3].upgrade() == none
}

fn test_refresh_debounce_cancellation_and_owned_leases_release() {
	mut backend := backend_fixture()
	backend.frames = [fixture_frame(1, '/project/a.rs', .normal)]
	scoped_refreshes(mut backend)
	assert backend.subscription_releases.load() == 1 && backend.task_releases.load() == 3
	assert backend.leases[0].upgrade() == none
}

fn expired_workspace_list(mut backend FixtureBackend) StackFrameList {
	workspace := arc.new(WorkspaceIdentity{ id: 2 })
	state := arc.new(RunningIdentity{ id: 3 })
	return new_fixture_list(&workspace, &state, mut backend)
}

fn test_closed_state_produces_empty_frames_and_no_workspace_persistence() {
	mut backend := backend_fixture()
	backend.frames = [fixture_frame(1, '/project/a.rs', .normal)]
	mut list := expired_workspace_list(mut backend)
	assert list.stack_frames(mut backend) or { panic(err) } == []StackFrame{}
	list.toggle_frame_filter(ThreadStatus.stopped, mut backend)
	assert backend.writes.len == 0
}
