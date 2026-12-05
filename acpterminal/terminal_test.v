module acpterminal

import sync.arc

struct PolicyRecord {
	unrestricted bool
	writable     []string
	protected    []string
	network      NetworkPolicyKind
	domains      []string
	services     bool
}

struct ShellRecord {
	shell    string
	windows  bool
	redirect bool
	command  string
	args     []string
}

struct QueuedCompletion {
	id   u64
	task CompletionTask
}

struct MockState {
mut:
	clock            i64      = 1000
	next_id          u64      = 100
	platform         Platform = .unix
	bad_paths        []string
	bad_reopen       bool
	canonical        map[string]string
	captured         []string
	reopened         []string
	warnings         []string
	policies         []PolicyRecord
	probe_failure    []SandboxError
	wrap_ready       bool
	wrap_failure     bool
	wrap_input       []Invocation
	wrapped          []Invocation
	sandbox_drops    int
	markdown         map[u64]string
	contents         map[u64]string
	line_count       int = 3
	writes           int
	replacements     int
	replace_failure  bool
	shrinks          int
	kills            int
	releases         int
	notifications    int
	release_hooks    int
	completion_ready bool
	statuses         []OsExitStatus
	completions      []QueuedCompletion
	updates          []CompletionUpdate
	signal_names     map[int]string
	env_ready        bool
	env_failure      bool
	environment      map[string]string
	directories      []string
	remote_shell     ?string
	windows          bool
	shells           []ShellRecord
	spawns           []SpawnInTerminal
	terminal_ready   bool
}

struct SharedMockState {
mut:
	state shared MockState
}

struct MockHost {
	shared_state arc.Arc[SharedMockState] @[required]
	dropped      arc.Atomic[int]          @[required]
}

fn new_mock() MockHost {
	return MockHost{ shared_state: arc.new(SharedMockState{}), dropped: arc.new_atomic(0) }
}

fn (host &MockHost) clone() Host {
	return MockHost{ shared_state: host.shared_state.clone(), dropped: host.dropped.clone() }
}

fn (host &MockHost) handle() Entity {
	state := host.shared_state.get()
	mut id := u64(0)
	lock state.state {
		id = state.state.next_id
		state.state.next_id++
	}
	return host.handle_id(id)
}

fn (host &MockHost) handle_id(id u64) Entity {
	counter := host.dropped.clone()
	return entity(id, fn [counter] (_ u64) { counter.add(1) })
}

fn (host &MockHost) platform() Platform {
	state := host.shared_state.get()
	rlock state.state {
		return state.state.platform
	}
}

fn (host &MockHost) now() i64 {
	state := host.shared_state.get()
	rlock state.state {
		return state.state.clock
	}
}

fn (host &MockHost) capture_location(path string) !FilesystemLocation {
	mut canonical := path.clone()
	{
		state := host.shared_state.get()
		lock state.state {
			state.state.captured << path.clone()
			if path in state.state.bad_paths { return error('missing path') }
			if path in state.state.canonical { canonical = state.state.canonical[path].clone() }
		}
	}
	return FilesystemLocation{ requested: path, canonical: canonical, pinned: host.handle() }
}

fn (host &MockHost) reopen_location(requested string, canonical string) !FilesystemLocation {
	{
		state := host.shared_state.get()
		lock state.state {
			state.state.reopened << '${requested}:${canonical}'
			if state.state.bad_reopen { return error('canonical target changed') }
		}
	}
	return FilesystemLocation{ requested: requested, canonical: canonical, pinned: host.handle() }
}

fn (_ &MockHost) normalize_locations(locations []FilesystemLocation) []FilesystemLocation {
	mut ordered := locations.clone()
	ordered.sort(a.canonical < b.canonical)
	mut result := []FilesystemLocation{}
	for location in ordered {
		mut covered := false
		for root in result {
			if location.canonical == root.canonical || location.canonical.starts_with(root.canonical + '/') {
				covered = true
				break
			}
		}
		if !covered { result << location.clone() }
	}
	return result
}

fn (host &MockHost) record_policy(policy &SandboxPolicy) {
	mut writable := []string{}
	mut protected := []string{}
	for path in policy.fs.writable_paths { writable << path.canonical.clone() }
	for path in policy.fs.protected_paths { protected << path.canonical.clone() }
	assert policy.fs.protected_file_names.len == 0 && policy.fs.paths_disallowing_reads.len == 0 && policy.fs.paths_allowing_reads.len == 0
	assert policy.allowed_unix_sockets.len == 0 && policy.network.allowed_tcp_ports.len == 0
	state := host.shared_state.get()
	lock state.state {
		state.state.policies << PolicyRecord{
			unrestricted: policy.fs.unrestricted
			writable:     writable
			protected:    protected
			network:      policy.network.kind
			domains:      policy.network.allowed_domains.clone()
			services:     policy.network.allow_system_network_services
		}
	}
}

fn (host &MockHost) can_create_sandbox(policy SandboxPolicy) ! {
	host.record_policy(&policy)
	state := host.shared_state.get()
	rlock state.state {
		if state.state.probe_failure.len > 0 {
			return SandboxError{ kind: state.state.probe_failure[0].kind, detail: state.state.probe_failure[0].detail.clone() }
		}
	}
}

fn (host &MockHost) new_sandbox(policy SandboxPolicy) !Entity {
	host.record_policy(&policy)
	return host.handle()
}

fn (host &MockHost) begin_sandbox_wrap(sandbox Entity, invocation Invocation) !Entity {
	consume_mock_sandbox(sandbox)
	{
		state := host.shared_state.get()
		lock state.state {
			state.state.wrap_input << invocation
		}
	}
	return host.handle()
}

fn consume_mock_sandbox(sandbox Entity) {
	assert sandbox.id() > 0
}

fn (host &MockHost) poll_sandbox_wrap(_ &Entity) !WrappedInvocationPoll {
	state := host.shared_state.get()
	lock state.state {
		if state.state.wrap_failure { return error('wrap failed') }
		if !state.state.wrap_ready { return WrappedInvocationPoll{} }
		assert state.state.wrapped.len == 1
		return WrappedInvocationPoll{ ready: true, values: [state.state.wrapped.pop()] }
	}
}

fn (host &MockHost) drop_sandbox_background(sandbox Entity) {
	assert sandbox.id() > 0
	state := host.shared_state.get()
	lock state.state {
		state.state.sandbox_drops++
	}
}

fn (host &MockHost) new_markdown(text string, registry Entity) Entity {
	assert registry.id() > 0
	value := host.handle()
	state := host.shared_state.get()
	lock state.state {
		state.state.markdown[value.id()] = text
	}
	return value
}

fn (host &MockHost) replace_markdown(markdown &Entity, text string) {
	state := host.shared_state.get()
	lock state.state {
		state.state.markdown[markdown.id()] = text
	}
}

fn (host &MockHost) wait_completed(_ &Entity) Entity { return host.handle() }

fn (host &MockHost) poll_completed(_ &Entity) !ProcessExitPoll {
	state := host.shared_state.get()
	rlock state.state {
		return ProcessExitPoll{ ready: state.state.completion_ready, values: state.state.statuses.clone() }
	}
}

fn cancel_mock_completion(owners &arc.Arc[SharedMockState], id u64) {
	state := owners.get()
	lock state.state {
		for index in 0 .. state.state.completions.len {
			if state.state.completions[index].id == id {
				state.state.completions.delete(index)
				break
			}
		}
	}
}

fn (host &MockHost) spawn_completion(task CompletionTask) Entity {
	owners := host.shared_state.clone()
	counter := host.dropped.clone()
	mut id := u64(0)
	{
		state := host.shared_state.get()
		lock state.state {
			id = state.state.next_id
			state.state.next_id++
			state.state.completions << QueuedCompletion{ id: id, task: task }
		}
	}
	return entity(id, fn [owners, counter] (value u64) {
		cancel_mock_completion(&owners, value)
		counter.add(1)
	})
}

fn (host &MockHost) take_completion() CompletionTask {
	state := host.shared_state.get()
	lock state.state {
		return state.state.completions.pop().task
	}
}

fn (host &MockHost) register_release(_ &Entity, _ ReleaseHandler) {
	state := host.shared_state.get()
	lock state.state {
		state.state.release_hooks++
	}
}

fn (host &MockHost) update_terminal(owner &WeakEntity, update CompletionUpdate) bool {
	retained := owner.upgrade() or { return false }
	assert retained.id() == owner.id
	state := host.shared_state.get()
	lock state.state {
		state.state.updates << update
	}
	return true
}

fn (host &MockHost) take_update() CompletionUpdate {
	state := host.shared_state.get()
	lock state.state {
		return state.state.updates.pop()
	}
}

fn (host &MockHost) kill_active_task(_ &Entity) {
	state := host.shared_state.get()
	lock state.state {
		state.state.kills++
	}
}

fn (host &MockHost) terminal_content(terminal &Entity) string {
	state := host.shared_state.get()
	rlock state.state {
		return state.state.contents[terminal.id()].clone()
	}
}

fn (host &MockHost) terminal_lines(_ &Entity) int {
	state := host.shared_state.get()
	rlock state.state {
		return state.state.line_count
	}
}

fn (host &MockHost) write_output(terminal &Entity, data &[]u8) {
	state := host.shared_state.get()
	lock state.state {
		state.state.writes++
		state.state.contents[terminal.id()] += data.bytestr()
	}
}

fn (host &MockHost) replace_output(terminal &Entity, data &[]u8) ! {
	state := host.shared_state.get()
	lock state.state {
		if state.state.replace_failure { return error('replace refused') }
		state.state.replacements++
		state.state.contents[terminal.id()] = data.bytestr()
	}
}

fn (host &MockHost) shrink_to_used(_ &Entity) {
	state := host.shared_state.get()
	lock state.state {
		state.state.shrinks++
	}
}

fn (host &MockHost) release_pty_resources(_ &Entity) {
	state := host.shared_state.get()
	lock state.state {
		state.state.releases++
	}
}

fn (_ &MockHost) update_metadata(current &[]Metadata, patch Patch[Metadata]) []Metadata {
	return match patch.kind {
		.undefined { current.clone() }
		.null_value { []Metadata{} }
		.value { patch.values.clone() }
	}
}

fn (host &MockHost) notify(_ &WeakEntity) {
	state := host.shared_state.get()
	lock state.state {
		state.state.notifications++
	}
}

fn (host &MockHost) signal_name(signal int) ?string {
	state := host.shared_state.get()
	rlock state.state {
		if signal in state.state.signal_names { return state.state.signal_names[signal].clone() }
		return none
	}
}

fn (host &MockHost) begin_directory_environment(_ &Entity, directory string) !Entity {
	{
		state := host.shared_state.get()
		lock state.state {
			state.state.directories << directory
		}
	}
	return host.handle()
}

fn (host &MockHost) poll_environment(_ &Entity) !EnvironmentPoll {
	state := host.shared_state.get()
	rlock state.state {
		if state.state.env_failure { return error('environment failed') }
		return EnvironmentPoll{ ready: state.state.env_ready, values: [state.state.environment.clone()] }
	}
}

fn (host &MockHost) remote_system_shell(_ &Entity) ?string {
	state := host.shared_state.get()
	rlock state.state {
		return state.state.remote_shell
	}
}

fn (_ &MockHost) default_system_shell_preferring_bash() string { return '/bin/bash' }

fn (host &MockHost) project_is_windows(_ &Entity) bool {
	state := host.shared_state.get()
	rlock state.state {
		return state.state.windows
	}
}

fn (host &MockHost) build_shell(shell string, windows bool, redirect bool, command string, args []string) ShellInvocation {
	state := host.shared_state.get()
	lock state.state {
		state.state.shells << ShellRecord{ shell: shell, windows: windows, redirect: redirect, command: command, args: args }
	}
	return ShellInvocation{ program: 'built-shell', args: ['built-command'] }
}

fn (host &MockHost) begin_terminal(_ &Entity, specification SpawnInTerminal) !Entity {
	{
		state := host.shared_state.get()
		lock state.state {
			state.state.spawns << specification
		}
	}
	return host.handle()
}

fn (host &MockHost) poll_terminal(_ &Entity) !EntityPoll {
	{
		state := host.shared_state.get()
		rlock state.state {
			if !state.state.terminal_ready { return EntityPoll{} }
		}
	}
	return EntityPoll{ ready: true, values: [host.handle()] }
}

fn (host &MockHost) log_warning(message string) {
	state := host.shared_state.get()
	lock state.state {
		state.state.warnings << message
	}
}

fn make_display(host &MockHost, owner &Entity, label ?string, limit ?u64) Terminal {
	return new_display('display', label, '/work', limit, host.handle(), host.handle(), owner, host.clone())
}

fn set_contents(host &MockHost, terminal &Terminal, text string) {
	state := host.shared_state.get()
	lock state.state {
		state.state.contents[terminal.renderer.id()] = text
	}
}

fn test_sandbox_failure_messages_and_platform_docs_are_structured() {
	missing := sandbox_creation_error(&SandboxError{ kind: .bwrap_not_found })
	assert missing.kind == .bwrap_not_found && missing.user_facing_message().contains('Install Bubblewrap')
	assert missing.docs_section(.unix) == 'installing-bubblewrap'
	setuid := sandbox_creation_error(&SandboxError{ kind: .bwrap_setuid_rejected })
	assert setuid.docs_section(.windows) == 'installing-bubblewrap'
	probe := SandboxCreationError{ kind: .sandbox_probe_failed }
	assert probe.docs_section(.unix) == 'installing-bubblewrap-ubuntu'
	other := sandbox_creation_error(&SandboxError{ kind: .other, detail: 'native failure' })
	assert other.user_facing_message() == 'native failure'
	assert other.docs_section(.windows) == 'windows' && other.docs_section(.unix) == 'linux'
	assert SandboxNotAppliedReason{ kind: .creation_failed, error: other }.serialized_variant() == 'ErrorLinuxWsl'
}

fn test_policy_reverifies_grants_deduplicates_and_keeps_protection_best_effort() {
	host := new_mock()
	{
		state := host.shared_state.get()
		lock state.state {
			state.state.bad_paths = ['/missing']
			state.state.canonical['/alias'] = '/root'
		}
	}
	wrap := SandboxWrap{
		writable_paths:    ['/alias', '/root/sub']
		extra_write_paths: [GrantedWritePath{ requested: '/grant', resolved: '/approved' }]
		protected_paths:   ['/root/.git', '/missing']
		network:           SandboxNetworkAccess{
			kind:     .restricted
			patterns: [
				'example.org',
				'*.example.net',
			]
		}
	}
	policy := wrap.to_policy(host.clone()) or { panic(err) }
	assert policy.fs.writable_paths.len == 2
	assert policy.fs.writable_paths[0].canonical == '/approved' && policy.fs.writable_paths[1].canonical == '/root'
	assert policy.fs.protected_paths.len == 1 && policy.network.allow_system_network_services
	assert policy.network.allowed_domains == ['example.org', '*.example.net']
	state := host.shared_state.get()
	rlock state.state {
		assert state.state.reopened == ['/grant:/approved']
		assert '/grant' !in state.state.captured
	}
}

fn test_policy_fails_closed_on_uncapturable_write_or_changed_grant() {
	host := new_mock()
	{
		state := host.shared_state.get()
		lock state.state {
			state.state.bad_paths = ['/absent']
		}
	}
	SandboxWrap{ writable_paths: ['/absent'] }.to_policy(host.clone()) or {
		assert err.msg().contains('cannot capture writable sandbox path')
		verify_changed_grant(&host)
		return
	}
	assert false
}

fn verify_changed_grant(host &MockHost) {
	{
		state := host.shared_state.get()
		lock state.state {
			state.state.bad_reopen = true
		}
	}
	grant := GrantedWritePath{ requested: '/request', resolved: '/approved' }
	SandboxWrap{ extra_write_paths: [grant.clone()] }.to_policy(host.clone()) or {
		assert err.msg().contains('cannot re-verify approved sandbox write grant')
		assert granted_write_path_to_location_or_log(&grant, host.clone()) == none
		state := host.shared_state.get()
		rlock state.state {
			assert state.state.warnings.len == 1
			assert state.state.warnings[0].contains('canonical target changed')
		}
		return
	}
	assert false
}

fn test_unrestricted_policy_ignores_write_grants_and_probe_errors_are_mapped() {
	host := new_mock()
	{
		state := host.shared_state.get()
		lock state.state {
			state.state.bad_paths = ['/absent']
			state.state.bad_reopen = true
			state.state.probe_failure = [SandboxError{ kind: .bwrap_setuid_rejected }]
		}
	}
	wrap := SandboxWrap{ allow_fs_write: true, writable_paths: ['/absent'], extra_write_paths: [GrantedWritePath{ requested: '/grant', resolved: '/old' }], network: SandboxNetworkAccess{ kind: .all } }
	policy := wrap.to_policy(host.clone()) or { panic(err) }
	assert policy.fs.unrestricted && policy.fs.writable_paths.len == 0 && policy.network.kind == .unrestricted
	wrap.can_create_sandbox(host.clone()) or {
		assert err is SandboxCreationError
		if err is SandboxCreationError {
			assert err.kind == .setuid_rejected
		}
		state := host.shared_state.get()
		rlock state.state {
			assert state.state.captured.len == 0 && state.state.reopened.len == 0
		}
		return
	}
	assert false
}

fn test_prepare_wrap_preserves_no_sandbox_and_owned_async_completion() {
	host := new_mock()
	mut direct := prepare_sandbox_wrap('cmd', ['arg'], '/work', [], {
		'A': 'B'
	}, host.clone())
	plain := direct.poll() or { panic(err) }
	assert plain.ready && plain.values[0].program == 'cmd' && plain.values[0].sandbox.len == 0
	mut task := prepare_sandbox_wrap('cmd', ['arg'], '/work', [SandboxWrap{}], {
		'A': 'B'
	}, host.clone())
	assert !(task.poll() or { panic(err) }).ready
	assert task.sandbox.len == 1 && task.request.len == 1
	weak := task.sandbox[0].owner.downgrade()
	{
		state := host.shared_state.get()
		lock state.state {
			state.state.wrap_ready = true
			state.state.wrapped = [Invocation{
				program: 'sandbox'
				args:    ['cmd']
				env:     {
					'PROXY': 'local'
				}
			}]
		}
	}
	result := task.poll() or { panic(err) }
	assert result.ready && result.values[0].program == 'sandbox'
	assert result.values[0].sandbox.len == 1 && result.values[0].env['PROXY'] == 'local'
	assert task.sandbox.len == 0 && task.request.len == 0
	consume_prepared(result)
	assert weak.upgrade() == none
}

fn consume_prepared(value PreparedCommandPoll) {
	assert value.ready
}

fn test_prepare_failure_releases_pending_sandbox_and_request() {
	host := new_mock()
	mut task := prepare_sandbox_wrap('cmd', [], none, [SandboxWrap{}], {}, host.clone())
	assert !(task.poll() or { panic(err) }).ready
	weak := task.sandbox[0].owner.downgrade()
	{
		state := host.shared_state.get()
		lock state.state {
			state.state.wrap_failure = true
		}
	}
	task.poll() or {
		assert err.msg() == 'wrap failed'
		assert weak.upgrade() == none
		assert task.request.len == 0
		return
	}
	assert false
}

fn test_display_patch_distinguishes_missing_null_and_reported_command() {
	host := new_mock()
	owner := host.handle()
	mut terminal := make_display(&host, &owner, 'legacy', none)
	terminal.apply_display_patch(DisplayTerminalPatch{
		command:      Patch[string]{ kind: .value, values: ['reported'] }
		cwd:          Patch[string]{ kind: .value, values: ['/new'] }
		capabilities: Patch[DisplayCapabilities]{ kind: .value, values: [DisplayCapabilities{ cancel_present: true }] }
		output:       Patch[DisplayTerminalOutput]{ kind: .value, values: [DisplayTerminalOutput{ data: 'hello'.bytes() }] }
	}) or { panic(err) }
	assert terminal.can_cancel()
	assert terminal.display[0].command_kind == .reported && terminal.display[0].command_text == ['reported']
	terminal.update_command_label('ignored legacy')
	assert terminal.display[0].command_text == ['reported']
	terminal.apply_display_patch(DisplayTerminalPatch{
		command:      Patch[string]{ kind: .null_value }
		cwd:          Patch[string]{ kind: .null_value }
		capabilities: Patch[DisplayCapabilities]{ kind: .null_value }
		output:       Patch[DisplayTerminalOutput]{ kind: .null_value }
	}) or { panic(err) }
	assert terminal.display[0].command_kind == .reported && terminal.display[0].command_text.len == 0
	assert terminal.working_directory.len == 0 && !terminal.can_cancel()
	assert terminal.current_output().output == ''
	terminal.update_command_label('still ignored')
	state := host.shared_state.get()
	rlock state.state {
		assert state.state.markdown[terminal.command_entity.id()] == '```\nTerminal\n```'
	}
}

fn test_display_completion_refreshes_late_output_without_changing_end_time() {
	host := new_mock()
	owner := host.handle()
	mut terminal := make_display(&host, &owner, none, none)
	first_bytes := 'first'.bytes()
	terminal.append_display_bytes(&first_bytes) or { panic(err) }
	terminal.finish_display(V1ExitStatus{ exit_code: u32(7) })
	assert terminal.cached_output[0].ended_at == 1000
	{
		state := host.shared_state.get()
		lock state.state {
			state.state.clock = 2000
		}
	}
	late_bytes := ' late'.bytes()
	terminal.write_display_output(&late_bytes)
	assert terminal.cached_output[0].content == 'first late' && terminal.cached_output[0].ended_at == 1000
	terminal.finish_display(V1ExitStatus{ exit_code: u32(9) })
	assert terminal.cached_output[0].exit_status.exit_code == ?i64(7)
	terminal.apply_display_patch(DisplayTerminalPatch{ exit_status: Patch[TerminalExitStatus]{ kind: .value, values: [TerminalExitStatus{ exit_code: i64(3) }] } }) or { panic(err) }
	assert terminal.cached_output[0].ended_at == 1000 && terminal.cached_output[0].exit_status.exit_code == ?i64(3)
	terminal.apply_display_patch(DisplayTerminalPatch{ exit_status: Patch[TerminalExitStatus]{ kind: .null_value } }) or { panic(err) }
	assert terminal.cached_output.len == 0
	terminal.apply_display_patch(DisplayTerminalPatch{ exit_status: Patch[TerminalExitStatus]{ kind: .value, values: [TerminalExitStatus{}] } }) or { panic(err) }
	assert terminal.cached_output[0].ended_at == 2000
}

fn test_output_limit_respects_utf8_and_last_complete_line() {
	host := new_mock()
	owner := host.handle()
	mut terminal := make_display(&host, &owner, none, u64(8))
	set_contents(&host, &terminal, 'one\nééé\nlast')
	snapshot := terminal.current_output()
	assert snapshot.output == 'one' && snapshot.truncated
	terminal.output_byte_limit = u64(1)
	set_contents(&host, &terminal, 'éabc')
	assert terminal.current_output().output == ''
	terminal.output_byte_limit = none
	assert terminal.current_output().output == 'éabc'
	assert terminal.to_markdown() == 'Terminal:\n```\néabc\n```\n'
}

fn test_legacy_initialization_is_once_and_does_not_replace_reported_command() {
	host := new_mock()
	owner := host.handle()
	mut terminal := make_display(&host, &owner, none, none)
	terminal.apply_display_patch(DisplayTerminalPatch{ command: Patch[string]{ kind: .value, values: ['reported'] } }) or { panic(err) }
	terminal.initialize_legacy_display('legacy', '/first', u64(8))
	terminal.initialize_legacy_display('second', '/second', u64(1))
	assert terminal.display[0].command_text == ['reported']
	assert terminal.working_directory == ['/first'] && terminal.output_byte_limit == ?u64(8)
	assert !terminal.was_stopped_by_user()
	terminal.stop_by_user()
	assert !terminal.was_stopped_by_user()
}

fn test_process_shared_completion_stops_before_kill_and_tears_down_sandbox() {
	host := new_mock()
	owner := host.handle()
	mut terminal := new_terminal('process', 'run', none, none, host.handle(), host.handle(), [host.handle()], &owner, host.clone())
	first := terminal.wait_for_exit() or { panic(err) }
	second := terminal.wait_for_exit() or { panic(err) }
	assert arc.ptr_eq(&first.state, &second.state) && !first.poll().ready
	terminal.stop_by_user()
	assert terminal.was_stopped_by_user()
	set_contents(&host, &terminal, 'done')
	{
		state := host.shared_state.get()
		lock state.state {
			state.state.completion_ready = true
			state.state.statuses = [OsExitStatus{ exit_code: 5 }]
		}
	}
	mut completion := host.take_completion()
	assert completion.poll() or { panic(err) }
	update := host.take_update()
	update.apply(mut terminal)
	assert first.poll().values[0].exit_code == ?i64(5) && second.poll().ready
	assert terminal.current_output().output == 'done' && terminal.sandboxes.len == 0
	ReleaseHandler{}.handle(mut terminal)
	state := host.shared_state.get()
	rlock state.state {
		assert state.state.kills == 1 && state.state.releases == 1 && state.state.sandbox_drops == 1 && state.state.release_hooks == 1
	}
}

fn test_process_rejects_display_patch_and_display_rejects_process_wait() {
	host := new_mock()
	owner := host.handle()
	mut process := new_terminal('process', 'run', none, none, host.handle(), host.handle(), [], &owner, host.clone())
	process.apply_display_patch(DisplayTerminalPatch{}) or { assert err.msg() == 'Cannot patch a client-owned terminal' }
	bytes := 'x'.bytes()
	process.append_display_bytes(&bytes) or { assert err.msg() == 'Cannot patch a client-owned terminal' }
	process.write_display_output(&bytes)
	display := make_display(&host, &owner, none, none)
	display.wait_for_exit() or {
		assert err.msg().contains('no client-owned process')
		return
	}
	assert false
}

fn test_patch_replacement_failure_prevents_other_fields_from_changing() {
	host := new_mock()
	owner := host.handle()
	mut terminal := make_display(&host, &owner, 'old', none)
	{
		state := host.shared_state.get()
		lock state.state {
			state.state.replace_failure = true
		}
	}
	terminal.apply_display_patch(DisplayTerminalPatch{
		command: Patch[string]{ kind: .value, values: ['new'] }
		output:  Patch[DisplayTerminalOutput]{ kind: .null_value }
	}) or {
		assert err.msg() == 'replace refused' && terminal.display[0].command_text == ['old']
		return
	}
	assert false
}

fn test_exit_status_signal_and_success_fallbacks_match_platform() {
	host := new_mock()
	{
		state := host.shared_state.get()
		lock state.state {
			state.state.signal_names[15] = 'Terminated'
		}
	}
	code, signal := transform_exit_status(OsExitStatus{ signal: 15 }, host.clone())
	assert code == 1 && signal == ?string('Terminated')
	missing_code, missing_name := transform_exit_status(OsExitStatus{ exit_code: 9, signal: 99 }, host.clone())
	assert missing_code == 9 && missing_name == ?string('Signal 99')
	{
		state := host.shared_state.get()
		lock state.state {
			state.state.platform = .windows
		}
	}
	windows_code, windows_signal := transform_exit_status(OsExitStatus{ signal: 15, success: true }, host.clone())
	assert windows_code == 0 && windows_signal == none
	failed, _ := transform_exit_status(OsExitStatus{}, host.clone())
	assert failed == 1
}

fn test_terminal_creation_awaits_environment_and_spawn_and_preserves_env_precedence() {
	host := new_mock()
	project := host.handle()
	args := ['--one']
	mut task := create_terminal_entity('tool', &args, [
		EnvVar{ key: 'PAGER', value: 'explicit' },
		EnvVar{ key: 'CUSTOM', value: 'yes' },
	], '/work', &project, host.clone())
	assert !(task.poll() or { panic(err) }).ready
	{
		state := host.shared_state.get()
		lock state.state {
			state.state.env_ready = true
			state.state.environment = {
				'BASE':      'ok'
				'GIT_PAGER': 'less'
			}
			state.state.remote_shell = '/remote/sh'
			state.state.windows = true
		}
	}
	assert !(task.poll() or { panic(err) }).ready
	{
		state := host.shared_state.get()
		rlock state.state {
			assert state.state.directories == ['/work']
			assert state.state.shells[0].shell == '/remote/sh' && state.state.shells[0].windows && state.state.shells[0].redirect
			assert state.state.shells[0].command == 'tool' && state.state.shells[0].args == ['--one']
			assert state.state.spawns[0].command == 'built-shell'
			assert state.state.spawns[0].env['GIT_PAGER'] == 'cat' && state.state.spawns[0].env['PAGER'] == 'explicit'
			assert state.state.spawns[0].env['BASE'] == 'ok' && state.state.spawns[0].env['CUSTOM'] == 'yes'
		}
	}
	{
		state := host.shared_state.get()
		lock state.state {
			state.state.terminal_ready = true
		}
	}
	result := task.poll() or { panic(err) }
	assert result.ready && result.values.len == 1 && task.request.len == 0
}

fn test_failed_directory_environment_uses_defaults_and_system_shell() {
	host := new_mock()
	project := host.handle()
	args := []string{}
	mut task := create_terminal_entity('tool', &args, [], '/work', &project, host.clone())
	assert !(task.poll() or { panic(err) }).ready
	{
		state := host.shared_state.get()
		lock state.state {
			state.state.env_failure = true
			state.state.terminal_ready = true
		}
	}
	assert (task.poll() or { panic(err) }).ready
	state := host.shared_state.get()
	rlock state.state {
		assert state.state.shells[0].shell == '/bin/bash'
		assert state.state.spawns[0].env == {
			'PAGER':     ''
			'GIT_PAGER': 'cat'
		}
	}
}
