// vtest vflags: -ownership -enable-globals -gc none -no-skip-unused
module contextservermodal

import sync.arc

__global resource_releases int
fn release_native(_ u64) { resource_releases++ }

struct Fixture {
mut:
	serial u64 = 20
	editors map[u64]string
	options map[u64]EditorOptions
	settings_values map[string]ContextServerSettings
	senders []WaitSender
	confirmations []ConfirmationTask
	modals []ConfigureContextServerModal
	events []string
	status ServerStatus
	has_status bool
	timed_out bool
	wakes int
	existing bool
	descriptor bool
	installed InstallationResolution
	schema_failure bool
	validation_failure bool
}
fn (mut f Fixture) token() arc.Arc[Resource] { f.serial++; return resource(f.serial, release_native) }
fn (mut f Fixture) new_editor(text string, options EditorOptions) arc.Arc[Resource] {
	owner := f.token()
	f.editors[owner.get().id] = text
	f.options[owner.get().id] = options
	return owner
}
fn (mut f Fixture) editor_text(editor &Resource) string { return f.editors[editor.id].clone() }
fn (mut f Fixture) editor_focus(editor &Resource) u64 { return editor.id }
fn (mut f Fixture) new_focus() u64 { f.serial++; return f.serial }
fn (mut f Fixture) focus(id u64) { f.events << 'focus:${id}' }
fn (mut f Fixture) compile_schema(_ &string) !arc.Arc[Resource] { if f.schema_failure { return error('bad schema') }; return f.token() }
fn (mut f Fixture) validate_schema(_ &Resource, _ &string) ! { if f.validation_failure { return error('invalid settings') } }
fn (mut f Fixture) jsonc_language(_ &Resource) !string { return 'jsonc' }
fn (mut f Fixture) configuration(id &string) ?ContextServerSettings { if *id !in f.settings_values { return none }; return f.settings_values[*id].clone() }
fn (mut f Fixture) has_descriptor(_ &string) bool { return f.descriptor }
fn (mut f Fixture) repository_for_server(_ &string) ?string { return 'https://example.test/repo' }
fn (mut f Fixture) resolve_extension(_ &string, _ &Resource) !InstallationResolution { return InstallationResolution{ available: f.installed.available, installation: f.installed.installation.clone() } }
fn (mut f Fixture) store_for_workspace(_ &Resource) arc.Arc[Resource] { return f.token() }
fn (mut f Fixture) new_modal_identity() arc.Arc[Resource] { return f.token() }
fn (mut f Fixture) toggle_modal(modal ConfigureContextServerModal) { f.modals << modal }
fn (mut f Fixture) status_for_server(_ &Resource, _ &string) ?ServerStatus { if f.has_status { return f.status.clone() }; return none }
fn (mut f Fixture) server_exists(_ &Resource, _ &string) bool { return f.existing }
fn (mut f Fixture) stop_server(_ &Resource, id &string) ! { f.events << 'stop:${*id}' }
fn (mut f Fixture) start_server(_ &Resource, id &string) { f.events << 'start:${*id}' }
fn (mut f Fixture) authenticate_server(_ &Resource, id &string) ! { f.events << 'authenticate:${*id}' }
fn (mut f Fixture) submit_secret(_ &Resource, id &string, secret string) ! { f.events << 'secret:${*id}:${secret}' }
fn (mut f Fixture) write_configuration(_ &Resource, original_id ?string, output ServerOutput) {
	if id := original_id { if id != output.id { f.settings_values.delete(id) } }
	f.events << 'write:${output.id}'
	f.settings_values[output.id] = output.settings
}
fn (mut f Fixture) subscribe_wait(_ &Resource, sender WaitSender) arc.Arc[Resource] { f.events << 'subscribe_wait'; f.senders << sender; return f.token() }
fn (mut f Fixture) start_timer(seconds u64) arc.Arc[Resource] { assert seconds == 120; f.events << 'timer'; return f.token() }
fn (mut f Fixture) timer_fired(_ &Resource) bool { return f.timed_out }
fn (mut f Fixture) register_wait_wake(_ &Resource, _ &Resource) { f.wakes++ }
fn (mut f Fixture) schedule_confirmation(task ConfirmationTask) { f.events << 'schedule'; f.confirmations << task }
fn (mut f Fixture) deliver_wait_outcome(_ &Resource, server_id string, outcome WaitOutcome) { f.events << 'outcome:${server_id}:${outcome.ok}' }
fn (mut f Fixture) subscribe_auth(_ &Resource, modal arc.Weak[Resource], id string) arc.Arc[Resource] {
	if mut owner := modal.upgrade() { owner.drop() } else { panic('dead modal') }
	f.events << 'subscribe_auth:${id}'
	return f.token()
}
fn (mut f Fixture) notify(_ u64) { f.events << 'notify' }
fn (mut f Fixture) dismiss(_ u64) { f.events << 'dismiss' }
fn (mut f Fixture) toast(_ &Resource, text string, _ &string, _ &string) { f.events << text }
fn (mut f Fixture) log_error(message string) { f.events << 'error:${message}' }
fn (mut f Fixture) open_url(url &string) { f.events << 'open:${*url}' }

fn modal_for(workspace &arc.Arc[Resource], mut host Fixture) ConfigureContextServerModal {
	identity := host.token()
	store := host.token()
	source := source_from_target(ConfigurationTarget{ kind: .existing, id: 'new', command: ContextServerCommand{ path: 'server', args: ['--stdio'] } }, 'jsonc', mut host)
	secret := host.new_editor('', EditorOptions{ single_line: true, masked: true })
	return ConfigureContextServerModal{ identity: identity, context_server_store: store, workspace: workspace.downgrade(), source: source, original_server_id: 'old', secret_editor: secret }
}

fn test_local_and_remote_jsonc_round_trips_and_preserves_oauth() {
	input := context_server_input(LocalInput{ id: 'local', command: ContextServerCommand{ path: 'C:\\tools\\mcp', args: ['a', '"quoted"'], env: { 'TOKEN': 'secret' } } })
	parsed := parse_input(&input) or { panic(err) }
	assert parsed.id == 'local' && parsed.command.path == 'C:\\tools\\mcp'
	assert parsed.command.args == ['a', '"quoted"'] && parsed.command.env['TOKEN'] == 'secret'
	remote := context_server_http_input(HttpInput{ id: 'remote', url: 'https://example.test/mcp', headers: { 'Authorization': 'Bearer abc', 'X-Other': 'v' }, oauth: OAuthClientSettings{ client_id: 'client', client_secret: 's' } })
	value := parse_http_input(&remote) or { panic(err) }
	assert value.id == 'remote' && value.headers['Authorization'] == 'Bearer abc'
	if oauth := value.oauth { assert oauth.client_id == 'client' && (oauth.client_secret or { '' }) == 's' } else { assert false }
}

fn test_parser_rejects_wrong_cardinality_and_types_and_handles_commented_urls() {
	text := '{/* comment */"one":{"url":"https://example.test/a//b", "headers":{},},}'
	parsed := parse_http_input(&text) or { panic(err) }
	assert parsed.url == 'https://example.test/a//b'
	for invalid in ['{}','{"a":{"url":"u"},"b":{"url":"v"}}','{"a":{"url":17}}','{"a":{"url":"x","headers":{"k":42}}}'] {
		if _ := parse_http_input(&invalid) { assert false } else { assert err.msg().len > 0 }
	}
	bad := '{"x":{"command":1}}'
	if _ := parse_input(&bad) { assert false } else { assert err.msg().contains('string') }
	unterminated := '{/* no end'
	if _ := parse_jsonc(&unterminated) { assert false } else { assert err.msg().contains('Unterminated') }
}

fn test_extension_validation_and_editor_configuration() {
	mut host := Fixture{}
	source := source_from_target(ConfigurationTarget{ kind: .extension, id: 'ext', installation: Installation{ settings_schema: '{}', installation_instructions: 'Install me', default_settings: '{"x":1}' } }, 'jsonc', mut host)
	assert source.has_configuration_options()
	assert host.options[source.editor[0].get().id].minimum_lines == 4
	assert host.options[source.editor[0].get().id].maximum_lines == 16
	assert !host.options[source.editor[0].get().id].show_gutter
	assert host.options[source.editor[0].get().id].language == 'jsonc'
	out := source.output(mut host) or { panic(err) }
	assert out.settings.kind == .extension && out.settings.extension_json.contains('"x":1')
	host.validation_failure = true
	if _ := source.output(mut host) { assert false } else { assert err.msg() == 'invalid settings' }
	empty := source_from_target(ConfigurationTarget{ kind: .extension, id: 'empty' }, '', mut host)
	assert !empty.has_configuration_options()
	if _ := empty.output(mut host) { assert false } else { assert err.msg() == 'No output available' }
}

fn test_wait_first_terminal_event_wins_filters_server_and_releases_subscription_and_timer() {
	mut host := Fixture{}
	store := resource(1, release_native)
	mut task := wait_for_context_server(&store, 'one', mut host)
	start := resource_releases
	host.senders[0].on_event(&StatusEvent{ server_id: 'other', status: ServerStatus{ kind: .running } })
	assert task.poll(mut host) == none && host.wakes == 1
	host.senders[0].on_event(&StatusEvent{ server_id: 'one', status: ServerStatus{ kind: .starting } })
	host.senders[0].on_event(&StatusEvent{ server_id: 'one', status: ServerStatus{ kind: .auth_required } })
	host.senders[0].on_event(&StatusEvent{ server_id: 'one', status: ServerStatus{ kind: .error, error_message: 'late' } })
	out := task.poll(mut host) or { panic('not ready') }
	assert out.ok && out.status.kind == .auth_required
	assert resource_releases == start + 2
}

fn test_wait_timeout_sender_drop_and_pending_task_drop() {
	mut host := Fixture{ timed_out: true }
	store := resource(1, release_native)
	mut task := wait_for_context_server(&store, 'target', mut host)
	out := task.poll(mut host) or { panic('no timeout') }
	assert !out.ok && out.error_message.contains('`target`')
	host.timed_out = false
	mut dropped := wait_for_context_server(&store, 'drop', mut host)
	mut sender := host.senders.pop()
	sender.drop()
	closed := dropped.poll(mut host) or { panic('no close') }
	assert closed.error_message == 'Context server store was dropped'
	start := resource_releases
	{ pending := wait_for_context_server(&store, 'cancel', mut host); assert !pending.finished }
	assert resource_releases == start + 2
}

fn test_confirm_renames_after_subscribing_and_restarts_unchanged_settings() {
	mut host := Fixture{ existing: true }
	workspace := resource(1, release_native)
	mut modal := modal_for(&workspace, mut host)
	host.settings_values['old'] = ContextServerSettings{}
	modal.confirm(mut host)
	assert modal.state.kind == .waiting
	assert host.events[..5] == ['stop:new','subscribe_wait','timer','schedule','write:new']
	assert 'old' !in host.settings_values && 'new' in host.settings_values
	count := host.events.len
	modal.confirm(mut host)
	assert host.events.len == count
	modal.state = State{}
	modal.confirm(mut host)
	assert host.events.last() == 'start:new'
}

fn test_authentication_transitions_filter_events_and_client_secret_is_not_trimmed() {
	mut host := Fixture{}
	workspace := resource(1, release_native)
	mut modal := modal_for(&workspace, mut host)
	modal.authenticate('new', mut host)
	assert modal.state.kind == .authenticating
	modal.on_auth_status(&StatusEvent{ server_id: 'other', status: ServerStatus{ kind: .running } }, mut host)
	assert modal.state.kind == .authenticating
	modal.on_auth_status(&StatusEvent{ server_id: 'new', status: ServerStatus{ kind: .client_secret_required, error_message: 'retry' } }, mut host)
	assert modal.state.kind == .client_secret_required
	assert modal.auth_subscription.len == 0
	host.editors[modal.secret_editor.get().id] = ' secret '
	modal.submit_client_secret('new', mut host)
	assert 'secret:new: secret ' in host.events
	modal.on_auth_status(&StatusEvent{ server_id: 'new', status: ServerStatus{ kind: .running } }, mut host)
	assert modal.state.kind == .idle && host.events.last() == 'dismiss'
	assert 'new configured successfully.' in host.events
}

fn test_render_busy_footer_extension_header_and_markdown_style() {
	mut host := Fixture{}
	workspace := resource(1, release_native)
	mut modal := modal_for(&workspace, mut host)
	modal.state = State{ kind: .waiting }
	footer := modal.render_modal_footer(mut host)
	assert footer.children[1].children[1].disabled
	assert modal.render_modal_header().text == 'Configure MCP Server'
	style := default_markdown_style(&Theme{ ui_font_family: 'UI', xsmall_rems: 0.75, text_muted: 'gray' })
	assert style.font_family == 'UI' && style.link_background_opacity == 0.025 && style.link_underline_thickness == 1
	root := modal.render(&Theme{}, mut host)
	assert root.children[0].id == 'configure-context-server'
}

fn test_show_existing_missing_and_extension_descriptor_fallback() {
	mut host := Fixture{}
	workspace := resource(1, release_native)
	if _ := show_modal_for_existing_server('missing', resource(2, release_native), workspace.downgrade()).run(mut host) { assert false } else { assert err.msg() == 'Context server not found' }
	host.descriptor = true
	show_modal_for_existing_server('extension', resource(3, release_native), workspace.downgrade()).run(mut host) or { panic(err) }
	assert host.modals.len == 1
	assert host.modals[0].source.kind == .extension
	assert !host.modals[0].source.has_configuration_options()
	assert host.options[host.modals[0].secret_editor.get().id].masked
}

fn test_abandoned_show_and_resolution_captures_release_shared_owners() {
	workspace := resource(1, release_native)
	registry := resource(2, release_native)
	{
		task := show_modal(ConfigurationTarget{ id: 'local'.to_owned() }, registry.clone(), workspace.downgrade())
		assert task.registry.strong_count() == 2
	}
	assert registry.strong_count() == 1
	{
		task := resolve_context_server_extension('ext'.to_owned(), workspace.clone())
		assert task.workspace.strong_count() == 2
	}
	assert workspace.strong_count() == 1
}
