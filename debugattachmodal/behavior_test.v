// vtest vflags: -ownership
module debugattachmodal

import sync.arc

fn release_test_handle(id u64) { assert id > 0 }

struct TestBackend {
mut:
	local_calls int
	remote_calls int
	fail_remote bool
	policy RefreshPolicy
}

fn (mut backend TestBackend) local_processes(policy RefreshPolicy) ![]RawProcess {
	backend.local_calls++
	backend.policy = policy
	return [RawProcess{pid: 2, name: 'z', command: ['exe', 'arg']},
		RawProcess{pid: 1, name: 'a'}, RawProcess{pid: 3, name: 'a'},
		RawProcess{pid: 4, name: [u8(0xff)].bytestr(), command: [[u8(0xff)].bytestr()]}]
}

fn (mut backend TestBackend) remote_processes(remote RemoteClient, request GetProcessesRequest) ![]RawProcess {
	assert remote.id == 88 && request.project_id == .remote_server_project_id
	backend.remote_calls++
	if backend.fail_remote { return error('remote disconnected') }
	return [RawProcess{pid: 2, name: 'z', command: ['exe']}, RawProcess{pid: 1, name: 'a'}]
}

struct TestMatcher {
mut:
	query string
	input []string
	options MatchOptions
}

fn (mut matcher TestMatcher) match_strings(candidates &[]StringMatchCandidate, query &string, options MatchOptions) ![]StringMatch {
	matcher.query = query.clone()
	matcher.options = options
	mut matches := []StringMatch{}
	for item in candidates {
		matcher.input << item.text.clone()
		matches << StringMatch{candidate_id: item.id, string_value: item.text.clone()}
	}
	return matches
}

struct TestPlatform {
mut:
	events []string
	loads []LoadProcessesTask
	attaches []AttachTask
	sent []?i32
	missing_panel bool
	missing_adapter bool
	fail_config bool
	fail_start bool
	dead_picker bool
	embedded bool
	config_pid ?u32
	start_options StartSessionOptions
}

fn (mut platform TestPlatform) create_uniform_picker(embedded bool) !PickerBinding {
	platform.embedded = embedded
	platform.events << 'create'
	return PickerBinding{picker: WeakPicker{id: 7, generation: 3}, focus: FocusHandle{id: 20}, picker_lease: new_native_handle(7, release_test_handle)}
}
fn (mut platform TestPlatform) schedule_load(task LoadProcessesTask) ! { platform.events << 'load'; platform.loads << task }
fn (mut platform TestPlatform) refresh_picker(_ WeakPicker) ! { platform.events << 'refresh' }
fn (mut platform TestPlatform) emit_dismiss(_ WeakPicker) ! {
	if platform.dead_picker { return error('released picker') }
	platform.events << 'dismiss'
}
fn (mut platform TestPlatform) send_process_id(sender Sender, value ?i32) ! { assert sender.id == 42; platform.events << 'send'; platform.sent << value }
fn (mut platform TestPlatform) debug_panel(_ WeakWorkspace) !PanelLookup {
	platform.events << 'panel'
	if platform.missing_panel { return PanelLookup{} }
	return PanelLookup{handles: [PanelHandle{id: 1, keep_alive: new_native_handle(1, release_test_handle)}]}
}
fn (mut platform TestPlatform) adapter(name &string) !AdapterLookup {
	assert *name == 'debug-adapter'
	platform.events << 'adapter'
	if platform.missing_adapter { return AdapterLookup{} }
	return AdapterLookup{handles: [AdapterHandle{id: 2, keep_alive: new_native_handle(2, release_test_handle)}]}
}
fn (mut platform TestPlatform) schedule_attach(task AttachTask) ! { platform.events << 'attach'; platform.attaches << task }
fn (mut platform TestPlatform) config_from_zed_format(_ AdapterHandle, definition DebugConfig) !Scenario {
	platform.events << 'convert'
	platform.config_pid = definition.process_id
	if platform.fail_config { return error('invalid debug config') }
	return Scenario{configuration: definition.configuration.clone()}
}
fn (mut platform TestPlatform) start_session(_ PanelHandle, scenario Scenario, options StartSessionOptions) ! {
	assert scenario.configuration == '{}'
	platform.events << 'start'
	platform.start_options = options
	if platform.fail_start { return error('panel closed') }
}
fn (mut platform TestPlatform) debug_panic(message &string) { assert *message == 'Debugger attach modal used on launch debug config'; platform.events << 'panic' }
fn (mut platform TestPlatform) log_error(message &string) { platform.events << 'log:${*message}' }

fn sample_candidates() arc.Arc[[]Candidate] {
	return arc.new([new_candidate(25, 'app', ['/bin/app', '--flag']), new_candidate(u32(0xffffffff), 'other', []string{})])
}

fn sample_definition() DebugConfig { return DebugConfig{adapter: 'debug-adapter', configuration: '{}'} }

fn selected_delegate(intent ModalIntent) Delegate {
	mut delegate := new_delegate(WeakWorkspace{id: 3}, intent, sample_candidates())
	delegate.matches = [StringMatch{candidate_id: 0}]
	return delegate
}

fn test_local_process_snapshot_is_ready_lossy_stably_sorted_and_minimal() {
	mut backend := TestBackend{}
	task := get_processes_for_project(&Project{}, mut backend) or { panic(err) }
	assert backend.local_calls == 1 && backend.remote_calls == 0
	processes := task.run(mut backend) or { panic(err) }
	values := processes.get()
	assert values.len == 4
	assert (*values)[0].pid == 1 && (*values)[1].pid == 3 && (*values)[2].pid == 2
	assert *(*values)[3].name.get() == '�' && (*values)[3].command[0] == '�'
	assert backend.policy.all_other_refreshes_disabled && backend.policy.processes
	assert !backend.policy.refresh_tasks && backend.policy.command_always
}

fn test_remote_snapshot_waits_for_execution_and_errors_become_empty() {
	mut backend := TestBackend{}
	project := Project{remote_clients: [RemoteClient{id: 88, keep_alive: new_native_handle(88, release_test_handle)}]}
	task := get_processes_for_project(&project, mut backend) or { panic(err) }
	assert backend.remote_calls == 0 && backend.local_calls == 0
	result := task.run(mut backend) or { panic(err) }
	assert (*result.get())[0].pid == 1 && (*result.get())[1].pid == 2
	backend.fail_remote = true
	failed := get_processes_for_project(&project, mut backend) or { panic(err) }
	empty := failed.run(mut backend) or { panic(err) }
	assert empty.get().len == 0
}

fn test_modal_construction_load_callback_focus_and_stale_target() {
	mut backend := TestBackend{}
	mut platform := TestPlatform{}
	mut modal := new_attach_modal(attach_to_process(sample_definition()), WeakWorkspace{}, &Project{}, false, mut backend, mut platform) or { panic(err) }
	assert modal.embedded && platform.embedded
	assert platform.events == ['create', 'load'] && modal.delegate.candidates.get().len == 0
	assert modal.focus_handle().id == 20 && modal.render().key_context == 'AttachModal'
	platform.loads.pop().run_and_apply(mut modal, mut backend, mut platform)
	assert modal.delegate.candidates.get().len == 4 && modal.refresh_count == 1
	assert platform.events.last() == 'refresh'
	modal.picker_dismissed()
	assert modal.dismiss_count == 1
	modal.invalidate()
	loaded := LoadedProcesses{target: modal.picker, candidates: sample_candidates()}
	mut failed := false
	loaded.apply(mut modal, mut platform) or { failed = true }
	assert failed && modal.refresh_count == 1
}

fn test_fuzzy_snapshot_timing_options_selection_clamp_and_dead_updates() {
	mut platform := TestPlatform{}
	mut modal := with_processes(WeakWorkspace{}, arc.new([]Candidate{}), true, attach_to_process(sample_definition()), mut platform) or { panic(err) }
	task := modal.delegate.update_matches('query'.clone(), modal.picker)
	modal.delegate.candidates = sample_candidates()
	modal.delegate.set_selected_index(999)
	request := task.prepare(&modal) or { panic('live picker missing') }
	mut matcher := TestMatcher{}
	matched := request.run(mut matcher) or { panic(err) }
	assert matcher.input == ['/bin/app --flag 25 app', ' 4294967295 other']
	assert matcher.query == 'query' && matcher.options.smart_case && matcher.options.match_paths
	assert matcher.options.limit == 100 && !matcher.options.cancelled
	matched.apply(mut modal)
	assert modal.delegate.selected_index() == 1 && modal.delegate.match_count() == 2
	MatchedProcesses{target: modal.picker, matches: []StringMatch{}}.apply(mut modal)
	assert modal.delegate.selected_index() == 0
	stale := modal.delegate.update_matches('late'.clone(), modal.picker)
	modal.invalidate()
	assert stale.prepare(&modal) == none
	MatchedProcesses{target: modal.picker, matches: [StringMatch{candidate_id: 0}]}.apply(mut modal)
	assert modal.delegate.match_count() == 0
}

fn test_resolver_confirm_order_signed_cast_and_sender_taken_once() {
	mut platform := TestPlatform{}
	mut delegate := selected_delegate(resolve_process_id(Sender{id: 42, release: release_test_handle}))
	delegate.matches = [StringMatch{candidate_id: 1}]
	delegate.confirm(true, WeakPicker{}, mut platform) or { panic(err) }
	assert platform.events == ['dismiss', 'send']
	assert (platform.sent[0] or { panic('pid missing') }) == -1
	delegate.confirm(false, WeakPicker{}, mut platform) or { panic(err) }
	delegate.dismissed(WeakPicker{}, mut platform) or { panic(err) }
	assert platform.sent.len == 1 && platform.events == ['dismiss', 'send', 'dismiss', 'dismiss']
}

fn test_dismissal_sends_none_before_event_and_invalid_selection_confirms_none() {
	mut platform := TestPlatform{}
	mut delegate := selected_delegate(resolve_process_id(Sender{id: 42, release: release_test_handle}))
	delegate.selection = 50
	delegate.dismissed(WeakPicker{}, mut platform) or { panic(err) }
	assert delegate.selection == 0 && platform.sent[0] == none
	assert platform.events == ['send', 'dismiss']
	mut other := selected_delegate(resolve_process_id(Sender{id: 42, release: release_test_handle}))
	other.matches = [StringMatch{candidate_id: 90}]
	other.confirm(false, WeakPicker{}, mut platform) or { panic(err) }
	assert platform.sent[1] == none
}

fn test_attach_task_owns_definition_and_dismisses_after_failed_panel_update() {
	mut platform := TestPlatform{fail_start: true}
	mut delegate := selected_delegate(attach_to_process(sample_definition()))
	delegate.confirm(false, WeakPicker{id: 7}, mut platform) or { panic(err) }
	assert (delegate.intent.definition.process_id or { panic('missing pid') }) == 25
	assert platform.events == ['panel', 'adapter', 'attach']
	delegate.intent.definition.process_id = 500
	platform.attaches.pop().run(mut platform)
	assert (platform.config_pid or { panic('missing captured pid') }) == 25
	assert platform.events == ['panel', 'adapter', 'attach', 'convert', 'start', 'dismiss']
	assert platform.start_options.default_options && platform.start_options.first_optional_is_none && platform.start_options.second_optional_is_none
}

fn test_attach_missing_candidate_launch_panel_adapter_and_conversion_paths() {
	mut empty_platform := TestPlatform{}
	mut empty := selected_delegate(attach_to_process(sample_definition()))
	empty.matches = []StringMatch{}
	empty.confirm(false, WeakPicker{}, mut empty_platform) or { panic(err) }
	assert empty_platform.events == ['dismiss']
	mut launch_platform := TestPlatform{}
	mut launch := selected_delegate(attach_to_process(DebugConfig{request: .launch}))
	launch.confirm(false, WeakPicker{}, mut launch_platform) or { panic(err) }
	assert launch_platform.events == ['panic']
	mut panel_platform := TestPlatform{missing_panel: true}
	mut no_panel := selected_delegate(attach_to_process(sample_definition()))
	no_panel.confirm(false, WeakPicker{}, mut panel_platform) or { panic(err) }
	assert panel_platform.events == ['panel']
	mut adapter_platform := TestPlatform{missing_adapter: true}
	mut no_adapter := selected_delegate(attach_to_process(sample_definition()))
	no_adapter.confirm(false, WeakPicker{}, mut adapter_platform) or { panic(err) }
	assert adapter_platform.events == ['panel', 'adapter']
	mut conversion_platform := TestPlatform{fail_config: true}
	mut bad_config := selected_delegate(attach_to_process(sample_definition()))
	bad_config.confirm(false, WeakPicker{}, mut conversion_platform) or { panic(err) }
	conversion_platform.attaches.pop().run(mut conversion_platform)
	assert conversion_platform.events == ['panel', 'adapter', 'attach', 'convert']
}

fn test_process_row_text_bounds_placeholder_and_missing_native_boundaries() {
	delegate := selected_delegate(attach_to_process(sample_definition()))
	row := delegate.render_match(0, true) or { panic('row missing') }
	assert row.id == 'process-entry-0' && row.command_id == 'process-entry-0-command'
	assert row.label == 'app 25' && row.tooltip == '/bin/app --flag' && row.command_label == 'app --flag'
	assert row.selected && row.inset && row.spacing == 'sparse' && row.command_color == 'muted'
	assert delegate.render_match(99, false) == none
	placeholder := delegate.placeholder_text()
	assert *placeholder.get() == 'Select the process you want to attach the debugger to' && name() == 'attach modal'
	mut missing := MissingBackend{}
	mut failed := false
	get_processes_for_project(&Project{}, mut missing) or { failed = true; assert err.msg().contains('not connected') }
	assert failed
}
