// vtest vflags: -ownership
// SPDX-License-Identifier: GPL-3.0-or-later
module tasksui

import sync.arc
import modules.tasks.tasktemplate as task
import modules.tasks.taskmodal as modal

struct NoRelease implements Drop, modal.NativeRelease {}
fn (mut value NoRelease) release(_ u64) {}
fn (mut value NoRelease) drop() {}
fn handle(id u64) arc.Arc[modal.NativeHandle] { return modal.native_handle(id, NoRelease{}) }
struct CountRelease implements Drop, modal.NativeRelease {
mut:
	owners []arc.Arc[modal.NativeHandle]
	count arc.Atomic[int]
}
fn (mut value CountRelease) release(_ u64) { value.count.add(1) }
fn (mut value CountRelease) drop() { modal.release_handles(mut value.owners); value.count.drop(); unsafe { value.owners.free() } }

struct ScheduledTemplate {
pub:
	source modal.SourceKind
	template task.TaskTemplate
	context modal.TaskContext
}
struct MockHost {
mut:
	workspace arc.Arc[modal.NativeHandle] = handle(1)
	store arc.Arc[modal.NativeHandle] = handle(2)
	await_releases arc.Atomic[int] = arc.new_atomic(0)
	next_id u64 = 100
	observed int
	registered []u64
	last []modal.Candidate
	debugger bool
	debugger_actions []modal.Spawn
	jobs []WorkspaceWork
	log_errors []bool
	can_schedule bool = true
	resolve bool = true
	context_choice modal.ContextChoice
	scheduled []modal.Candidate
	scheduled_templates []ScheduledTemplate
	omit_history []bool
	toggles int
	toggle_contexts []arc.Arc[modal.TaskContexts]
	toggle_overrides []?modal.TaskOverrides
	collab bool
	inventory bool = true
	snapshots []WorkspaceSnapshot
	editor_results []EditorContextPoll
	list_results []TaskListPoll
	editor_context_calls int
	editor_snapshot_calls int
	lsp_flags []bool
	point_exists bool = true
	buffer_exists bool = true
	selection_exists bool = true
	list_calls int
	list_worktrees []?u64
	list_buffers []u64
	list_languages []u64
	paths map[u64]string
}
fn (mut host MockHost) observe_workspaces(observer WorkspaceObserver) { host.observed++; observer.on_workspace(1, mut host) }
fn (mut host MockHost) register_workspace_actions(id u64, _ SpawnHandler, _ RerunHandler) { host.registered << id }
fn (mut host MockHost) last_scheduled(_ u64, _ ?string) ?modal.Candidate { if host.last.len == 0 { return none }; return host.last.pop() }
fn (mut host MockHost) workspace_handle(_ u64) arc.Weak[modal.NativeHandle] { return host.workspace.downgrade() }
fn (mut host MockHost) has_debugger_provider(_ u64) bool { return host.debugger }
fn (mut host MockHost) debugger_spawn(_ &modal.NativeHandle, action &modal.Spawn) { host.debugger_actions << action.clone() }
fn (mut host MockHost) spawn_workspace_job(job WorkspaceWork, log_errors bool) { host.jobs << job; host.log_errors << log_errors }
fn (mut host MockHost) can_schedule_tasks(_ u64) bool { return host.can_schedule }
fn (mut host MockHost) resolve_task(_ &modal.SourceKind, template &task.TaskTemplate, _ &modal.TaskContext) ?modal.ResolvedTask {
	if !host.resolve { return none }
	return modal.ResolvedTask{value: task.ResolvedTask{original_task: template.clone(), resolved: task.SpawnInTerminal{command_label: template.command.clone(), reveal_target: template.reveal_target, allow_concurrent_runs: template.allow_concurrent_runs, use_new_terminal: template.use_new_terminal}}}
}
fn (mut host MockHost) context_for_task(_ &modal.TaskContexts, _ &modal.SourceKind, _ &task.TaskTemplate) modal.ContextChoice { return host.context_choice }
fn (mut host MockHost) schedule_resolved(_ &modal.NativeHandle, candidate modal.Candidate, omit bool) { host.scheduled << candidate; host.omit_history << omit }
fn (mut host MockHost) schedule_template(_ &modal.NativeHandle, source modal.SourceKind, template &task.TaskTemplate, context &modal.TaskContext, omit bool) { host.scheduled_templates << ScheduledTemplate{source: source, template: template.clone(), context: context.clone()}; host.omit_history << omit }
fn (mut host MockHost) task_store(_ u64) arc.Arc[modal.NativeHandle] { return host.store.clone() }
fn (mut host MockHost) is_via_collab(_ u64) bool { return host.collab }
fn (mut host MockHost) toggle_tasks_modal(_ &modal.NativeHandle, factory ModalFactory) { host.toggles++; host.toggle_contexts << factory.contexts.clone(); host.toggle_overrides << factory.overrides; drop_owned(factory) }
fn (mut host MockHost) has_task_inventory(_ u64) bool { return host.inventory }
fn (mut host MockHost) context_location(contexts &modal.TaskContexts) ?modal.Location { if contexts.active_item.len == 0 || contexts.active_item[0].location.len == 0 { return none }; return contexts.active_item[0].location[0].clone() }
fn (mut host MockHost) context_worktree(contexts &modal.TaskContexts) ?u64 { if contexts.active_worktree.len == 0 { return none }; return contexts.active_worktree[0].id }
fn (mut host MockHost) language_at(_ u64, _ &modal.NativeHandle) ?arc.Arc[modal.NativeHandle] { return handle(90) }
fn (mut host MockHost) begin_list_tasks(_ &modal.NativeHandle, buffer []arc.Arc[modal.NativeHandle], language []arc.Arc[modal.NativeHandle], worktree ?u64) arc.Arc[modal.NativeHandle] {
	host.list_calls++; host.list_worktrees << worktree
	for value in buffer { host.list_buffers << value.get().id }
	for value in language { host.list_languages << value.get().id }
	mut capture := CountRelease{owners: buffer, count: host.await_releases.clone()}
	mut languages := language
	for languages.len > 0 { capture.owners << languages.pop() }
	host.next_id++; return modal.native_handle(host.next_id, capture)
}
fn (mut host MockHost) poll_list_tasks(_ u64) TaskListPoll { if host.list_results.len == 0 { return TaskListPoll{} }; return host.list_results.pop_left() }
fn (mut host MockHost) workspace_snapshot(_ &modal.NativeHandle) WorkspaceSnapshot { if host.snapshots.len == 0 { return WorkspaceSnapshot{} }; return host.snapshots.pop_left() }
fn (mut host MockHost) begin_editor_context(editor arc.Arc[modal.NativeHandle]) arc.Arc[modal.NativeHandle] { host.editor_context_calls++; host.next_id++; return modal.native_handle(host.next_id, CountRelease{owners: [editor], count: host.await_releases.clone()}) }
fn (mut host MockHost) poll_editor_context(_ u64) EditorContextPoll { if host.editor_results.len == 0 { return EditorContextPoll{} }; return host.editor_results.pop_left() }
fn (mut host MockHost) editor_snapshot(_ u64) EditorSnapshot { host.editor_snapshot_calls++; return EditorSnapshot{multi_buffer: handle(20), snapshot: handle(21), selection_head: handle(22)} }
fn (mut host MockHost) point_to_buffer_offset(_ u64, _ &modal.NativeHandle) ?BufferPosition { if !host.point_exists { return none }; return BufferPosition{snapshot: handle(23), remote_id: 24, offset: 5} }
fn (mut host MockHost) anchor_before(snapshot u64, offset u64) arc.Arc[modal.NativeHandle] { assert snapshot == 23 && offset == 5; return handle(25) }
fn (mut host MockHost) buffer_for_remote_id(multi u64, remote u64) ?arc.Arc[modal.NativeHandle] { assert multi == 20 && remote == 24; if !host.buffer_exists { return none }; return handle(26) }
fn (mut host MockHost) editor_lsp_sources(_ u64, current bool, previous bool) []arc.Arc[modal.NativeHandle] { host.lsp_flags << [current, previous]; return [handle(27)] }
fn (mut host MockHost) anchor_to_buffer_anchor(_ u64, _ &modal.NativeHandle) ?arc.Arc[modal.NativeHandle] { if !host.selection_exists { return none }; return handle(28) }
fn (mut host MockHost) path_to_string_lossy(path &modal.Path) string { return host.paths[path.lease.get().id].clone() }
fn (mut host MockHost) finish_one_job() {
	mut job := host.jobs.pop_left()
	mut completed := false
	for _ in 0 .. 10 { if job.poll(mut host) or { panic(err) } { completed = true; break } }
	assert completed
	drop_owned(job)
}
fn worktree(id u64, visible bool, directory bool) WorktreeInfo { return WorktreeInfo{id: id, visible: visible, root_entry_present: true, root_is_directory: directory, abs_path: modal.Path{lease: handle(id)}} }
fn template_candidate(label string, kind modal.SourceType, tags []string) modal.TemplateCandidate { return modal.TemplateCandidate{source: modal.SourceKind{kind: kind}, template: task.TaskTemplate{label: label.clone(), command: label, tags: tags}} }
fn resolved_candidate(label string) modal.Candidate { return modal.Candidate{source: modal.SourceKind{kind: .worktree}, task: modal.ResolvedTask{value: task.ResolvedTask{original_task: task.TaskTemplate{label: label.clone(), command: label.clone()}, resolved: task.SpawnInTerminal{command_label: label, use_new_terminal: true}}}} }

fn test_external_item_filter_keeps_exact_variables_and_original_value_bytes() {
	mut host := MockHost{paths: {7: '/project'}}
	mut context := modal.TaskContext{cwd: [modal.Path{lease: handle(8)}], task_variables: {'ZED_FILE': '/external/file'.to_owned(), 'ZED_FILENAME': 'file', 'ZED_STEM': 'file', 'ZED_DIRNAME': '/external', 'ZED_ROW': '1', 'ZED_COLUMN': '2', 'ZED_SELECTED_TEXT': 'text', 'ZED_SYMBOL': 'symbol', 'ZED_RUNNABLE_SYMBOL': 'run', 'ZED_LANGUAGE': 'Rust', 'ZED_RELATIVE_FILE': 'old/file', 'ZED_RELATIVE_DIR': 'old', 'ZED_GIT_REF': 'main', 'ZED_CUSTOM_TEST': 'old', 'ZED_WORKTREE_ROOT': '/old'}, project_env: {'OLD': '1'}}
	bytes := uint(context.task_variables['ZED_FILE'].str)
	root := modal.Path{lease: handle(7)}
	use_project_root_for_external_item(mut context, &root, mut host)
	assert context.task_variables.len == 11 && context.task_variables['ZED_WORKTREE_ROOT'] == '/project'
	assert uint(context.task_variables['ZED_FILE'].str) == bytes
	assert 'ZED_RELATIVE_FILE' !in context.task_variables && 'ZED_GIT_REF' !in context.task_variables && 'ZED_CUSTOM_TEST' !in context.task_variables
	assert context.cwd.len == 1 && context.cwd[0].lease.get().id == 7 && context.project_env.len == 0
}

fn test_single_file_editor_still_supplies_location_and_uses_visible_project_root() {
	mut host := MockHost{paths: {7: '/project', 8: '/single'}}
	host.snapshots << WorkspaceSnapshot{active_item_worktree: 8, active_editor: [handle(10)], worktrees: [worktree(8, true, false), worktree(7, true, true)], visible_worktree_order: [u64(8), 7]}
	host.editor_results << EditorContextPoll{ready: true, contexts: [modal.TaskContext{task_variables: {'ZED_FILE': '/single/file', 'ZED_RELATIVE_FILE': 'file'}, project_env: {'WRONG': 'yes'}}]}
	mut work := task_contexts(host.workspace.get(), mut host)
	assert host.editor_context_calls == 1 && host.editor_snapshot_calls == 2 && host.lsp_flags == [false, false]
	assert work.poll(mut host)
	mut contexts := work.take_result() or { panic('missing contexts') }
	assert contexts.get().active_item[0].worktree_id == none
	assert contexts.get().active_item[0].location[0].buffer.get().id == 26
	assert contexts.get().active_item[0].location[0].start.get().id == 25 && contexts.get().active_item[0].location[0].end.get().id == 25
	assert contexts.get().active_item[0].context.task_variables == {'ZED_FILE': '/single/file', 'ZED_WORKTREE_ROOT': '/project'}
	assert contexts.get().active_worktree[0].id == 7 && contexts.get().other_worktrees.len == 0
	assert contexts.get().lsp_sources[0].get().id == 27 && contexts.get().latest_selection[0].get().id == 28
	assert host.await_releases.load() == 1
	contexts.drop(); work.drop()
}

fn test_active_visible_item_wins_and_other_worktrees_exclude_it() {
	mut host := MockHost{paths: {7: '/one', 9: '/two'}}
	host.snapshots << WorkspaceSnapshot{active_item_worktree: 9, active_editor: [handle(10)], worktrees: [worktree(7, true, true), worktree(9, true, true)], visible_worktree_order: [u64(7), 9]}
	host.editor_results << EditorContextPoll{ready: true, contexts: [modal.TaskContext{task_variables: {'ZED_RELATIVE_FILE': 'keep'}, project_env: {'KEEP': 'yes'}}]}
	mut work := task_contexts(host.workspace.get(), mut host); assert work.poll(mut host)
	contexts := work.take_result() or { panic('missing contexts') }
	assert contexts.get().active_item[0].worktree_id == ?u64(9) && contexts.get().active_worktree[0].id == 9
	assert contexts.get().other_worktrees.len == 1 && contexts.get().other_worktrees[0].id == 7
	assert contexts.get().active_item[0].context.project_env['KEEP'] == 'yes'
	assert contexts.get().active_item[0].context.task_variables['ZED_RELATIVE_FILE'] == 'keep'
}

fn test_non_project_editor_is_ignored_and_single_remaining_directory_falls_back() {
	mut host := MockHost{paths: {7: '/one'}}
	host.snapshots << WorkspaceSnapshot{active_editor: [handle(10)], worktrees: [worktree(7, true, true)]}
	mut work := task_contexts(host.workspace.get(), mut host)
	assert host.editor_context_calls == 0 && host.editor_snapshot_calls == 0
	assert work.poll(mut host)
	contexts := work.take_result() or { panic('missing contexts') }
	assert contexts.get().active_item.len == 0 && contexts.get().active_worktree[0].id == 7
	assert contexts.get().other_worktrees.len == 0
}

fn test_location_failures_do_not_remove_editor_context_and_latest_selection_is_optional() {
	for missing_point in [true, false] {
		mut host := MockHost{point_exists: !missing_point, buffer_exists: missing_point, selection_exists: false}
		host.snapshots << WorkspaceSnapshot{active_item_worktree: 8, active_editor: [handle(10)]}
		host.editor_results << EditorContextPoll{ready: true, contexts: [modal.TaskContext{task_variables: {'ZED_FILE': '/single'}}]}
		mut work := task_contexts(host.workspace.get(), mut host); assert work.poll(mut host)
		contexts := work.take_result() or { panic('missing contexts') }
		assert contexts.get().active_item.len == 1 && contexts.get().active_item[0].location.len == 0
		assert contexts.get().latest_selection.len == 0 && contexts.get().lsp_sources.len == 1
		assert contexts.get().active_item[0].context.task_variables == {'ZED_FILE': '/single'}
	}
}

fn test_context_task_cancellation_releases_native_editor_and_original_path_owners() {
	mut host := MockHost{paths: {7: '/project'}}
	editor := handle(10); editor_weak := editor.downgrade()
	path := handle(7); path_weak := path.downgrade()
	host.snapshots << WorkspaceSnapshot{active_item_worktree: 7, active_editor: [editor], worktrees: [WorktreeInfo{id: 7, visible: true, root_entry_present: true, root_is_directory: true, abs_path: modal.Path{lease: path}}], visible_worktree_order: [u64(7)]}
	mut work := task_contexts(host.workspace.get(), mut host)
	assert !work.poll(mut host)
	work.drop()
	assert editor_weak.upgrade() == none && path_weak.upgrade() == none
	assert host.await_releases.load() == 1
}

fn test_init_installs_invokable_handlers_and_debugger_provider_has_precedence() {
	mut host := MockHost{debugger: true}
	init(mut host); assert host.observed == 1 && host.registered == [u64(1)]
	spawn_task_or_modal(host.workspace.get(), &modal.Spawn{kind: .by_name, value: 'test', reveal_target: .center}, mut host)
	assert host.jobs.len == 0 && host.debugger_actions.len == 1
	assert host.debugger_actions[0].kind == .by_name && host.debugger_actions[0].value == 'test'
	host.debugger = false
	SpawnHandler{}.invoke(host.workspace.get(), &modal.Spawn{kind: .by_tag, value: 'unit'}, mut host)
	assert host.jobs.len == 1 && host.log_errors == [true]
	for host.jobs.len > 0 { job := host.jobs.pop(); drop_owned(job) }
}

fn test_rerun_overrides_false_and_none_preserve_unrelated_resolved_fields() {
	mut candidate := resolved_candidate('command'.to_owned())
	before := uint(candidate.task.value.resolved.command_label.str)
	apply_rerun_overrides(&modal.Rerun{allow_concurrent_runs: true, use_new_terminal: false}, mut candidate.task)
	assert candidate.task.value.resolved.allow_concurrent_runs && !candidate.task.value.resolved.use_new_terminal
	assert uint(candidate.task.value.resolved.command_label.str) == before
	apply_rerun_overrides(&modal.Rerun{}, mut candidate.task)
	assert candidate.task.value.resolved.allow_concurrent_runs && !candidate.task.value.resolved.use_new_terminal
	assert candidate.task.value.original_task.label == 'command'
}

fn test_rerun_without_reevaluation_schedules_immediately_and_missing_history_opens_modal() {
	mut host := MockHost{}
	host.last << resolved_candidate('previous')
	RerunHandler{}.invoke(host.workspace.get(), &modal.Rerun{use_new_terminal: false}, mut host)
	assert host.scheduled.len == 1 && host.jobs.len == 0 && host.omit_history == [false]
	assert !host.scheduled[0].task.value.resolved.use_new_terminal
	RerunHandler{}.invoke(host.workspace.get(), &modal.Rerun{}, mut host)
	assert host.jobs.len == 1 && host.log_errors == [false]
	host.finish_one_job()
	assert host.toggles == 1
}

fn test_reevaluated_rerun_checks_schedulability_and_resolves_original_template() {
	mut host := MockHost{can_schedule: false}
	host.last << resolved_candidate('original')
	RerunHandler{}.invoke(host.workspace.get(), &modal.Rerun{reevaluate_context: true, allow_concurrent_runs: true}, mut host)
	assert host.jobs.len == 1 && host.scheduled.len == 0
	host.finish_one_job(); assert host.scheduled.len == 0
	host.can_schedule = true; host.last << resolved_candidate('original')
	RerunHandler{}.invoke(host.workspace.get(), &modal.Rerun{reevaluate_context: true, allow_concurrent_runs: true}, mut host)
	host.finish_one_job()
	assert host.scheduled.len == 1 && host.scheduled[0].task.value.resolved.allow_concurrent_runs
	assert host.scheduled[0].task.value.resolved.command_label == 'original'
}

fn test_collaboration_blocks_modal_and_toggle_releases_expired_workspace_captures() {
	mut host := MockHost{collab: true}
	mut blocked := toggle_modal(host.workspace.get(), .center, mut host)
	assert blocked.poll(mut host) or { panic(err) }
	assert host.toggles == 0 && host.store.strong_count() == 1
	host.collab = false
	mut waiting := toggle_modal(host.workspace.get(), .center, mut host)
	host.workspace.drop()
	assert waiting.poll(mut host) or { panic(err) }
	assert host.toggles == 0 && host.store.strong_count() == 1
}

struct CountingPredicate implements Drop, TaskPredicate {
mut:
	called int
	calls arc.Atomic[int]
	drops arc.Atomic[int]
	capture arc.Arc[string]
}
fn (mut predicate CountingPredicate) test(_ &modal.SourceKind, template &task.TaskTemplate) bool { predicate.called++; predicate.calls.add(1); assert *predicate.capture.get() == 'filter'; return predicate.called != 2 && template.label.len > 0 }
fn (mut predicate CountingPredicate) drop() { predicate.drops.add(1); predicate.capture.drop(); predicate.calls.drop(); predicate.drops.drop() }

fn test_filtered_tasks_await_context_and_inventory_separately_and_preserve_mutable_predicate() {
	mut host := MockHost{paths: {7: '/project'}}
	host.snapshots << WorkspaceSnapshot{active_item_worktree: 7, active_editor: [handle(10)], worktrees: [worktree(7, true, true)], visible_worktree_order: [u64(7)]}
	calls := arc.new_atomic(0); drops := arc.new_atomic(0)
	capture := arc.new('filter'.to_owned()); weak := capture.downgrade()
	mut work := spawn_tasks_filtered(CountingPredicate{calls: calls.clone(), drops: drops.clone(), capture: capture}, modal.TaskOverrides{reveal_target: .center}, host.workspace.downgrade())
	assert !(work.poll(mut host) or { panic(err) }) && work.phase == .contexts
	assert !(work.poll(mut host) or { panic(err) }) && host.list_calls == 0
	host.editor_results << EditorContextPoll{ready: true, contexts: [modal.TaskContext{}]}
	assert !(work.poll(mut host) or { panic(err) }) && work.phase == .list
	assert host.list_buffers == [u64(26)] && host.list_languages == [u64(90)] && host.list_worktrees == [?u64(7)]
	assert !(work.poll(mut host) or { panic(err) }) && calls.load() == 0
	host.list_results << TaskListPoll{ready: true, tasks: [template_candidate('first', .worktree, []string{}), template_candidate('second', .worktree, []string{}), template_candidate('third', .worktree, []string{})]}
	assert work.poll(mut host) or { panic(err) }
	assert calls.load() == 3 && drops.load() == 1 && weak.upgrade() == none
	assert host.scheduled_templates.len == 2
	assert host.scheduled_templates[0].template.label == 'first' && host.scheduled_templates[1].template.label == 'third'
	assert host.scheduled_templates[0].template.reveal_target == .center && host.omit_history == [false, false]
	assert host.await_releases.load() == 2
}

fn test_empty_filter_fallback_preserves_override_and_debugger_precedence() {
	mut host := MockHost{inventory: false, debugger: true}
	mut work := spawn_tasks_filtered(NamedFilter{kind: .name, value: 'absent'.to_owned()}, modal.TaskOverrides{reveal_target: .center}, host.workspace.downgrade())
	assert !(work.poll(mut host) or { panic(err) })
	assert !(work.poll(mut host) or { panic(err) })
	assert work.poll(mut host) or { panic(err) }
	assert host.debugger_actions.len == 1 && host.debugger_actions[0].kind == .via_modal
	assert host.debugger_actions[0].reveal_target == ?task.RevealTarget(.center)
}

fn test_filter_cancellation_and_expired_workspace_release_owned_predicate_captures() {
	mut host := MockHost{}
	calls := arc.new_atomic(0); drops := arc.new_atomic(0)
	capture := arc.new('filter'.to_owned()); weak := capture.downgrade()
	mut work := spawn_tasks_filtered(CountingPredicate{calls: calls.clone(), drops: drops.clone(), capture: capture}, none, host.workspace.downgrade())
	work.drop(); assert drops.load() == 1 && weak.upgrade() == none && calls.load() == 0
	mut expired := spawn_tasks_filtered(NamedFilter{kind: .tag, value: 'tag'.to_owned()}, none, host.workspace.downgrade())
	host.workspace.drop()
	expired.poll(mut host) or { assert err.msg() == 'workspace was released'; return }
	assert false
}

struct QueryCapture implements Drop, modal.NativeRelease {
mut:
	tree arc.Arc[modal.NativeHandle]
	content arc.Arc[string]
	count arc.Atomic[int]
}
fn (mut capture QueryCapture) release(_ u64) { capture.count.add(1) }
fn (mut capture QueryCapture) drop() { capture.tree.drop(); capture.content.drop(); capture.count.drop() }
struct MockEditor {
mut:
	content string
	object_matches []QueryMatch
	array_matches []QueryMatch
	objects bool
	queries []QueryKind
	parse_fails bool
	parse_empty bool
	transactions int
	edits []TextEdit
	cursor int
	point Point
	order []string
	releases arc.Atomic[int] = arc.new_atomic(0)
}
fn (mut editor MockEditor) text() string { return editor.content.clone() }
fn (mut editor MockEditor) parse_json(_ &string) !JsonParse { if editor.parse_fails { return error('language setup failed') }; if editor.parse_empty { return JsonParse{} }; return JsonParse{trees: [handle(60)]} }
fn (mut editor MockEditor) begin_json_query(tree arc.Arc[modal.NativeHandle], content arc.Arc[string], kind QueryKind) arc.Arc[modal.NativeHandle] {
	editor.objects = kind == .last_object; editor.queries << kind
	assert *content.get() == editor.content
	return modal.native_handle(61, QueryCapture{tree: tree, content: content, count: editor.releases.clone()})
}
fn (mut editor MockEditor) next_json_match(_ u64) ?QueryMatch {
	if editor.objects { if editor.object_matches.len == 0 { return none }; return editor.object_matches.pop_left() }
	if editor.array_matches.len == 0 { return none }; return editor.array_matches.pop_left()
}
fn (mut editor MockEditor) transact_task_edit(command EditCommand) { editor.transactions++; mut work := command; work.apply(mut editor) }
fn (mut editor MockEditor) edit(edits []TextEdit) {
	editor.order << 'edit'
	for edit in edits { editor.content = editor.content[..edit.start] + edit.text + editor.content[edit.end..] }
	editor.edits = edits
}
fn (mut editor MockEditor) offset_to_point(offset int) Point { editor.order << 'snapshot'; editor.cursor = offset; return Point{column: u32(offset)} }
fn (mut editor MockEditor) go_to_singleton_buffer_point(point Point) { editor.order << 'go'; editor.point = point }

fn test_json_insert_uses_last_object_capture_and_moves_cursor_inside_transaction() {
	mut editor := MockEditor{content: '[{},{}]'.to_owned(), object_matches: [QueryMatch{first_capture_end: 3}, QueryMatch{}, QueryMatch{first_capture_end: 6}]}
	insert_task_json_into_editor('  {"label":"new"}'.to_owned(), mut editor) or { panic(err) }
	assert editor.content == '[{},{}' + ',\n  {"label":"new"}]'
	assert editor.cursor == 10 && editor.point.column == 10
	assert editor.order == ['edit', 'snapshot', 'go'] && editor.transactions == 1
	assert editor.queries == [.last_object] && editor.releases.load() == 1
	assert editor.edits[0].start == 6 && editor.edits[0].end == 6
}

fn test_json_insert_empty_array_and_missing_array_preserve_source_cursor_offsets() {
	mut empty := MockEditor{content: '[]'.to_owned(), array_matches: [QueryMatch{first_capture_end: 2}]}
	insert_task_json_into_editor('  {}'.to_owned(), mut empty) or { panic(err) }
	assert empty.content == '[\n  {}\n]' && empty.cursor == 4
	assert empty.queries == [.last_object, .array] && empty.releases.load() == 2
	mut absent := MockEditor{content: '// keep\n'.to_owned()}
	insert_task_json_into_editor('  {}'.to_owned(), mut absent) or { panic(err) }
	assert absent.content == '[\n  {}\n]// keep\n' && absent.cursor == 4
}

fn test_json_empty_capture_still_transacts_with_no_edits_and_zero_cursor() {
	mut editor := MockEditor{content: '[]'.to_owned(), array_matches: [QueryMatch{}, QueryMatch{first_capture_end: 2}]}
	insert_task_json_into_editor('{}'.to_owned(), mut editor) or { panic(err) }
	assert editor.content == '[]' && editor.edits.len == 0 && editor.cursor == 0
	assert editor.transactions == 1 && editor.array_matches.len == 1
}

fn test_json_parser_failures_propagate_without_editing() {
	mut failed := MockEditor{parse_fails: true}
	insert_task_json_into_editor('{}', mut failed) or { assert err.msg() == 'language setup failed' }
	assert failed.transactions == 0
	mut empty := MockEditor{parse_empty: true}
	insert_task_json_into_editor('{}', mut empty) or { assert err.msg() == 'could not parse tasks file' }
	assert empty.transactions == 0
}
