// SPDX-License-Identifier: GPL-3.0-or-later
module main

import modules.git.worktreepicker as wp

struct Harness {
mut:
	environment     wp.Environment
	requests        map[u64]wp.Request
	actions         []wp.Action
	next            u64
	released        []u64
	cancelled       []u64
	entities        []u64
	subscriptions   []u64
	host_releases   int
	fuzzy           []wp.FuzzyMatch
	fuzzy_ready     bool = true
	list_ready      bool = true
	list_failure    bool
	default_failure bool
	remove_failure  string
	force_failure   string
	prompt_answer   int
	available       bool = true
	log             []string
	project_created bool
	window_created  bool
	discovered      []wp.DeltaCheckout
	refreshed       []wp.GitWorktree
	binary          wp.Text
	head            string = 'ref: refs/heads/main\n'
	source_ready    bool   = true
}

__global wp_harness = Harness{}
__global wp_window_roots = []wp.WeakEntity{}

fn query(_ u64, q &wp.Query) wp.QueryReply {
	match q.kind {
		.initial, .environment {
			return wp.QueryReply{ environment: wp_harness.environment.clone() }
		}
		.identity_path { return wp.QueryReply{ text: wp.text(q.path.trim_string_right('/.git')) } }
		.worktree_name {
			return wp.QueryReply{ text: wp.text(q.worktree.path.all_after_last('/')) }
		}
		.compact_path { return wp.QueryReply{ text: wp.text(q.path.clone()) } }
		.delta_short_name { return wp.QueryReply{ text: wp.Text{} } }
		.focus { return wp.QueryReply{ id: 33 } }
		.switch_paths {
			mut paths := [q.path.clone()]
			paths << q.paths.clone()
			return wp.QueryReply{ paths: paths }
		}
		.workspace_for_paths {
			for w in wp_harness.environment.workspaces {
				if w.root_paths == q.paths && w.host == q.other_path {
					return wp.QueryReply{ id: w.id }
				}
			}
			return wp.QueryReply{}
		}
		.subscribe {
			wp_harness.next++
			return wp.QueryReply{ resource_ids: [wp_harness.next] }
		}
		.create_targets {
			mut targets := [wp.Branch{}]
			if !q.multiple && q.branch.present && q.current_branch.value != q.branch.value.branch_name {
				targets << q.branch.clone()
			}
			return wp.QueryReply{ targets: targets }
		}
		.branch_label {
			return wp.QueryReply{
				text: wp.text(if q.branch.present {
					q.branch.value.display_name()
				} else if q.multiple {
					'current branches'
				} else if q.current_branch.present {
					q.current_branch.value.clone()
				} else {
					'HEAD'
				})
			}
		}
	}
}

fn start(_ u64, r &wp.Request) !u64 {
	wp_harness.next++
	wp_harness.requests[wp_harness.next] = r.clone()
	return wp_harness.next
}

fn poll(_ u64, id u64) wp.Reply {
	if id !in wp_harness.requests { panic('unknown task ${id}') }
	r := wp_harness.requests[id].clone()
	match r.operation {
		.worktrees {
			return wp.Reply{
				ready:     wp_harness.list_ready
				failed:    wp_harness.list_failure
				error:     if wp_harness.list_failure {
					'git failure'
				} else {
					''
				}
				worktrees: if wp_harness.refreshed.len > 0 {
					wp_harness.refreshed.clone()
				} else {
					[main_worktree(), feature_worktree()]
				}
			}
		}
		.default_branch {
			return wp.Reply{ ready: true, failed: wp_harness.default_failure, text: wp.text('origin/main') }
		}
		.fuzzy {
			return wp.Reply{ ready: wp_harness.fuzzy_ready, matches: wp_harness.fuzzy.clone() }
		}
		.remove_worktree {
			message := if r.force {
				wp_harness.force_failure.clone()
			} else {
				wp_harness.remove_failure.clone()
			}
			return wp.Reply{ ready: true, failed: message.len > 0, error: message }
		}
		.warning_prompt { return wp.Reply{ ready: true, index: wp_harness.prompt_answer } }
		.canonicalize {
			return wp.Reply{
				ready: true
				text:  wp.text(if wp_harness.available {
					r.path.clone()
				} else {
					'/elsewhere'
				})
			}
		}
		.is_dir { return wp.Reply{ ready: true, boolean: wp_harness.available } }
		.is_file { return wp.Reply{ ready: true, boolean: true } }
		.load_file { return wp.Reply{ ready: true, text: wp.text(wp_harness.head.clone()) } }
		.git_binary { return wp.Reply{ ready: true, text: wp_harness.binary.clone() } }
		.discover_checkouts {
			return wp.Reply{ ready: true, checkouts: wp_harness.discovered.clone() }
		}
		.git_command {
			if '--is-inside-work-tree' in r.arguments {
				return wp.Reply{ ready: wp_harness.source_ready, text: wp.text('true\n\n.git\n') }
			}
			if '--absolute-git-dir' in r.arguments {
				return wp.Reply{ ready: true, text: wp.text(r.path + '/.git\n') }
			}
			if 'config' in r.arguments { return wp.Reply{ ready: true, text: wp.text('\x00') } }
			return wp.Reply{ ready: true, text: wp.text('refs/heads/current\r\n') }
		}
		.open_local { return wp.Reply{ ready: true, entity_id: 600 } }
		.remove_workspace { return wp.Reply{ ready: true, boolean: true } }
		.connect_remote { return wp.Reply{ ready: true, entity_id: 51 } }
		.remote_position {
			return wp.Reply{
				ready:    true
				position: wp.WindowPosition{
					display:         7
					bounds:          [
						f32(1),
						2,
						100,
						200,
					]
					centered_layout: true
				}
			}
		}
		.open_remote_project { return wp.Reply{ ready: true } }
	}
}

fn action(_ u64, a &wp.Action) { wp_harness.actions << a.clone() }

fn release_task(_ u64, id u64, cancel bool) {
	wp_harness.released << id
	if cancel { wp_harness.cancelled << id }
}

fn release_entity(_ u64, id u64) { wp_harness.entities << id }

fn release_subscription(_ u64, id u64) { wp_harness.subscriptions << id }

fn release_host(_ u64) { wp_harness.host_releases++ }

fn log(_ u64, message &string) { wp_harness.log << message.clone() }

fn project(_ u64, session &wp.Entity) !u64 {
	assert session.id() == 51
	wp_harness.project_created = true
	return 71
}

fn window(_ u64, project &wp.Entity, p &wp.WindowPosition) !u64 {
	assert project.id() == 71 && p.display == 7 && p.centered_layout
	assert p.bounds == [f32(1), 2, 100, 200]
	wp_harness.window_created = true
	return 81
}

fn host() wp.Host {
	return wp.new_host(9, wp.NativeApi{ start: start, poll: poll, query: query, action: action, release_task: release_task, retain_entity: retain_entity, release_entity: release_entity, release_subscription: release_subscription, release: release_host, log: log, create_remote_project: project, open_remote_window: window, multi_workspace: multi_workspace })
}

fn main_worktree() wp.GitWorktree {
	return wp.GitWorktree{ path: '/repo', is_main: true, sha: '0123456789', ref_name: wp.text('refs/heads/main') }
}

fn feature_worktree() wp.GitWorktree {
	return wp.GitWorktree{ path: '/feature', sha: 'abcdef0123', ref_name: wp.text('refs/heads/feature') }
}

fn reset() {
	wp_harness = Harness{ binary: wp.text('/git'), environment: wp.Environment{ workspace_id: 2, project_id: 1, focus_id: 33, multi_workspace: true, group_key: 'group', active_paths: ['/repo'], non_git_paths: ['/notes'], local: false, repository_count: 1, has_repository: true, repository: wp.RepositorySnapshot{ id: 4, scan_id: 1, work_directory: '/repo', common_dir: '/repo/.git', branch: wp.text('main'), ref_name: wp.text('refs/heads/main'), head_sha: '0123456789', remote_default_branch: wp.text('origin/main'), worktrees: [feature_worktree()] } } }
}

fn count_requests(operation wp.Operation) int {
	mut n := 0
	for _, r in wp_harness.requests { if r.operation == operation { n++ } }
	return n
}

fn has_action(kind wp.ActionKind) bool {
	for a in wp_harness.actions { if a.kind == kind { return true } }
	return false
}

fn row(p &wp.WorktreePicker, path string) int {
	return p.worktree_row_index(&path) or { panic('row missing: ${path}') }
}

fn test_picker() {
	reset()
	owner := host()
	project := wp.new_entity(&owner, 1)
	workspace := wp.new_entity(&owner, 2)
	mut picker := wp.new_modal(project, workspace.downgrade(), .bottom, owner.clone()) or { panic(err) }
	picker.poll(0)
	picker.poll(0)
	assert picker.focus_handle() == 33
	assert picker.match_count() == 4
	assert picker.placeholder_text().contains('branch')
	assert picker.editor_position() == 'start'
	assert picker.can_select(0)
	assert !picker.can_select(1)
	main_index := row(&picker, '/repo')
	feature_index := row(&picker, '/feature')
	picker.select(main_index)
	picker.delete_selected(false)
	assert count_requests(.remove_worktree) == 0
	main_ui := picker.render_match(main_index, true) or { panic('ui') }
	assert main_ui.icon == 'check' && main_ui.sha == '0123456'
	picker.select(feature_index)
	picker.hover_delete(feature_index, true)
	picker.handle_modifiers_changed(true)
	feature_ui := picker.render_match(feature_index, false) or { panic('ui') }
	assert feature_ui.buttons.len == 2 && feature_ui.buttons[1].error_color
	assert picker.render().key_context == 'WorktreePicker'
	assert picker.render_footer() != none
	assert picker.searchbar_trailer() == none
	// Branch hit ranks the row before its later filename hit; both highlights survive.
	wp_harness.fuzzy = [wp.FuzzyMatch{ candidate_id: 3, positions: [1, 2] },
		wp.FuzzyMatch{ candidate_id: 2, positions: [0] }]
	picker.search('feat ure') or { panic(err) }
	picker.poll(0)
	rows := picker.rows()
	assert rows[0].kind == .worktree && rows[0].worktree.path == '/feature'
	assert rows[0].positions == [0] && rows[0].branch_positions == [1, 2]
	assert rows.last().name == 'feat-ure' && rows.last().from_branch.present
	picker.select(0)
	picker.event(.head_changed)
	picker.poll(0)
	assert picker.selected_index() == 0
	// A prompt clears in-flight status, rechecks existence, and retries with force.
	wp_harness.remove_failure = 'fatal: contains modified or untracked files; USE --FORCE TO DELETE IT'
	picker.delete_selected(false)
	picker.poll(0)
	assert count_requests(.warning_prompt) == 1
	assert u64(4) !in wp_harness.entities
	picker.poll(0)
	assert count_requests(.remove_worktree) == 2
	picker.poll(0)
	feature_path := '/feature'
	assert picker.worktree_row_index(&feature_path) == none
	assert !has_action(.show_error)
	assert u64(4) in wp_harness.entities
	picker.open_setup_tasks()
	assert has_action(.dismiss) && has_action(.propagate)
}

fn test_refresh_failure_and_cancel() {
	reset()
	wp_harness.list_ready = false
	wp_harness.default_failure = true
	owner := host()
	project := wp.new_entity(&owner, 1)
	workspace := wp.new_entity(&owner, 2)
	mut picker := wp.new(project, workspace.downgrade(), owner.clone()) or { panic(err) }
	assert picker.searchbar_trailer() != none
	wp_harness.list_ready = true
	picker.poll(0)
	picker.poll(0)
	wp_harness.fuzzy = []
	picker.search('new') or { panic(err) }
	picker.poll(0)
	rows := picker.rows()
	assert rows.last().from_branch.present // failed refresh retained snapshot default
	wp_harness.fuzzy_ready = false
	picker.search('stale') or { panic(err) }
	picker.search('latest') or { panic(err) }
	assert wp_harness.cancelled.len > 0
	picker.search('') or { panic(err) }
	wp_harness.remove_failure = 'permission denied'
	picker.select(row(&picker, '/feature'))
	picker.delete_selected(false)
	picker.poll(0)
	assert count_requests(.warning_prompt) == 0 && has_action(.show_error)
}

fn test_helpers_and_lifetimes() {
	first := 'value\n\n'
	second := 'value\r\n'
	path := '/path with space'
	display := 'feature'
	partial := 'contains modified or untracked files'
	complete := 'CONTAINS MODIFIED OR UNTRACKED FILES use --force to delete it'
	assert wp.last_output_field(&first) == 'value\n'
	assert wp.last_output_field(&second) == 'value\r'
	assert wp.remove_worktree_command(&path, true) == 'worktree remove --force /path with space'
	assert !wp.force_delete_prompt_for_worktree_remove_error(&partial, &display).present
	assert wp.force_delete_prompt_for_worktree_remove_error(&complete, &display).present
	assert wp.snapshot_worktrees(&wp.RepositorySnapshot{}) == none
	a := [main_worktree(), feature_worktree()]
	b := [feature_worktree(), main_worktree()]
	assert wp.same_worktrees(&a, &b)
	fallback := wp.Text{}
	anchor := wp.worktree_name_anchor(&a, &fallback)
	assert anchor.owned().value == '/repo'
	owner := host()
	entity := wp.new_entity(&owner, 91)
	copy := entity.clone()
	weak := entity.downgrade()
	assert copy.id() == entity.id()
	assert weak.upgrade() != none
	assert owner.strong_count() >= 2
}

fn test_remote_open() {
	reset()
	base := wp_harness.environment.clone()
	wp_harness.environment = wp.Environment{ ...base, remote_options: wp.text('ssh://host') }
	owner := host()
	project := wp.new_entity(&owner, 1)
	workspace := wp.new_entity(&owner, 2)
	mut picker := wp.new(project, workspace.downgrade(), owner.clone()) or { panic(err) }
	picker.poll(0)
	picker.poll(0)
	// Public helper consumes paths and retains them in the remote continuation.
	// The open-workspace secondary route is exercised through an environment row.
	base2 := wp_harness.environment.clone()
	wp_harness.environment = wp.Environment{ ...base2, workspaces: [wp.WorkspaceSnapshot{ id: 9, project_id: 99, group_key: 'group', root_paths: ['/sibling'], visible_paths: ['/sibling'], labels: ['sibling'], host: wp.text('ssh://host') }] }
	picker.event(.multi_workspace_changed)
	rows := picker.rows()
	mut selected := -1
	for i, e in rows { if e.kind == .open_workspace { selected = i } }
	assert selected >= 0
	picker.select(selected)
	picker.confirm(true)
	for _ in 0 .. 4 { picker.poll(0) }
	assert wp_harness.project_created && wp_harness.window_created && has_action(.finish_connection)
	assert count_requests(.open_remote_project) == 1
}

fn detached_open() wp.DetachedWork {
	reset()
	base := wp_harness.environment.clone()
	wp_harness.environment = wp.Environment{ ...base, remote_options: wp.text('ssh://host'), workspaces: [wp.WorkspaceSnapshot{ id: 9, project_id: 99, group_key: 'group', root_paths: ['/sibling'], visible_paths: ['/sibling'], labels: ['sibling'], host: wp.text('ssh://host') }] }
	owner := host()
	project := wp.new_entity(&owner, 1)
	workspace := wp.new_entity(&owner, 2)
	mut picker := wp.new(project, workspace.downgrade(), owner.clone()) or { panic(err) }
	picker.poll(0)
	picker.poll(0)
	rows := picker.rows()
	mut selection := -1
	for i, e in rows { if e.kind == .open_workspace { selection = i } }
	assert selection >= 0
	picker.select(selection)
	picker.confirm(true)
	work := picker.take_detached()
	// Explicit destruction establishes that the executor cannot rely on either
	// owner. Explicit consumption also makes the teardown assertion deterministic.
	drop_owned(picker)
	drop_owned(workspace)
	return work
}

fn test_detached() {
	mut work := detached_open()
	assert u64(2) in wp_harness.entities
	assert wp_harness.subscriptions.len > 0
	assert !work.is_finished()
	for _ in 0 .. 4 { work.poll() }
	assert work.is_finished() && wp_harness.project_created && wp_harness.window_created
	assert count_requests(.open_remote_project) == 1
	assert 51 in wp_harness.entities && 71 in wp_harness.entities && 81 in wp_harness.entities
}

fn test_group_discovery() {
	reset()
	base := wp_harness.environment.clone()
	wp_harness.environment = wp.Environment{ ...base, local: true }
	wp_harness.head = 'ref: refs/heads/.invalid\n'
	for index in 0 .. 20 {
		wp_harness.discovered << wp.DeltaCheckout{ path: '/delta${index}', checkout_path: wp.text('/checkout${index}'), repository_dir: '/delta${index}', is_delta_clone: true }
	}
	owner := host()
	project_owner := wp.new_entity(&owner, 1)
	workspace := wp.new_entity(&owner, 2)
	mut picker := wp.new(project_owner, workspace.downgrade(), owner.clone()) or { panic(err) }
	picker.poll(0)
	assert count_requests(.is_file) == 16
	picker.poll(0)
	assert count_requests(.is_file) == 16
	// Completion of the first wave itself must launch all four next jobs;
	// no unrelated timer tick is needed to restart a stalled pending queue.
	picker.poll(0)
	assert count_requests(.is_file) == 20
	for _ in 0 .. 10 { picker.poll(600) }
	assert count_requests(.is_file) == 20
	rows := picker.rows()
	mut closed := 0
	for entry in rows {
		if entry.kind == .closed_checkout {
			closed++
			assert entry.checkout.branch.value == 'current'
		}
	}
	assert closed == 20
	// Revalidate the canonical path immediately before opening a previously
	// discovered checkout; stale entries must produce the switch error toast.
	mut selected := -1
	for i, entry in rows {
		if entry.kind == .closed_checkout {
			selected = i
			break
		}
	}
	assert selected >= 0
	wp_harness.available = false
	picker.select(selected)
	picker.confirm(true)
	picker.poll(700)
	assert has_action(.show_error) && count_requests(.open_local) == 0
}

fn test_late_source_checkout() {
	reset()
	base := wp_harness.environment.clone()
	clone := wp.GitWorktree{ path: '/clone', is_main: true }
	wp_harness.refreshed = [clone.clone()]
	wp_harness.environment = wp.Environment{
		...base
		local:              true
		active_paths:       ['/clone']
		repository:         wp.RepositorySnapshot{ id: 4, scan_id: 1, work_directory: '/clone', common_dir: '/clone.git', branch: wp.text('main') }
		delta_clones:       [wp.DeltaCheckout{ path: '/clone.git' }]
		source_common_dirs: {
			'/clone.git': '/repo/.git'
		}
	}
	wp_harness.source_ready = false
	owner := host()
	project_owner := wp.new_entity(&owner, 1)
	workspace := wp.new_entity(&owner, 2)
	mut picker := wp.new(project_owner, workspace.downgrade(), owner.clone()) or { panic(err) }
	for _ in 0 .. 3 { picker.poll(0) }
	picker.poll(500)
	for entry in picker.rows() {
		assert entry.kind != .closed_checkout
	}
	wp_harness.source_ready = true
	for _ in 0 .. 8 { picker.poll(600) }
	mut found := false
	for entry in picker.rows() {
		if entry.kind == .closed_checkout && entry.checkout.is_source {
			found = true
			assert entry.checkout.path == '/repo' && entry.checkout.name == 'main worktree'
		}
	}
	assert found
}

fn main() {
	test_picker()
	test_refresh_failure_and_cancel()
	test_helpers_and_lifetimes()
	test_remote_open()
	test_detached()
	test_local_open_without_source()
	test_group_discovery()
	test_late_source_checkout()
	println('worktreepicker: behavior, deletion retries, fuzzy ordering, refresh retention, remote opening and ownership checks passed')
}

fn retain_entity(_ u64, id u64) !u64 { return id }

fn multi_workspace(_ u64, _ u64) ?wp.WeakEntity {
	if wp_window_roots.len == 0 { return none }
	return wp_window_roots[0].clone()
}

fn test_local_open_without_source() {
	reset()
	base := wp_harness.environment.clone()
	wp_harness.environment = wp.Environment{ ...base, local: true }
	wp_harness.discovered = [wp.DeltaCheckout{ path: '/delta', checkout_path: wp.text('/checkout'), repository_dir: '/delta', is_delta_clone: true }]
	owner := host()
	project_owner := wp.new_entity(&owner, 1)
	workspace := wp.new_entity(&owner, 2)
	multi := wp.new_entity(&owner, 300)
	wp_window_roots << multi.downgrade()
	mut picker := wp.new(project_owner, workspace.downgrade(), owner.clone()) or { panic(err) }
	for _ in 0 .. 3 { picker.poll(0) }
	rows := picker.rows()
	mut selected := -1
	for index, entry in rows { if entry.kind == .closed_checkout { selected = index } }
	assert selected >= 0
	picker.select(selected)
	picker.confirm(false)
	mut work := picker.take_detached()
	drop_owned(picker)
	drop_owned(workspace)
	assert u64(2) in wp_harness.entities
	assert u64(300) !in wp_harness.entities
	for _ in 0 .. 3 { work.poll() }
	assert work.is_finished()
	assert count_requests(.open_local) == 1
	for _, request in wp_harness.requests {
		if request.operation == .open_local {
			assert request.entity_id == 300 && request.workspace_id == 0
			assert request.open_mode == .add && request.paths == ['/checkout', '/notes']
		}
	}
	mut activated := false
	for effect in wp_harness.actions {
		if effect.kind == .activate_workspace {
			assert effect.entity_id == 300 && effect.workspace_id == 600
			activated = true
		}
		if effect.kind == .set_creation {
			assert effect.active
		}
	}
	assert activated && u64(600) in wp_harness.entities
	drop_owned(multi)
	assert wp_window_roots[0].upgrade() == none
	wp_window_roots.clear()
}
