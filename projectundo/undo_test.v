module projectundo

import sync.arc

struct TestRelease implements Drop {}

fn (mut _ TestRelease) release(_ u64) {}

fn (mut _ TestRelease) drop() {}

fn make_handle(id u64) arc.Arc[NativeHandle] { return native_handle(id, TestRelease{}) }

fn make_path(name string) arc.Arc[ProjectPath] { return project_path(1, name) }

fn key(project_path &ProjectPath) string {
	return '${project_path.worktree_id}:${project_path.path}'
}

struct TestHost {
mut:
	project_owner            arc.Arc[NativeHandle] = make_handle(10)
	worktree_owner           arc.Arc[NativeHandle] = make_handle(11)
	sender_owner             arc.Arc[NativeHandle] = make_handle(12)
	receiver_owner           arc.Arc[NativeHandle] = make_handle(13)
	entries                  map[string]Entry
	id_paths                 map[u64]string
	trash_paths              map[u64]string
	next_id                  u64    = 20
	next_trash               u64    = 100
	worktree_exists          bool   = true
	native_root              string = '/root'
	style                    PathStyle
	display_names            map[string]string
	dirty                    []arc.Arc[ProjectPath]
	open_panes               []Pane
	queue                    []UndoMessage
	workers                  []Inner
	capacity                 int
	cloned_senders           int
	full_queue               bool
	calls                    []string
	prompts                  []Prompt
	prompt_names             [][]string
	dirty_counts             []int
	answers                  []int
	save_answer              bool = true
	saved_items              []u64
	notify_count             int
	notifications            []Notification
	failure                  string
	collision                bool
	missing_task             bool
	normalize_fails          bool
	check_workspace          ?arc.Weak[NativeHandle]
	check_panel              ?arc.Weak[NativeHandle]
	expected_workspace_count u64
	expected_panel_count     u64
	check_unselected         ?arc.Weak[NativeHandle]
}

fn (mut h TestHost) add(name string, is_directory bool) u64 {
	id := h.next_id
	h.next_id++
	h.entries['1:${name}'] = Entry{ id: id, is_directory: is_directory }
	h.id_paths[id] = name
	return id
}

fn (mut h TestHost) open_channel(capacity int) Channel {
	h.capacity = capacity
	return Channel{ sender: h.sender_owner.clone(), receiver: h.receiver_owner.clone() }
}

fn (mut h TestHost) clone_sender(_ u64) arc.Arc[NativeHandle] {
	h.cloned_senders++
	return h.sender_owner.clone()
}

fn (mut h TestHost) try_send(_ u64, message UndoMessage) ! {
	if h.full_queue {
		drop_owned(message)
		return error('channel full')
	}
	h.queue << message
}

fn (mut h TestHost) receive(_ u64) ?UndoMessage {
	if h.queue.len == 0 { return none }
	return h.queue.pop_left()
}

fn (mut h TestHost) spawn_worker(worker Inner) { h.workers << worker }

fn (mut h TestHost) notify_panel(_ u64) { h.notify_count++ }

fn (mut h TestHost) project(_ u64) arc.Arc[NativeHandle] { return h.project_owner.clone() }

fn (mut h TestHost) path_style(_ u64) PathStyle { return h.style }

fn (mut h TestHost) short_full_path(_ u64, p &ProjectPath) ?string {
	if p.path in h.display_names { return h.display_names[p.path].clone() }
	return none
}

fn (mut h TestHost) entry_for_path(_ u64, p &ProjectPath) ?Entry {
	k := key(p)
	if k in h.entries { return h.entries[k] }
	return none
}

fn (mut h TestHost) worktree(_ u64, id u64) ?arc.Arc[NativeHandle] {
	if !h.worktree_exists || id != 1 { return none }
	return h.worktree_owner.clone()
}

fn (mut h TestHost) worktree_entry(_ u64, p &string) ?Entry {
	k := '1:${*p}'
	if k in h.entries { return h.entries[k] }
	return none
}

fn (mut h TestHost) has_child_entries(_ u64, p &string) bool {
	prefix := '1:${*p}/'
	for k, _ in h.entries { if k.starts_with(prefix) { return true } }
	return false
}

fn (mut h TestHost) worktree_absolute_path(_ u64) string { return h.native_root.clone() }

fn (mut h TestHost) rename_entry(_ u64, id u64, to arc.Arc[ProjectPath]) !CreatedEntry {
	defer { drop_owned(to) }
	if h.failure != '' {
		return NativeFailure{
			message: h.failure.clone()
			causes:  if h.collision {
				[ErrorCause.rpc_already_exists]
			} else {
				[ErrorCause.other]
			}
		}
	}
	old := h.id_paths[id].clone()
	k := key(to.get())
	if k in h.entries {
		return NativeFailure{ message: 'exists', causes: [ErrorCause.io_already_exists] }
	}
	previous := h.entries['1:${old}']
	h.entries.delete('1:${old}')
	h.entries[k] = previous
	h.id_paths[id] = to.get().path.clone()
	h.calls << 'rename:${old}->${to.get().path}'
	return CreatedEntry{ id: id }
}

fn (mut h TestHost) create_entry(_ u64, p arc.Arc[ProjectPath], is_directory bool) !CreatedEntry {
	defer { drop_owned(p) }
	if h.failure != '' { return error(h.failure.clone()) }
	h.calls << 'mkdir:${p.get().path}'
	return CreatedEntry{ id: h.add(p.get().path.clone(), is_directory) }
}

fn (mut h TestHost) delete_entry(_ u64, id u64) !bool {
	if h.missing_task { return false }
	if h.failure != '' { return error(h.failure.clone()) }
	name := h.id_paths[id].clone()
	h.entries.delete('1:${name}')
	h.id_paths.delete(id)
	h.calls << 'rmdir:${name}'
	return true
}

fn (mut h TestHost) trash_entry(_ u64, id u64) !TrashOutcome {
	if h.missing_task { return TrashOutcome{} }
	if h.failure != '' { return error(h.failure.clone()) }
	name := h.id_paths[id].clone()
	h.entries.delete('1:${name}')
	h.id_paths.delete(id)
	trash := h.next_trash
	h.next_trash++
	h.trash_paths[trash] = name.clone()
	h.calls << 'trash:${name}'
	return TrashOutcome{ value: trash }
}

fn (mut h TestHost) restore_entry(_ u64, worktree_id u64, trash_id u64) !arc.Arc[ProjectPath] {
	if h.failure != '' {
		return NativeFailure{ message: h.failure.clone(), restore_collision: h.collision }
	}
	if trash_id !in h.trash_paths { return error('missing trash') }
	name := h.trash_paths[trash_id].clone()
	if '1:${name}' in h.entries {
		return NativeFailure{ message: 'collision', restore_collision: true }
	}
	h.trash_paths.delete(trash_id)
	h.add(name.clone(), false)
	h.calls << 'restore:${name}'
	return project_path(worktree_id, name)
}

fn (mut h TestHost) original_path_for_trash_id(_ u64, id u64) ?string {
	if id in h.trash_paths { return '${h.native_root}/${h.trash_paths[id]}' }
	return none
}

fn (mut _ TestHost) native_file_name(p &string) ?string {
	if p.len == 0 || p.ends_with('/') { return none }
	return p.all_after_last('/')
}

fn (mut _ TestHost) native_path_display(p &string) string { return p.clone() }

fn (mut _ TestHost) strip_prefix(p &string, prefix &string) ?string {
	full := '${*prefix}/'
	if p.starts_with(full) { return (*p)[full.len..].clone() }
	return none
}

fn (mut h TestHost) normalize_relative(p &string, _ PathStyle) ?string {
	if h.normalize_fails { return none }
	return p.clone()
}

fn clone_panes(panes &[]Pane) []Pane {
	mut result := []Pane{}
	for pane in *panes {
		mut items := []OpenItem{}
		for item in pane.items {
			mut paths := []arc.Arc[ProjectPath]{}
			for p in item.paths { paths << p.clone() }
			items << OpenItem{ owner: item.owner.clone(), dirty: item.dirty, paths: paths }
		}
		result << Pane{ owner: pane.owner.clone(), items: items }
	}
	return result
}

fn (mut h TestHost) panes(_ u64) []Pane { return clone_panes(&h.open_panes) }

fn (mut h TestHost) dirty_buffers(_ u64) []arc.Arc[ProjectPath] {
	mut out := []arc.Arc[ProjectPath]{}
	for p in h.dirty { out << p.clone() }
	return out
}

fn (mut h TestHost) prepare_save(_ u64) !SaveContext {
	return SaveContext{ window: make_handle(700), project: h.project_owner.clone() }
}

fn (mut h TestHost) save_item(context SaveContext, pane arc.Arc[NativeHandle], item arc.Arc[NativeHandle], intent string) !bool {
	defer {
		drop_owned(context)
		drop_owned(pane)
		drop_owned(item)
	}
	h.check_wait_owners()
	assert intent == 'close'
	h.saved_items << item.get().id
	return h.save_answer
}

fn (mut h TestHost) build_removal_prompt(names &[]string, dirty_buffers int) RemovalPrompt {
	h.prompt_names << names.clone()
	h.dirty_counts << dirty_buffers
	return RemovalPrompt{ message: 'Move to trash?', detail: 'detail', confirmation_label: 'Trash' }
}

fn (mut h TestHost) create_prompt(_ u64, prompt Prompt) !arc.Arc[NativeHandle] {
	h.prompts << prompt
	return make_handle(701)
}

fn (mut h TestHost) await_prompt(task arc.Arc[NativeHandle]) !int {
	defer { drop_owned(task) }
	h.check_wait_owners()
	if h.answers.len > 0 { return h.answers.pop_left() }
	return 0
}

fn (mut h TestHost) show_notification(_ u64, notification Notification) {
	h.notifications << notification
}

fn make_inner(workspace &arc.Arc[NativeHandle], panel &arc.Arc[NativeHandle], limit int) Inner {
	return new_inner_with_limit(workspace.downgrade(), panel.downgrade(), limit, make_handle(90))
}

fn test_inverse_changes_and_dependency_order() {
	change := batched_change([dir_created_change(make_path('src')),
		created_change(make_path('src/main.rs'))])
	operation := change.to_inverse()
	assert operation.kind == .batch && operation.child_count() == 2
	first := operation.child(0)
	last := operation.child(1)
	assert first.kind == .trash && first.path(0).get().path == 'src/main.rs'
	assert last.kind == .remove_dir && last.path(0).get().path == 'src'
	rename := renamed_change(make_path('old'), make_path('new')).to_inverse()
	assert rename.path(0).get().path == 'new' && rename.path(1).get().path == 'old'
	assert trashed_change(2, 3).to_inverse().trash_id == 3
	assert restored_change(make_path('f')).to_inverse().kind == .trash
	assert dir_removed_change(make_path('f')).to_inverse().kind == .create_dir
}

fn test_trash_paths_retain_only_recursive_trash_targets() {
	operation := batch_operation([trash_operation(make_path('a')), batch_operation([
		rename_operation(make_path('b'), make_path('c')),
		trash_operation(make_path('d')),
	]), create_dir_operation(make_path('e'))])
	mut collected := []arc.Arc[ProjectPath]{}
	operation.trash_paths(mut collected)
	assert collected.len == 2 && collected[0].get().path == 'a' && collected[1].get().path == 'd'
}

fn test_missing_parents_scan_deepest_to_shallowest() {
	mut h := TestHost{}
	h.add('a/b', true)
	owner := make_handle(11)
	p := 'a/b/c/file'
	result := missing_parent_dirs(&owner, 1, &p, mut h)
	assert result.len == 2 && result[0].get().path == 'a/b/c' && result[1].get().path == 'a'
	root := 'file'
	assert missing_parent_dirs(&owner, 1, &root, mut h).len == 0
}

fn test_record_groups_limits_and_discards_redo() {
	workspace := make_handle(1)
	panel := make_handle(2)
	mut inner := make_inner(&workspace, &panel, 2)
	inner.record([]Change{})
	assert inner.history_length() == 0
	inner.record([created_change(make_path('a')), created_change(make_path('b'))])
	assert inner.history_entry(0).kind == .batched
	inner.record([created_change(make_path('c'))])
	inner.record([created_change(make_path('d'))])
	assert inner.history_length() == 2 && inner.cursor_position() == 2 && inner.history_entry(0).path(0).get().path == 'c'
	inner.cursor = 1
	inner.record([created_change(make_path('e'))])
	assert inner.history_length() == 2 && inner.history_entry(1).path(0).get().path == 'e' && !inner.can_redo()
}

fn test_zero_limit_retains_source_cursor_quirk() {
	workspace := make_handle(1)
	panel := make_handle(2)
	mut inner := make_inner(&workspace, &panel, 0)
	inner.record([created_change(make_path('a'))])
	assert inner.history_length() == 1 && inner.cursor_position() == 0
	inner.record([created_change(make_path('b'))])
	assert inner.history_length() == 1 && inner.history_entry(0).path(0).get().path == 'b'
}

fn test_undo_redo_round_trip_and_cancel_restore_history() {
	workspace := make_handle(1)
	panel := make_handle(2)
	mut inner := make_inner(&workspace, &panel, 10)
	mut h := TestHost{}
	h.add('a', false)
	inner.record([created_change(make_path('a'))])
	inner.undo(mut h) or { panic(err) }
	assert inner.cursor_position() == 0 && inner.history_entry(0).kind == .trashed && '1:a' !in h.entries
	inner.redo(mut h) or { panic(err) }
	assert inner.cursor_position() == 1 && inner.history_entry(0).kind == .restored && '1:a' in h.entries
	h.answers << 1
	inner.undo(mut h) or { panic(err) }
	assert inner.cursor_position() == 1 && inner.history_entry(0).kind == .restored
	inner.cursor = 0
	h.answers << 1
	inner.redo(mut h) or { panic(err) }
	assert inner.cursor_position() == 0 && inner.history_entry(0).kind == .restored
}

fn test_undo_redo_failures_remove_unusable_entry() {
	workspace := make_handle(1)
	panel := make_handle(2)
	mut inner := make_inner(&workspace, &panel, 10)
	mut h := TestHost{}
	inner.record([created_change(make_path('gone'))])
	inner.undo(mut h) or { assert err.msg() == 'Failed to trash `gone`. It no longer exists.' }
	assert inner.history_length() == 0 && inner.cursor_position() == 0
	inner.record([created_change(make_path('gone'))])
	inner.cursor = 0
	inner.redo(mut h) or { assert err.msg().contains('It no longer exists.') }
	assert inner.history_length() == 0 && inner.cursor_position() == 0
	inner.undo(mut h) or { panic(err) }
	inner.redo(mut h) or { panic(err) }
}

fn test_batch_prompts_once_counts_dirty_buffers_and_keeps_order() {
	workspace := make_handle(1)
	panel := make_handle(2)
	inner := make_inner(&workspace, &panel, 10)
	mut h := TestHost{ dirty: [make_path('a'), make_path('other'), make_path('a'), make_path('b')] }
	h.add('a', false)
	h.add('b', false)
	operation := batch_operation([trash_operation(make_path('a')),
		batch_operation([trash_operation(make_path('b'))])])
	result := operation.execute(&inner, mut h) or { panic(err) }
	assert result.value != none && h.prompts.len == 1 && h.dirty_counts == [3] && h.prompt_names[0] == [
		'a',
		'b',
	]
	assert h.calls == ['trash:a', 'trash:b']
	assert h.prompts[0].level == 'info' && h.prompts[0].buttons == ['Trash', 'Cancel']
}

fn test_batch_cancel_and_partial_failure() {
	workspace := make_handle(1)
	panel := make_handle(2)
	inner := make_inner(&workspace, &panel, 10)
	mut h := TestHost{ answers: [1] }
	h.add('a', false)
	canceled := batch_operation([trash_operation(make_path('a'))]).execute(&inner, mut h) or { panic(err) }
	assert canceled.value == none && h.calls.len == 0 && '1:a' in h.entries
	batch_operation([trash_operation(make_path('a')), trash_operation(make_path('missing'))]).execute(&inner, mut h) or { assert err.msg().contains('missing') }
	assert h.calls == ['trash:a'] && '1:a' !in h.entries
}

fn test_directory_operations_are_idempotent_and_avoid_nonempty_removal() {
	workspace := make_handle(1)
	panel := make_handle(2)
	inner := make_inner(&workspace, &panel, 10)
	mut h := TestHost{}
	p := make_path('dir')
	inner.create_dir(p.get(), mut h) or { panic(err) }
	inner.create_dir(p.get(), mut h) or { panic(err) }
	assert h.calls == ['mkdir:dir']
	child_id := h.add('dir/file', false)
	inner.remove_dir(p.get(), mut h) or { panic(err) }
	assert '1:dir' in h.entries
	h.entries.delete('1:dir/file')
	h.id_paths.delete(child_id)
	inner.remove_dir(p.get(), mut h) or { panic(err) }
	assert '1:dir' !in h.entries
	file := make_path('file')
	h.add('file', false)
	inner.remove_dir(file.get(), mut h) or { panic(err) }
	assert '1:file' in h.entries
	missing := make_path('missing')
	inner.remove_dir(missing.get(), mut h) or { panic(err) }
}

fn test_rename_labels_and_already_exists_error_chain() {
	workspace := make_handle(1)
	panel := make_handle(2)
	inner := make_inner(&workspace, &panel, 10)
	mut h := TestHost{}
	from := make_path('a')
	to := make_path('b')
	h.add('a', false)
	h.add('b', false)
	inner.rename(from.get(), to.get(), mut h) or { assert err.msg() == 'Failed to rename `a` to `b`. A file or folder already exists there.' }
	missing := make_path('dir/missing')
	inner.rename(missing.get(), to.get(), mut h) or { assert err.msg() == 'Failed to move `dir/missing`. It no longer exists.' }
	h.failure = 'rpc failure'
	h.collision = true
	target := make_path('other/new')
	inner.rename(from.get(), target.get(), mut h) or { assert err.msg().starts_with('Failed to move') }
	assert already_exists_error(&NativeFailure{ causes: [ErrorCause.other, .rpc_already_exists] })
	assert !already_exists_error(&NativeFailure{ causes: [ErrorCause.other] })
}

fn test_restore_names_and_collision_errors() {
	workspace := make_handle(1)
	panel := make_handle(2)
	inner := make_inner(&workspace, &panel, 10)
	mut h := TestHost{
		trash_paths:   {
			u64(1): 'dir/file'
		}
		failure:       'native'
		collision:     true
		display_names: {
			'dir/file': 'project/dir/file'
		}
	}
	inner.restore(1, 1, mut h) or { assert err.msg() == 'Failed to restore `project/dir/file`. Something already exists at its original location.' }
	h.normalize_fails = true
	h.collision = false
	inner.restore(1, 1, mut h) or { assert err.msg() == 'Failed to restore `file`. It may have been permanently deleted.' }
	inner.restore(1, 999, mut h) or { assert err.msg() == 'Failed to restore `item`. It may have been permanently deleted.' }
}

fn test_single_dirty_item_uses_first_pane_save_close() {
	workspace := make_handle(1)
	panel := make_handle(2)
	inner := make_inner(&workspace, &panel, 10)
	mut h := TestHost{
		open_panes:  [
			Pane{
				owner: make_handle(100)
				items: [
					OpenItem{ owner: make_handle(200), dirty: false, paths: [make_path('a')] },
					OpenItem{
						owner: make_handle(201)
						dirty: true
						paths: [
							make_path('other'),
							make_path('a'),
						]
					},
				]
			},
			Pane{ owner: make_handle(101), items: [OpenItem{ owner: make_handle(202), dirty: true, paths: [make_path('a')] }] },
		]
		save_answer: false
	}
	p := make_path('a')
	name := 'a'
	assert !inner.confirm_trash(p.get(), &name, mut h) or { panic(err) }
	assert h.saved_items == [u64(201)] && h.prompts.len == 0
}

fn test_display_fallback_and_trash_task_failures() {
	workspace := make_handle(1)
	panel := make_handle(2)
	inner := make_inner(&workspace, &panel, 10)
	mut h := TestHost{ style: .windows }
	p := make_path('dir/file')
	project := make_handle(10)
	assert project_path_display(&project, p.get(), .windows, mut h) == 'dir\\file'
	h.add('dir/file', false)
	h.missing_task = true
	inner.trash_without_confirmation(p.get(), mut h) or { assert err.msg() == 'Failed to trash `dir\\file`.' }
	h.missing_task = false
	h.failure = 'backend'
	inner.trash_without_confirmation(p.get(), mut h) or { assert err.msg() == 'Failed to trash `dir\\file`.: backend' }
}

fn test_manager_queue_collaboration_and_native_sender_clone() {
	workspace := make_handle(1)
	panel := make_handle(2)
	mut h := TestHost{}
	mut manager := new_manager(workspace.downgrade(), panel.downgrade(), false, mut h)
	assert h.capacity == 1024 && h.workers.len == 1 && !manager.can_undo() && !manager.can_redo()
	manager.record([created_change(make_path('a'))], mut h) or { panic(err) }
	manager.undo(mut h) or { panic(err) }
	manager.redo(mut h) or { panic(err) }
	assert h.queue.len == 3 && h.queue[0].kind == .changed && h.queue[1].kind == .undo && h.queue[2].kind == .redo
	_ = manager.clone(mut h)
	assert h.cloned_senders == 1
	h.full_queue = true
	manager.undo(mut h) or { assert err.msg() == 'Undo and redo task can not keep up: channel full' }
	mut collab := new_manager(workspace.downgrade(), panel.downgrade(), true, mut h)
	collab.record([created_change(make_path('ignored'))], mut h) or { panic(err) }
	assert h.queue.len == 3
}

fn test_worker_updates_flags_notifications_and_releases_captures() {
	workspace := make_handle(1)
	panel := make_handle(2)
	mut h := TestHost{}
	mut manager := new_manager(workspace.downgrade(), panel.downgrade(), false, mut h)
	manager.record([created_change(make_path('missing'))], mut h) or { panic(err) }
	manager.undo(mut h) or { panic(err) }
	worker := h.workers.pop()
	receiver_count := h.receiver_owner.strong_count()
	worker.manage_undo_and_redo(mut h)
	assert h.receiver_owner.strong_count() == receiver_count - 1
	assert !manager.can_undo() && !manager.can_redo() && h.notify_count == 1
	assert h.notifications.len == 1 && h.notifications[0].id == 'project_panel_undo' && h.notifications[0].title == 'Undo Failed'
	assert h.notifications[0].markdown == 'Failed to trash `missing`. It no longer exists.'
}

fn test_weak_workspace_and_panel_lifetimes() {
	mut workspace := make_handle(1)
	mut panel := make_handle(2)
	inner := make_inner(&workspace, &panel, 10)
	mut h := TestHost{}
	workspace.drop()
	p := make_path('a')
	inner.create_dir(p.get(), mut h) or { assert err.msg() == 'Failed to obtain workspace.' }
	show_error('title', inner.workspace.clone(), 'message', mut h)
	assert h.notifications.len == 0
	panel.drop()
	names := ['a']
	inner.trash_prompt(&names, 0, mut h) or { assert err.msg() == 'entity is no longer alive' }
}

fn test_retained_project_path_outlives_change_and_consumed_inverse() {
	original := make_path('a')
	weak := original.downgrade()
	change := created_change(original)
	retained := change.path(0)
	operation := change.to_inverse()
	assert retained.get().path == 'a' && operation.path(0).get().path == 'a'
	mut upgraded := weak.upgrade() or { panic('retained path was dropped') }
	upgraded.drop()
}

fn test_discarded_history_releases_owned_paths() {
	workspace := make_handle(1)
	panel := make_handle(2)
	mut inner := make_inner(&workspace, &panel, 1)
	first := make_path('first')
	first_weak := first.downgrade()
	inner.record([created_change(first)])
	second := make_path('second')
	second_weak := second.downgrade()
	inner.record([created_change(second)])
	assert first_weak.upgrade() == none
	inner.cursor = 0
	inner.record([created_change(make_path('third'))])
	assert second_weak.upgrade() == none
}

fn (mut h TestHost) check_wait_owners() {
	if h.check_workspace != none {
		mut owner := h.check_workspace.upgrade() or { panic('workspace expired') }
		assert owner.strong_count() == h.expected_workspace_count + 1
		owner.drop()
	}
	if h.check_panel != none {
		mut owner := h.check_panel.upgrade() or { panic('panel expired') }
		assert owner.strong_count() == h.expected_panel_count + 1
		owner.drop()
	}
	if h.check_unselected != none {
		mut owner := h.check_unselected.upgrade() or { panic('unselected expired') }
		assert owner.strong_count() == 2
		owner.drop()
	}
}

fn test_prompt_waits_release_transient_workspace_panel_and_snapshot_owners() {
	workspace := make_handle(1)
	panel := make_handle(2)
	inner := make_inner(&workspace, &panel, 10)
	mut h := TestHost{ check_workspace: workspace.downgrade(), check_panel: panel.downgrade(), expected_workspace_count: 1, expected_panel_count: 1 }
	paths := [make_path('a')]
	assert inner.confirm_batch_trash(&paths, mut h) or { panic(err) }
	unselected := make_handle(999)
	h.check_unselected = unselected.downgrade()
	h.open_panes = [
		Pane{ owner: make_handle(100), items: [OpenItem{ owner: make_handle(200), dirty: true, paths: [make_path('a')] }] },
		Pane{ owner: unselected, items: [] },
	]
	p := make_path('a')
	name := 'a'
	assert inner.confirm_trash(p.get(), &name, mut h) or { panic(err) }
	assert h.saved_items == [u64(200)]
}
