module debuggernewprocess

import sync.arc

struct Fixture {
mut:
	native_releases map[u64]int
	future_releases map[u64]int
	cancellations   map[u64]int
	futures         map[u64]Request
	future_calls    map[u64]AsyncCall
}

__global process_fixture = Fixture{}

fn reset_fixture() {
	process_fixture.futures = map[u64]Request{}
	process_fixture.future_calls = map[u64]AsyncCall{}
	process_fixture.native_releases = map[u64]int{}
	process_fixture.future_releases = map[u64]int{}
	process_fixture.cancellations = map[u64]int{}
}

fn release_native(_ NativeKind, id u64) { process_fixture.native_releases[id]++ }

fn release_future(id u64, cancel bool) {
	process_fixture.future_releases[id]++
	if cancel { process_fixture.cancellations[id]++ }
	process_fixture.futures.delete(id)
	process_fixture.future_calls.delete(id)
}

fn native(id u64, kind NativeKind) arc.Arc[Native] { return own_native(id, kind, release_native) }

fn expired(weak &arc.Weak[Native]) bool {
	mut owner := weak.upgrade() or { return true }
	owner.drop()
	return false
}

struct Record {
	call        Call
	async_call  AsyncCall
	kind        NativeKind
	entity      u64
	text        string
	other       string
	flag        bool
	flag2       bool
	limit       int
	worktree    ?u64
	config      []ZedDebugConfig
	scenario    []DebugScenario
	template    []TaskTemplate
	context     []TaskContext
	tasks       []ResolvedTask
	other_tasks []ResolvedTask
	third_tasks []ResolvedTask
}

struct TestHost {
mut:
	next_id          u64 = 100
	next_future      u64 = 1000
	requests         []Record
	workspace        []arc.Arc[Native]
	panel            []arc.Arc[Native]
	store            []arc.Arc[Native]
	languages        []arc.Arc[Native]
	project          []arc.Arc[Native]
	adapter          []arc.Arc[Native]
	locators         []arc.Arc[Native]
	contexts         []arc.Arc[TaskContexts]
	input            map[u64]string
	adapters         []string     = ['gdb', 'lldb', 'python']
	language         LanguageInfo = LanguageInfo{ name: 'Rust', debuggers: ['lldb', 'gdb'] }
	language_present bool         = true
	buffer_settings  []string
	adapter_language map[string]string
	language_names   []string    = ['Rust', 'Python', 'C']
	project_info     ProjectInfo = ProjectInfo{ visible_worktrees: 2, root_names: {
		u64(5): 'root'
	} }
	prefer_lsp       bool
	has_inventory    bool = true
	recent           []ScenarioRecord
	scenarios        []ScenarioRecord
	lsp_groups       []LspGroup
	used             []ResolvedTask
	current          []ResolvedTask
	matches          []Match
	converted        []DebugScenario = [DebugScenario{ adapter: 'lldb', label: 'converted', configuration: '{}' }]
	pending          int
	fail_call        []AsyncCall
	locator_hits     int
	split            []string
	split_error      bool
	attach_valid     bool = true
	attach_count     int  = 2
}

fn fixture_host() TestHost {
	buffer := native(9, .buffer)
	return TestHost{ workspace: [native(1, .workspace)], panel: [native(2, .panel)], store: [native(3, .task_store)], languages: [native(4, .languages)], project: [native(5, .project)], adapter: [native(6, .adapter)], locators: [
		native(7, .locator),
		native(8, .locator),
	], contexts: [arc.new(TaskContexts{ active: [TaskContext{ cwd: ['/work'], variables: {
		'ZED_RELATIVE_FILE': 'src/main.rs'
	} }], worktree: 5, buffer: [buffer.clone()], active_buffer: [buffer] })] }
}

fn (mut host TestHost) record(request &Request) {
	host.requests << Record{ call: request.call, async_call: request.async_call, kind: request.kind, entity: request.entity, text: request.text.clone(), other: request.other.clone(), flag: request.flag, flag2: request.flag2, limit: request.limit, worktree: request.worktree, config: request.config.clone(), scenario: request.scenario.clone(), template: request.template.clone(), context: request.context.clone(), tasks: request.tasks.clone(), other_tasks: request.other_tasks.clone(), third_tasks: request.third_tasks.clone() }
}

fn (mut host TestHost) invoke(request Request) !Reply {
	mut owned := request
	defer { owned.drop() }
	host.record(&owned)
	match owned.call {
		.panel { return Reply{ handles: host.panel.clone() } }
		.task_store { return Reply{ handles: host.store.clone() } }
		.languages { return Reply{ handles: host.languages.clone() } }
		.project { return Reply{ handles: host.project.clone() } }
		.adapter { return Reply{ handles: host.adapter.clone() } }
		.locators { return Reply{ handles: host.locators.clone() } }
		.new_entity, .new_focus, .focus_handle, .subscribe, .task_picker {
			host.next_id++
			kind := if owned.call in [Call.new_focus, .focus_handle] {
				NativeKind.focus
			} else if owned.call == .subscribe {
				NativeKind.subscription
			} else if owned.call == .task_picker {
				NativeKind.picker
			} else {
				owned.kind
			}
			if kind == .input { host.input[host.next_id] = '' }
			return Reply{ handles: [native(host.next_id, kind)] }
		}
		.input_text { return Reply{ text: host.input[owned.entity].clone() } }
		.input_empty { return Reply{ flag: host.input[owned.entity].len == 0 } }
		.set_input_text {
			host.input[owned.entity] = owned.text.clone()
			return Reply{}
		}
		.enumerate_adapters { return Reply{ texts: host.adapters.clone() } }
		.language_info {
			return Reply{ language: if host.language_present {
				[host.language.clone()]
			} else {
				[]LanguageInfo{}
			} }
		}
		.buffer_debuggers { return Reply{ texts: host.buffer_settings.clone() } }
		.language_names { return Reply{ texts: host.language_names.clone() } }
		.adapter_language {
			return Reply{ texts: if owned.text in host.adapter_language {
				[host.adapter_language[owned.text].clone()]
			} else {
				[]string{}
			} }
		}
		.inventory { return Reply{ flag: host.has_inventory } }
		.prefer_lsp { return Reply{ flag: host.prefer_lsp } }
		.project_info { return Reply{ project: [host.project_info.clone()] } }
		.icon_path { return Reply{ text: if owned.text == 'rust' { 'rust.svg' } else { '' } } }
		.attach_update { return Reply{ flag: host.attach_valid } }
		.attach_matches { return Reply{ number: host.attach_count } }
		else { return Reply{} }
	}
}

fn (mut host TestHost) start(request Request) !Operation {
	host.record(&request)
	host.next_future++
	process_fixture.future_calls[host.next_future] = request.async_call
	process_fixture.futures[host.next_future] = request
	return Operation{ id: host.next_future, release: release_future }
}

fn (mut host TestHost) poll(operation &Operation) !Reply {
	if host.pending > 0 {
		host.pending--
		return Reply{ pending: true }
	}
	call := process_fixture.future_calls[operation.id]
	if call in host.fail_call { return error('native ${call} failed') }
	return match call {
		.task_contexts { Reply{ contexts: host.contexts.clone() } }
		.lsp_tasks { Reply{ lsp_groups: host.lsp_groups.clone() } }
		.inventory_tasks { Reply{ tasks: host.used.clone(), other_tasks: host.current.clone() } }
		.list_scenarios { Reply{ recent: host.recent.clone(), scenarios: host.scenarios.clone() } }
		.convert_config { Reply{ converted: host.converted.clone() } }
		.fuzzy { Reply{ matches: host.matches.clone() } }
		.locate_scenario {
			host.locator_hits++
			Reply{ converted: if host.locator_hits >= 2 {
				host.converted.clone()
			} else {
				[]DebugScenario{}
			} }
		}
		else { Reply{} }
	}
}

fn (mut host TestHost) split_posix(_ &string) ![]string {
	if host.split_error { return error('unclosed quote') }
	return host.split.clone()
}

fn (mut host TestHost) home_dir() string { return '/home/test' }

fn (mut host TestHost) lowercase_unicode(value &string) string { return value.to_lower() }

fn fixture_delegate(mut host TestHost) DebugDelegate {
	return new_debug_delegate(native(10, .picker), host.panel[0].downgrade(), host.store[0].clone())
}

fn fixture_modal(mut host TestHost, mut cx UiContext, mode NewProcessMode) NewProcessModal {
	show(&host.workspace[0], mode, [], mut host, mut cx) or { panic(err) }
	return cx.shown.pop()
}

fn run_all(mut modal NewProcessModal, mut host TestHost, mut cx UiContext) {
	for _ in 0 .. 8 {
		poll_detached(mut host, mut cx)
		modal.apply_updates(mut host, mut cx) or { panic(err) }
	}
	assert cx.detached.len == 0
}

fn test_configuration_env_shell_windows_labels_and_path_resolution() {
	mut host := fixture_host()
	mut mode := new_configure_mode(mut host) or { panic(err) }
	host.input[mode.program.get().id] = 'ENV=zed ~/bin/program --flag'
	host.split = ['ENV=zed', '~/bin/program', '--flag']
	mode.load('/work', mut host) or { panic(err) }
	mode.load('/ignored', mut host) or { panic(err) }
	request := mode.debug_request(false, mut host) or { panic(err) }
	assert request.cwd == ['/work']
	assert request.program == '~/bin/program'
	assert request.env == {
		'ENV': 'zed'
	}
	assert request.args == ['--flag']
	adapter := 'lldb'
	assert suggested_label(&request, &adapter, false) == 'program (lldb)'
	attached := DebugRequest{ kind: .attach }
	assert suggested_label(&attached, &adapter, false) == 'pid: 4294967295 (lldb)'
	windows := mode.debug_request(true, mut host) or { panic(err) }
	assert windows.program == 'ENV=zed ~/bin/program --flag'
	assert windows.args.len == 0
	host.split = ['A=1', 'B=2']
	assert (mode.debug_request(false, mut host) or { panic(err) }).env.len == 0
	host.split_error = true
	assert (mode.debug_request(false, mut host) or { panic(err) }).program == 'ENV=zed ~/bin/program --flag'
	mut path := TextBuffer{ text: '~/folder\u2003' }
	resolve_path(mut path, '/', mut host)
	assert path.text == '/home/test/folder'
	path.text = './bin/app'
	resolve_path(mut path, '/', mut host)
	assert path.text == '$ZED_WORKTREE_ROOT/bin/app'
	path.text = ' ~/unchanged'
	resolve_path(mut path, '/', mut host)
	assert path.text == ' ~/unchanged'
}

fn test_subtitles_relative_context_and_native_panel_upgrade_release() {
	reset_fixture()
	mut host := fixture_host()
	delegate := fixture_delegate(mut host)
	worktree := [TaskSource{ kind: .worktree, worktree_id: 5, directory: '.zed' }]
	empty := []ScenarioContext{}
	assert (delegate.get_task_subtitle(&worktree, &empty, mut host) or { panic(err) }) == ['root/.zed/debug.json']
	vscode := [TaskSource{ kind: .worktree, worktree_id: 5, directory: 'nested/.vscode' }]
	assert (delegate.get_task_subtitle(&vscode, &empty, mut host) or { panic(err) }) == ['root/nested/.vscode/launch.json']
	kinds := []TaskSource{}
	context := [ScenarioContext{ task_context: TaskContext{ variables: {
		'ZED_RELATIVE_FILE': 'a.rs'
		'ZED_DIRNAME':       '/dir'
	} } }]
	assert (delegate.get_task_subtitle(&kinds, &context, mut host) or { panic(err) }) == ['in a.rs']
	panel := host.panel[0].downgrade()
	host.panel = []
	assert expired(&panel)
	assert process_fixture.native_releases[2] == 1
	assert (delegate.get_task_subtitle(&worktree, &empty, mut host) or { panic(err) }).len == 0
}

fn test_scenarios_filter_recent_language_and_pending_registry_release() {
	reset_fixture()
	mut host := fixture_host()
	host.recent = [ScenarioRecord{ scenario: DebugScenario{ adapter: 'unavailable', label: 'Python old' }, context: [ScenarioContext{ worktree_id: 5 }] }]
	host.scenarios = [
		ScenarioRecord{ source: [TaskSource{ kind: .worktree, directory: '.zed' }], scenario: DebugScenario{ adapter: 'lldb', label: 'Rust debug' } },
		ScenarioRecord{ source: [TaskSource{ kind: .worktree, directory: '.vscode' }], scenario: DebugScenario{ adapter: 'gdb', label: 'hidden' } },
		ScenarioRecord{ source: [TaskSource{ kind: .language, language_name: 'Rust' }], scenario: DebugScenario{ adapter: 'missing', label: 'unknown' } },
	]
	mut delegate := fixture_delegate(mut host)
	mut cx := UiContext{}
	registry := host.languages[0].downgrade()
	mut work := delegate.tasks_loaded(host.contexts[0].clone(), host.languages[0].clone(), [], [], true, mut host) or { panic(err) }
	host.languages = []
	host.pending = 1
	assert !work.poll(mut host, mut cx) or { panic(err) }
	assert !expired(&registry)
	assert work.poll(mut host, mut cx) or { panic(err) }
	assert expired(&registry)
	assert process_fixture.native_releases[4] == 1
	delegate.apply_updates(mut host, mut cx) or { panic(err) }
	assert delegate.candidates.len == 2
	assert delegate.candidates[0].scenario.adapter == 'unavailable'
	assert delegate.candidates[0].language == ['Python']
	assert delegate.candidates[1].language == ['Rust']
	assert delegate.last_used_candidate_index == ?int(0)
	assert process_fixture.future_releases[1001] == 1
	assert process_fixture.cancellations[1001] == 0
}

fn test_fuzzy_partition_clamping_and_native_future_cancellation() {
	reset_fixture()
	mut host := fixture_host()
	mut delegate := fixture_delegate(mut host)
	delegate.candidates = [Candidate{ scenario: DebugScenario{ label: 'one' } },
		Candidate{ scenario: DebugScenario{ label: 'two' } },
		Candidate{ scenario: DebugScenario{ label: 'three' } }]
	delegate.last_used_candidate_index = 1
	delegate.selected_index_value = 8
	host.matches = [Match{ candidate_id: 0, string_value: 'one' },
		Match{ candidate_id: 2, string_value: 'three' }]
	mut work := delegate.update_matches('o', mut host) or { panic(err) }
	assert host.requests.last().flag && host.requests.last().flag2
	assert host.requests.last().limit == 1000
	mut cx := UiContext{}
	assert work.poll(mut host, mut cx) or { panic(err) }
	delegate.apply_updates(mut host, mut cx) or { panic(err) }
	assert delegate.prompt == 'o'
	assert delegate.selected_index() == 1
	assert delegate.separators_after_indices() == [0]
	delegate.apply_matches([], 'none')
	assert delegate.match_count() == 0
	assert delegate.selected_index() == 0
	mut pending := delegate.update_matches('next', mut host) or { panic(err) }
	pending.drop()
	assert process_fixture.cancellations[1002] == 1
	assert process_fixture.future_releases[1002] == 1
}

fn test_confirm_primary_and_secondary_definition_context_guards() {
	reset_fixture()
	mut host := fixture_host()
	mut delegate := fixture_delegate(mut host)
	delegate.task_contexts = host.contexts.clone()
	delegate.candidates = [Candidate{ source: [TaskSource{ kind: .worktree, directory: '.zed' }], scenario: DebugScenario{ adapter: 'lldb', label: 'run' } }]
	delegate.matches = [Match{ candidate_id: 0 }]
	mut cx := UiContext{}
	delegate.confirm(false, mut host, mut cx) or { panic(err) }
	assert host.requests[host.requests.len - 2].call == .telemetry
	assert host.requests.last().call == .start_session
	assert host.requests.last().worktree == ?u64(5)
	assert cx.dismissed == 1
	delegate.confirm(true, mut host, mut cx) or { panic(err) }
	assert cx.dismissed == 2
	assert cx.detached.len == 1
	poll_detached(mut host, mut cx)
	assert host.requests.last().async_call == .go_definition
	poll_detached(mut host, mut cx)
	assert cx.detached.len == 0
	delegate.candidates = [Candidate{ scenario: DebugScenario{ label: 'recent' } }]
	delegate.confirm(true, mut host, mut cx) or { panic(err) }
	assert cx.dismissed == 2
	delegate.candidates = [Candidate{ source: [TaskSource{ kind: .worktree }], scenario: DebugScenario{ label: 'gone' } }]
	delegate.confirm(true, mut host, mut cx) or { panic(err) }
	panel := host.panel[0].downgrade()
	host.panel = []
	assert expired(&panel)
	poll_detached(mut host, mut cx)
	assert cx.detached.len == 0
	assert process_fixture.native_releases[2] == 1
}

fn test_custom_command_locator_chain_and_actual_capture_release() {
	reset_fixture()
	mut host := fixture_host()
	host.split = ['X=1', 'program', 'arg']
	host.buffer_settings = ['gdb']
	mut delegate := fixture_delegate(mut host)
	delegate.prompt = 'X=1 program arg'
	delegate.task_contexts = host.contexts.clone()
	mut cx := UiContext{}
	delegate.confirm_input(mut host, mut cx) or { panic(err) }
	locator := host.locators[0].downgrade()
	host.locators = []
	assert !expired(&locator)
	poll_detached(mut host, mut cx)
	assert host.requests.last().text == 'gdb'
	assert host.requests.last().template[0].label == 'one-off'
	assert host.requests.last().template[0].env == {
		'X': '1'
	}
	poll_detached(mut host, mut cx)
	poll_detached(mut host, mut cx)
	assert cx.detached.len == 0
	assert expired(&locator)
	assert process_fixture.native_releases[7] == 1
	assert process_fixture.native_releases[8] == 1
	delegate.apply_updates(mut host, mut cx) or { panic(err) }
	assert cx.dismissed == 1
	assert host.requests.last().call == .start_session
	assert host.requests.last().worktree == ?u64(5)
}

fn test_show_pipeline_lsp_order_preferences_and_prefill() {
	reset_fixture()
	mut host := fixture_host()
	host.prefer_lsp = true
	host.lsp_groups = [LspGroup{ source: TaskSource{ kind: .lsp, language_name: 'Rust' }, tasks: [
		ResolvedTask{ label: 'z', location: none },
		ResolvedTask{ label: 'b', location: 5 },
		ResolvedTask{ label: 'a', location: 9 },
	] }]
	host.scenarios = [ScenarioRecord{ source: [TaskSource{ kind: .language, language_name: 'Rust' }], scenario: DebugScenario{ adapter: 'lldb', label: 'Rust run' } }]
	mut cx := UiContext{}
	mut modal := fixture_modal(mut host, mut cx, .launch)
	run_all(mut modal, mut host, mut cx)
	assert modal.debug_picker.candidates.len == 1
	assert host.input[modal.configure_mode.cwd.get().id] == '/work'
	mut loaded := false
	for record in &host.requests {
		if record.call == .tasks_loaded {
			loaded = true
			assert !record.flag
			assert record.tasks.map(it.label) == ['a', 'b', 'z']
		}
	}
	assert loaded
	assert cx.notifications == 1
	assert modal.debug_picker.task_contexts.len == 1
	assert process_fixture.future_releases[1001] == 1
	assert process_fixture.future_releases[1004] == 1
	mut host_empty := fixture_host()
	host_empty.prefer_lsp = true
	host_empty.lsp_groups = [LspGroup{ source: TaskSource{ kind: .lsp } }]
	mut empty_cx := UiContext{}
	mut empty_modal := fixture_modal(mut host_empty, mut empty_cx, .launch)
	host_empty.input[empty_modal.configure_mode.cwd.get().id] = '/user'
	run_all(mut empty_modal, mut host_empty, mut empty_cx)
	assert host_empty.input[empty_modal.configure_mode.cwd.get().id] == '/user'
	for record in &host_empty.requests {
		if record.call == .tasks_loaded {
			assert !record.flag
		}
	}
}

fn queue_show_and_release_modal(mut host TestHost, mut cx UiContext) arc.Weak[Native] {
	modal := fixture_modal(mut host, mut cx, .launch)
	return modal.identity.downgrade()
}

fn test_pending_show_cancellation_releases_actual_captured_owners() {
	reset_fixture()
	mut host := fixture_host()
	mut cx := UiContext{}
	store := host.store[0].downgrade()
	registry := host.languages[0].downgrade()
	panel := host.panel[0].downgrade()
	modal := queue_show_and_release_modal(mut host, mut cx)
	host.store = []
	host.languages = []
	host.panel = []
	assert expired(&modal)
	assert expired(&panel)
	assert !expired(&store)
	assert !expired(&registry)
	cx.detached = []
	assert expired(&store)
	assert expired(&registry)
	assert process_fixture.native_releases[3] == 1
	assert process_fixture.native_releases[4] == 1
	for id in [u64(104), 105, 108, 109, 110] {
		assert process_fixture.native_releases[id] == 1
	}
	assert process_fixture.future_releases[1001] == 1
	assert process_fixture.cancellations[1001] == 1
}

fn test_launch_save_concurrency_prompt_errors_and_native_adapter_release() {
	reset_fixture()
	mut host := fixture_host()
	mut cx := UiContext{}
	mut modal := fixture_modal(mut host, mut cx, .launch)
	cx.detached = []
	modal.debug_picker.task_contexts = host.contexts.clone()
	modal.debugger = ['lldb']
	modal.configure_mode.stop_on_entry = true
	modal.configure_mode.save_to_debug_json = true
	host.input[modal.configure_mode.program.get().id] = '/bin/app'
	host.split = ['/bin/app']
	modal.start_new_session(mut host, mut cx) or { panic(err) }
	assert cx.detached.len == 2
	adapter := host.adapter[0].downgrade()
	host.adapter = []
	assert !expired(&adapter)
	mut configs := 0
	for record in &host.requests {
		if record.async_call == .convert_config && record.config.len > 0 {
			configs++
			assert record.config[0].label == 'app (lldb)'
			assert record.config[0].stop_on_entry == ?bool(true)
		}
	}
	assert configs == 2
	poll_detached(mut host, mut cx)
	assert cx.dismissed == 1
	assert expired(&adapter)
	assert process_fixture.native_releases[6] == 1
	poll_detached(mut host, mut cx)
	assert cx.dismissed == 2
	assert cx.detached.len == 0
	assert cx.prompts.len == 0
	host.adapter = [native(20, .adapter)]
	modal.debug_picker.task_contexts = []
	modal.save_debug_scenario(mut host, mut cx) or { panic(err) }
	poll_detached(mut host, mut cx)
	assert cx.prompts.len == 1
	assert cx.prompts[0].contains('no task contexts')
	modal.debug_picker.task_contexts = host.contexts.clone()
	host.fail_call = [AsyncCall.convert_config]
	modal.configure_mode.save_to_debug_json = false
	modal.start_new_session(mut host, mut cx) or { panic(err) }
	poll_detached(mut host, mut cx)
	assert cx.logs.len == 1
	assert cx.logs[0].contains('debug config not found in mode: Launch')
}

fn test_render_adapter_preference_modes_and_weak_focus_capture_lifetime() {
	reset_fixture()
	mut host := fixture_host()
	mut cx := UiContext{}
	mut modal := fixture_modal(mut host, mut cx, .launch)
	cx.detached = []
	modal.debug_picker.task_contexts = host.contexts.clone()
	mut view := modal.render(mut host, mut cx) or { panic(err) }
	assert modal.debugger == ['lldb']
	assert view.actions.len == 7
	assert view.children[2].children[1].disabled
	menu := modal.adapter_drop_down_menu(mut host, mut cx) or { panic(err) }
	assert menu.children.map(it.label) == ['lldb', 'gdb', 'python']
	modal.dispatch(.activate_attach, '', mut host, mut cx) or { panic(err) }
	assert modal.attach_mode.definition.adapter == 'lldb'
	assert modal.mode == .attach
	modal.dispatch(.next, '', mut host, mut cx) or { panic(err) }
	assert modal.mode == .launch
	modal.dispatch(.previous, '', mut host, mut cx) or { panic(err) }
	assert modal.mode == .attach
	modal.debug_picker.apply_matches([], 'custom')
	footer := modal.debug_picker.render_footer(&cx)
	assert footer.children[1].label == 'Launch Custom'
	focus := view.children[0].children[0].children[0].clicks[0].focus[0].downgrade()
	focus_id := view.children[0].children[0].children[0].clicks[0].focus[0].get().id
	assert !expired(&focus)
	weak_modal := modal.identity.downgrade()
	modal.identity.drop()
	assert expired(&weak_modal)
	before := cx.notifications
	view.children[0].children[0].children[0].clicks[0].apply(mut modal, false, mut host, mut cx) or { panic(err) }
	assert cx.notifications == before
	view.children = []
	assert expired(&focus)
	assert process_fixture.native_releases[focus_id] == 1
}

fn test_dismiss_listener_and_start_work_with_expired_modal() {
	reset_fixture()
	mut host := fixture_host()
	mut cx := UiContext{}
	mut modal := fixture_modal(mut host, mut cx, .launch)
	cx.detached = []
	modal.debug_picker.task_contexts = host.contexts.clone()
	modal.debugger = ['lldb']
	listener := DismissListener{ target: modal.identity.downgrade() }
	listener.apply(mut modal, mut cx)
	assert cx.dismissed == 1
	modal.start_new_session(mut host, mut cx) or { panic(err) }
	adapter := host.adapter[0].downgrade()
	host.adapter = []
	assert !expired(&adapter)
	weak := modal.identity.downgrade()
	modal.identity.drop()
	assert expired(&weak)
	listener.apply(mut modal, mut cx)
	assert cx.dismissed == 1
	before := host.requests.len
	poll_detached(mut host, mut cx)
	assert host.requests.len == before
	assert cx.detached.len == 0
	assert expired(&adapter)
	assert process_fixture.native_releases[6] == 1
	assert process_fixture.cancellations[1002] == 1
}
