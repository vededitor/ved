// vtest vflags: -ownership
module projecttaskstore

import sync.arc

struct FakeContextHost {
mut:
	baseline       map[string]string
	language       map[string]string
	response       TaskContext
	last_json      ?string
	updates        int
	registered     int
	waited         u64
	sent_project   u64
	sent_variables map[string]string
	logged         []string
	basic_fails    bool
}

fn (mut h FakeContextHost) register_task_context_handler(client &arc.Arc[ProtoClient]) {
	h.registered++
}

fn (mut h FakeContextHost) new_inventory() arc.Arc[Inventory] { return arc.new(Inventory{ id: 7 }) }

fn (mut h FakeContextHost) wait_for_remote_buffer(store &arc.Arc[BufferStore], id u64) !arc.Arc[Buffer] {
	h.waited = id
	return store.get().buffers[id].clone()
}

fn (mut h FakeContextHost) runnable_captures(buffer &arc.Arc[Buffer], start Anchor, end Anchor) []Capture {
	return [Capture{'run', 'captured'}, Capture{'_secret', 'hidden'}]
}

fn (mut h FakeContextHost) buffer_environment(environment &arc.Arc[ProjectEnvironment], buffer &arc.Arc[Buffer], worktrees &arc.Arc[WorktreeStore]) ?map[string]string {
	return {
		'PATH': '/bin'
	}
}

fn (mut h FakeContextHost) build_basic_context(captured &map[string]string, fs_available bool, root ?string, location &Location, environment &map[string]string, has_environment bool, worktrees &arc.Arc[WorktreeStore], git &arc.Arc[GitStore], toolchains &arc.Arc[LanguageToolchainStore]) !map[string]string {
	if h.basic_fails { return error('basic failed') }
	return h.baseline.clone()
}

fn (mut h FakeContextHost) build_language_context(captured &map[string]string, fs_available bool, root ?string, location &Location, environment &map[string]string, has_environment bool, toolchains &arc.Arc[LanguageToolchainStore]) !map[string]string {
	assert (*captured)['ZED_FILE'] == 'baseline'
	return h.language.clone()
}

fn (mut h FakeContextHost) request_context(client &arc.Arc[ProtoClient], request TaskContextRequest) !TaskContext {
	h.sent_project = request.project_id
	h.sent_variables = request.task_variables
	return h.response.clone()
}

fn (mut h FakeContextHost) update_file_based_tasks(inventory &arc.Arc[Inventory], kind SettingsLocationKind, path &string, worktree_id u64, json ?string) ! {
	assert inventory.get().id == 7
	h.last_json = json
	h.updates++
}

fn (mut h FakeContextHost) update_file_based_scenarios(inventory &arc.Arc[Inventory], kind SettingsLocationKind, path &string, worktree_id u64, json ?string) ! {
	h.last_json = json
	h.updates++
}

fn (mut h FakeContextHost) log_error(message string) { h.logged << message }

fn worktrees() arc.Arc[WorktreeStore] {
	return arc.new(WorktreeStore{ fs_available: true, worktrees: [Worktree{ id: 1, root_dir: '/root', visible: true, root_entry_exists: true, root_is_dir: true, absolute_root_entry: '/root' }] })
}

fn test_local_merge_precedence_sweep_and_handler_validation() {
	buffer := arc.new(Buffer{ remote_id: 1, worktree_id: u64(1), language_has_provider: true })
	buffers := arc.new(BufferStore{
		buffers: {
			u64(1): buffer.clone()
		}
	})
	mut host := FakeContextHost{
		baseline: {
			'ZED_FILE':       'baseline'
			'ZED_CUSTOM_run': 'baseline_run'
		}
		language: {
			'ZED_FILE': 'language'
		}
	}
	store := local(buffers.downgrade(), worktrees(), arc.new(LanguageToolchainStore{}), arc.new(ProjectEnvironment{}), arc.new(GitStore{}), mut host)
	request := TaskContextRequest{
		location:       ProtoLocation{ buffer_id: 1, start: ProtoAnchor{ offset: 2 }, end: ProtoAnchor{ offset: 4 } }
		task_variables: {
			'ZED_FILE': 'captured'
			'INVALID':  'discard'
		}
	}
	context := handle_task_context_for_location(&store, request, mut host) or { panic(err) }
	assert context.task_variables['ZED_FILE'] == 'language'
	assert context.task_variables['ZED_CUSTOM_run'] == 'baseline_run'
	assert 'ZED_CUSTOM__secret' !in context.task_variables
	assert 'INVALID' !in context.task_variables
	assert context.cwd or { '' } == '/root'
	assert context.project_env['PATH'] == '/bin'
	assert host.waited == 0
	inventory := store.task_inventory() or { panic('missing inventory') }
	assert inventory.get().id == 7
}

fn test_remote_client_context_and_reply_filtering() {
	buffer := arc.new(Buffer{ remote_id: 9, worktree_id: u64(1) })
	buffers := arc.new(BufferStore{
		buffers: {
			u64(9): buffer.clone()
		}
	})
	mut host := FakeContextHost{
		baseline: {
			'ZED_FILE': 'client'
		}
		response: TaskContext{
			cwd:            '/server'
			project_env:    {
				'SHELL': '/bin/sh'
			}
			task_variables: {
				'ZED_FILE': 'server'
				'UNKNOWN':  'bad'
			}
		}
	}
	store := remote(buffers.downgrade(), worktrees(), arc.new(LanguageToolchainStore{}), arc.new(ProtoClient{}), 42, arc.new(GitStore{}), mut host)
	location := Location{ buffer: buffer.clone(), start: Anchor{ offset: 1 }, end: Anchor{ offset: 2 } }
	pending := store.task_context_for_location({
		'ZED_FILE': 'explicit'
	}, location)
	optional := run_task(pending, mut host) or { panic(err) }
	context := optional.context or { panic('empty remote result') }
	assert host.sent_project == 42
	assert host.sent_variables['ZED_FILE'] == 'explicit'
	assert context.task_variables['ZED_FILE'] == 'server'
	assert 'UNKNOWN' !in context.task_variables
	assert host.logged == ['Unknown variable name: UNKNOWN']
}

fn test_noop_settings_and_shared_lifetimes() {
	buffer := arc.new(BufferStore{})
	mut host := FakeContextHost{}
	mut store := local(buffer.downgrade(), worktrees(), arc.new(LanguageToolchainStore{}), arc.new(ProjectEnvironment{}), arc.new(GitStore{}), mut host)
	client := arc.new(ProtoClient{ id: 3 })
	store.shared(99, client.clone())
	assert client.strong_count() == 2
	store.unshared()
	assert client.strong_count() == 1
	path := 'tasks.json'
	location := TaskSettingsLocation{ kind: .global, path: &path }
	raw := '  [] \n'
	store.update_user_tasks(location, &raw, mut host) or { panic(err) }
	assert host.last_json or { '' } == '[]'
	empty := ' \n '
	store.update_user_debug_scenarios(TaskSettingsLocation{ kind: .global, path: &path }, &empty, mut host) or { panic(err) }
	assert host.last_json == none
	noop_store := noop()
	assert noop_store.task_inventory() == none
	noop_store.update_user_tasks(TaskSettingsLocation{ kind: .global, path: &path }, &raw, mut host) or { panic(err) }
	assert host.updates == 2
}

fn test_worktree_visibility_and_missing_location_errors() {
	buffer := arc.new(Buffer{ worktree_id: u64(1) })
	location := Location{ buffer: buffer.clone() }
	hidden := arc.new(WorktreeStore{ worktrees: [Worktree{ id: 1, root_dir: '/hidden', visible: false }] })
	assert worktree_root(&hidden, &location) == none
	mut host := FakeContextHost{}
	store := noop()
	handle_task_context_for_location(&store, TaskContextRequest{}, mut host) or {
		assert err.msg() == 'no location given for task context handling'
		return
	}
	assert false
}
