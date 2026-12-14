// vtest vflags: -ownership
module agentdiff

import sync.arc

#include "@VMODROOT/modules/agent/agentdiff/fixture.h"

fn C.ad_reset()
fn C.ad_release()
fn C.ad_release_count() int
fn C.ad_op(int, u64, u64)
fn C.ad_operations() int
fn C.ad_kind(int) int
fn C.ad_target(int) u64
fn C.ad_buffer(int) u64
fn C.ad_open(int)
fn C.ad_opened_path() int
fn C.ad_poll() int

fn release_fixture(id &string) {
	assert id.len > 0
	C.ad_release()
}

fn observe_fixture(request &Observation) !Lease {
	return Lease{ id: '${request.kind}:${request.target}', release: release_fixture }
}

fn call_fixture(operation &Operation) !Reply {
	C.ad_op(int(operation.kind), operation.target, operation.buffer_id)
	if operation.kind == .open_path {
		assert operation.focus
		C.ad_open(if operation.text == 'file2' { 2 } else { 3 })
	}
	return Reply{ boolean: true, ids: [u64(41)], strings: ['forwarded'] }
}

fn hunks_fixture(snapshot &EditorData, ranges &[]AnchorRange) ![]Hunk {
	mut hunks := []Hunk{}
	for hunk in snapshot.hunks {
		for range in ranges {
			if hunk.multi_range.start <= range.end && hunk.multi_range.end >= range.start {
				hunks << hunk
				break
			}
		}
	}
	return hunks
}

fn excerpts_fixture(request &ExcerptRequest) !ExcerptResult {
	mut result := []Excerpt{}
	mut existed := false
	for prior in request.previous {
		if prior.buffer_id == request.buffer.get().id {
			existed = true
		} else {
			result << prior.clone()
		}
	}
	mut hunks := []Hunk{}
	if request.ranges.len > 0 {
		result << Excerpt{ buffer_id: request.buffer.get().id, path: request.path.clone(), path_key: request.path_key.clone(), location: i64(request.buffer.get().id * 10), ranges: request.ranges.clone() }
	}
	for excerpt in result {
		for range in excerpt.ranges {
			hunks << Hunk{ buffer_id: excerpt.buffer_id, buffer_range: range, multi_range: AnchorRange{ start: excerpt.location + range.start, end: excerpt.location + range.end }, rows: RowRange{ start: u32(range.start), end: u32(range.end) } }
		}
	}
	return ExcerptResult{ newly_added: !existed, excerpts: result, hunks: hunks }
}

fn reject_fixture(request RejectRequest) !RejectResult {
	assert request.ranges.len > 0
	C.ad_op(int(OperationKind.keep_all), request.thread.get().id, request.buffer.get().id)
	return RejectResult{ undo: [UndoBuffer{ buffer_id: request.buffer.get().id, transaction_id: u64(request.ranges.len), data: 'undo'.repeat(3) }], tasks: [arc.new(Lease{ id: 'reject-job', release: release_fixture })] }
}

fn poll_fixture(job &string) !bool {
	assert *job == 'reject-job'
	return C.ad_poll() > 0
}

fn fixture_host() arc.Arc[Backend] {
	return backend(Backend{ name: 'fixture backend'.repeat(2), call: call_fixture, observe: observe_fixture, hunks: hunks_fixture, excerpts: excerpts_fixture, reject: reject_fixture, poll: poll_fixture })
}

fn change_for(owner &arc.Arc[Buffer]) ChangedBuffer {
	return ChangedBuffer{ buffer: owner.clone(), diff: arc.new(Diff{ id: owner.get().id, ranges: [AnchorRange{ start: 1, end: 3 }] }) }
}

fn sample_hunks() []Hunk {
	return [
		Hunk{ buffer_id: 1, buffer_range: AnchorRange{ start: 1, end: 2 }, multi_range: AnchorRange{ start: 10, end: 20 }, rows: RowRange{ start: 1, end: 2 } },
		Hunk{ buffer_id: 1, buffer_range: AnchorRange{ start: 3, end: 4 }, multi_range: AnchorRange{ start: 30, end: 40 }, rows: RowRange{ start: 3, end: 4 } },
		Hunk{ buffer_id: 2, buffer_range: AnchorRange{ start: 5, end: 6 }, multi_range: AnchorRange{ start: 50, end: 60 }, rows: RowRange{ start: 5, end: 6 } },
	]
}

fn test_selection_next_fallback_and_outside_cursor() {
	C.ad_reset()
	host := fixture_host()
	mut runtime := Runtime{}
	owner := editor(10, EditorData{ hunks: sample_hunks(), cursor: Point{ row: 3 } })
	snapshot := owner.get().state.snapshot()
	reviewed := [snapshot.hunks[1]]
	update_editor_selection(&owner, &snapshot, &reviewed, &host, mut runtime)
	assert owner.get().state.snapshot().selections[0].start == 50
	mut last_state := owner.get().state.snapshot()
	last_state.cursor = Point{ row: 5 }
	owner.get().state.replace(last_state)
	last_snapshot := owner.get().state.snapshot()
	last := [last_snapshot.hunks[2]]
	update_editor_selection(&owner, &last_snapshot, &last, &host, mut runtime)
	assert owner.get().state.snapshot().selections[0].start == 10
	mut outside := owner.get().state.snapshot()
	outside.cursor = Point{ row: 99 }
	owner.get().state.replace(outside)
	before := C.ad_operations()
	outside_snapshot := owner.get().state.snapshot()
	update_editor_selection(&owner, &outside_snapshot, &reviewed, &host, mut runtime)
	assert C.ad_operations() == before
}

fn test_reject_groups_undo_deferred_and_pending_tasks() {
	C.ad_reset()
	host := fixture_host()
	mut runtime := Runtime{}
	first := buffer(1, BufferData{ path: ['a'] })
	second := buffer(2, BufferData{ path: ['b'] })
	owner_workspace := workspace(8, WorkspaceData{})
	weak := owner_workspace.downgrade()
	owner_thread := thread(9, ThreadData{})
	owner := editor(10, EditorData{ buffers: [first.clone(), second.clone()], hunks: sample_hunks(), cursor: Point{ row: 99 } })
	snapshot := owner.get().state.snapshot()
	reject_edits_in_ranges(&owner, &snapshot, &owner_thread, all_ranges(), &weak, &host, mut runtime)
	undo := owner_thread.get().state.snapshot()
	assert undo.last_reject_undo.len == 2
	for item in undo.last_reject_undo {
		assert item.transaction_id == if item.buffer_id == 1 { u64(2) } else { u64(1) }
	}
	assert runtime.deferred.len == 1
	assert runtime.tasks.len == 2
	for index in 0 .. runtime.tasks.len {
		assert runtime.tasks[index].lease.strong_count() == 1
	}
	assert C.ad_release_count() == 0
	runtime.run_deferred(&host)
	assert runtime.deferred.len == 0
	runtime.poll_tasks()
	assert runtime.tasks.len == 1
	runtime.poll_tasks()
	assert runtime.tasks.len == 0
	assert C.ad_release_count() == 2
}

fn test_pane_reuse_sorted_excerpts_deleted_folding_and_focus() {
	C.ad_reset()
	host := fixture_host()
	mut runtime := Runtime{}
	a := buffer(1, BufferData{ path: ['a'], project_path: [ProjectPath{ path: 'file1' }] })
	z := buffer(2, BufferData{ path: ['z'], project_path: [ProjectPath{ path: 'file2' }], deleted: true })
	untitled := buffer(3, BufferData{})
	owner_thread := thread(4, ThreadData{ changed: [change_for(&z), change_for(&untitled),
		change_for(&a)] })
	owner_workspace := workspace(5, WorkspaceData{})
	pane := deploy_in_workspace(owner_thread.clone(), &owner_workspace, &host, mut runtime)
	state := pane.get().state.snapshot()
	assert state.excerpts.map(it.path) == ['a', 'z']
	assert pane.get().editor.get().state.snapshot().folded_buffers == [u64(2)]
	same := deploy_in_workspace(owner_thread.clone(), &owner_workspace, &host, mut runtime)
	assert same.get().id == pane.get().id
	mut editor_state := pane.get().editor.get().state.snapshot()
	editor_state.contains_focus = true
	pane.get().editor.get().state.replace(editor_state)
	owner_thread.get().state.replace(ThreadData{})
	pane.get().update_excerpts(mut runtime)
	assert pane.get().state.snapshot().excerpts.len == 0
	assert pane.get().focus_handle() == pane.get().focus_id
	assert pane.get().render().background == ?string('editor_background')
	owner_thread.get().state.replace(ThreadData{ changed: [change_for(&a)] })
	pane.get().update_excerpts(mut runtime)
	assert pane.get().render().background == none
	assert pane.get().editor.get().state.snapshot().focused
}

fn register_fixture(controller &AgentDiff, owner_workspace &arc.Arc[Workspace], owner_thread &arc.Arc[Thread], mut runtime Runtime) {
	weak := owner_workspace.downgrade()
	controller.register_active_thread_impl(owner_workspace.get().id, &weak, owner_thread.clone(), mut runtime)
	controller.run_deferred_registration(mut runtime)
}

fn test_registry_scopes_thread_replacement_disable_and_release() {
	C.ad_reset()
	host := fixture_host()
	mut runtime := Runtime{}
	mut app := App{}
	controller := global_diff(mut app, &host)
	a := buffer(1, BufferData{ path: ['a'] })
	b := buffer(2, BufferData{ path: ['b'] })
	first_workspace := workspace(10, WorkspaceData{})
	second_workspace := workspace(11, WorkspaceData{})
	first_editor := editor(20, EditorData{ buffers: [a.clone()], workspace: [first_workspace.downgrade()], hunks: [sample_hunks()[0]] })
	second_editor := editor(21, EditorData{ buffers: [b.clone()], workspace: [second_workspace.downgrade()], hunks: [sample_hunks()[2]] })
	first_workspace.get().state.replace(WorkspaceData{ editors: [first_editor.clone()], active_editor: [first_editor.clone()] })
	second_workspace.get().state.replace(WorkspaceData{ editors: [second_editor.clone()] })
	first_thread := thread(30, ThreadData{ changed: [change_for(&a)] })
	second_thread := thread(31, ThreadData{ changed: [change_for(&b)] })
	register_fixture(controller.get(), &first_workspace, &first_thread, mut runtime)
	register_fixture(controller.get(), &second_workspace, &second_thread, mut runtime)
	assert controller.get().editor_state(20) == .reviewing
	assert controller.get().editor_state(21) == .reviewing
	assert first_editor.get().state.snapshot().all_hunks_expanded
	first_thread.get().state.replace(ThreadData{})
	controller.get().update_reviewing_editors(10, mut runtime)
	assert controller.get().editor_state(20) == .idle
	assert controller.get().editor_state(21) == .reviewing
	replacement := thread(32, ThreadData{ changed: [change_for(&a)] })
	register_fixture(controller.get(), &first_workspace, &replacement, mut runtime)
	assert controller.get().editor_state(20) == .reviewing
	controller.get().editor_released(10, 1, 20)
	registry := controller.get().state.snapshot()
	assert registry.workspaces[10].editors.len == 0
	runtime.single_file_review = false
	controller.get().settings_changed(mut runtime)
	assert controller.get().editor_state(20) == .idle
	assert controller.get().editor_state(21) == .idle
	assert second_editor.get().state.snapshot().diff_renderer.len == 0
}

fn test_post_review_navigation_preserves_original_snapshot_and_iterator() {
	C.ad_reset()
	host := fixture_host()
	mut runtime := Runtime{}
	mut app := App{}
	controller := global_diff(mut app, &host)
	a := buffer(1, BufferData{ path: ['a'], project_path: [ProjectPath{ path: 'file1' }] })
	b := buffer(2, BufferData{ path: ['b'], project_path: [ProjectPath{ path: 'file2' }] })
	c := buffer(3, BufferData{ path: ['c'], project_path: [ProjectPath{ path: 'file3' }] })
	workspace_owner := workspace(10, WorkspaceData{})
	owner := editor(20, EditorData{ buffers: [a.clone()], workspace: [workspace_owner.downgrade()], hunks: [sample_hunks()[0]], selections: [AnchorRange{ start: 10, end: 10 }], cursor: Point{ row: 99 } })
	workspace_owner.get().state.replace(WorkspaceData{ editors: [owner.clone()], active_editor: [owner.clone()] })
	thread_owner := thread(30, ThreadData{ changed: [change_for(&a), change_for(&b), change_for(&c)] })
	register_fixture(controller.get(), &workspace_owner, &thread_owner, mut runtime)
	assert controller.get().review_in_active_editor(&workspace_owner, .keep, mut runtime)
	assert C.ad_opened_path() == 2
	C.ad_open(0)
	thread_owner.get().state.replace(ThreadData{ changed: [change_for(&b), change_for(&c)] })
	assert controller.get().review_in_active_editor(&workspace_owner, .keep_all, mut runtime)
	assert C.ad_opened_path() == 0
	thread_owner.get().state.replace(ThreadData{ changed: [change_for(&a), change_for(&a),
		change_for(&c)] })
	assert controller.get().review_in_active_editor(&workspace_owner, .keep_all, mut runtime)
	assert C.ad_opened_path() == 0
	snapshot := EditorData{ hunks: sample_hunks() }
	assert post_review_state(&snapshot) == .pending
}

fn test_toolbar_states_hunk_controls_actions_and_source_noop() {
	C.ad_reset()
	host := fixture_host()
	mut runtime := Runtime{}
	mut app := App{}
	controller := global_diff(mut app, &host)
	workspace_owner := workspace(1, WorkspaceData{})
	thread_owner := thread(2, ThreadData{ pending_edit_tools: true })
	pane := new_pane(thread_owner.clone(), workspace_owner.downgrade(), host.clone(), mut runtime)
	mut toolbar := new_toolbar(host.clone(), mut runtime)
	empty_editors := []arc.Arc[Editor]{}
	panes := [pane.clone()]
	assert toolbar.set_active_pane_item(&panes, &empty_editors, controller.get(), mut runtime) == .primary_right
	assert toolbar.render().spinner
	runtime.toolbar_agent_review = false
	assert toolbar.location(&runtime) == .hidden
	action := 'KeepAll'
	before := C.ad_operations()
	toolbar.dispatch_action(&action, mut runtime)
	assert C.ad_operations() == before + 1
	assert runtime.deferred.len == 1
	runtime.run_deferred(&host)
	assert C.ad_kind(C.ad_operations() - 1) == int(OperationKind.deferred_action)
	owner := editor(4, EditorData{ focus_id: 5 })
	weak := workspace_owner.downgrade()
	runtime.opaque_window = false
	controls := render_diff_hunk_controls(6, AnchorRange{ start: 10, end: 20 }, true, 18, &thread_owner, &owner, weak, &host, &runtime)
	assert controls.buttons.len == 4
	assert controls.buttons[0].disabled
	assert !controls.shadow
	reject := 'reject'
	before_reject := C.ad_operations()
	controls.activate(&reject, mut runtime)
	assert C.ad_operations() == before_reject
	next := 'next_hunk'
	controls.activate(&next, mut runtime)
	assert C.ad_kind(C.ad_operations() - 2) == int(OperationKind.go_to_hunk)
	assert C.ad_kind(C.ad_operations() - 1) == int(OperationKind.expand_selected)
	before_noop := C.ad_operations()
	toolbar.pane_focus_update(true)
	assert C.ad_operations() == before_noop
}

fn pane_scope(host &arc.Arc[Backend], thread_owner &arc.Arc[Thread], workspace_owner &arc.Arc[Workspace], mut runtime Runtime) {
	pane := new_pane(thread_owner.clone(), workspace_owner.downgrade(), host.clone(), mut runtime)
	assert *pane.get().service_name() == host.get().name
	assert host.strong_count() == 3
}

fn test_native_shared_payload_subscription_and_arc_cleanup() {
	C.ad_reset()
	host := fixture_host()
	thread_owner := thread(1, ThreadData{})
	workspace_owner := workspace(2, WorkspaceData{})
	mut runtime := Runtime{}
	pane_scope(&host, &thread_owner, &workspace_owner, mut runtime)
	assert host.strong_count() == 1
	assert thread_owner.strong_count() == 1
	assert C.ad_release_count() == 3
	shared_lease_scope()
	assert C.ad_release_count() == 4
}

struct SharedProbe implements Owned, IClone {
	leases []arc.Arc[Lease]
}

fn shared_lease_scope() {
	owner := share(SharedProbe{ leases: [arc.new(Lease{ id: 'shared-drop', release: release_fixture })] })
	snapshot := owner.snapshot()
	assert snapshot.leases[0].strong_count() == 2
}

fn test_item_forwarding_unicode_titles_and_explicit_unavailable() {
	C.ad_reset()
	host := fixture_host()
	workspace_owner := workspace(1, WorkspaceData{})
	thread_owner := thread(2, ThreadData{ title: ['é'.repeat(21)] })
	mut runtime := Runtime{}
	pane := new_pane(thread_owner, workspace_owner.downgrade(), host, mut runtime)
	assert pane.get().tab_content_text() == 'Review: ' + 'é'.repeat(20) + '…'
	assert pane.get().tab_tooltip_content().title == 'é'.repeat(21)
	assert pane.get().tab_content(false).muted
	assert pane.get().can_save()
	assert pane.get().can_split()
	assert pane.get().navigate('owned navigation'.repeat(3), mut runtime)
	assert pane.get().to_item_events(.title_changed, mut runtime) == ['forwarded']
	assert pane.get().for_each_project_item(mut runtime) == [u64(41)]
	pane.get().save_as() or { assert err.msg().contains('unreachable') }
	missing := backend(Backend{})
	request := Operation{ kind: .open_path }
	missing.get().call(&request) or { assert err.msg().contains('unavailable') }
}

fn self_projection_scope(pane &arc.Arc[AgentDiffPane], mut runtime Runtime) {
	name := 'AgentDiffPane'
	before := pane.strong_count()
	projection := pane.get().act_as_type(&name, pane, mut runtime)
	assert projection.panes.len == 1
	assert projection.panes[0].get().id == pane.get().id
	assert pane.strong_count() == before + 1
}

fn test_owned_paths_worktree_identity_and_self_projection() {
	C.ad_reset()
	host := fixture_host()
	workspace_owner := workspace(1, WorkspaceData{})
	mut runtime := Runtime{}
	path := 'same-path'.repeat(4)
	a := buffer(1, BufferData{ worktree_id: 10, path: [path.clone()] })
	b := buffer(2, BufferData{ worktree_id: 20, path: [path.clone()] })
	thread_owner := thread(2, ThreadData{ changed: [change_for(&a), change_for(&b)] })
	pane := new_pane(thread_owner, workspace_owner.downgrade(), host, mut runtime)
	target := PathKey{ sort_prefix: 20, path: path.clone() }
	pane.get().move_to_path(&target, mut runtime)
	assert pane.get().editor.get().state.snapshot().selections[0].start == 21
	before := pane.strong_count()
	self_projection_scope(&pane, mut runtime)
	assert pane.strong_count() == before
	mut snapshot := pane.get().editor.get().state.snapshot()
	snapshot.active_project_path = [ProjectPath{ worktree_id: 20, path: path.clone() }]
	pane.get().editor.get().state.replace(snapshot)
	projected := pane.get().active_project_path() or { panic('expected active project path') }
	assert projected.worktree_id == 20
	assert projected.path == path
}
