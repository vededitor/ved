// SPDX-License-Identifier: GPL-3.0-or-later
module contextserverstore

import modules.llm.chatcompletion
import modules.agent.contextserveroauth as oauth
import sync.arc

struct FixtureCapture implements Owned {
	id     u64
	arcs   []arc.Arc[contextserverstore.Resource]
	unique []Resource
	http   []HttpSpec
	stdio  []StdioSpec
}

__global (
	f_jobs                 []Job
	f_job_ids              []u64
	f_detached             []Task
	f_specs                []SubscriptionSpec
	f_spec_ids             []u64
	f_captures             []FixtureCapture
	f_next                 u64
	f_allocated            []u64
	f_releases             map[u64]int
	f_ai_disabled          bool
	f_worktrees            []WorktreeInfo
	f_user_settings        []NamedSettings
	f_tree_settings        map[u64][]NamedSettings
	f_registry_ids         []string
	f_descriptor_names     map[u64]string
	f_future_names         map[u64]string
	f_command_polls        map[u64]int
	f_command_delays       map[string]int
	f_command_errors       map[string]string
	f_started_commands     []string
	f_expected_starts      int
	f_time                 u64
	f_tick                 u64
	f_events               []Event
	f_actions              []string
	f_starts               []string
	f_stops                []string
	f_stdio_directories    []string
	f_created_timeouts     []u64
	f_start_error          string
	f_challenge            bool
	f_watch                bool
	f_shutdown_challenge   bool
	f_discovery_available  bool
	f_discovery_error      string
	f_credential_values    map[string]Credential
	f_encoded_sessions     map[string]oauth.OAuthSession
	f_write_error          bool
	f_exchange_error       string
	f_callback_mismatch    bool
	f_open_urls            []string
	f_registration_secrets []string
	f_refresh              []oauth.OAuthSession
	f_drop_on_wait         []arc.Arc[contextserverstore.StoreCell]
)

fn fixture_reset() {
	for f_events.len > 0 {
		event := f_events.pop()
		drop_owned(event)
	}
	assert f_drop_on_wait.len == 0
	assert f_jobs.len == 0
	assert f_specs.len == 0
	assert f_captures.len == 0
	assert f_detached.len == 0
	f_next = 100
	f_allocated = []u64{}
	f_releases = map[u64]int{}
	f_ai_disabled = false
	for f_worktrees.len > 0 {
		worktree := f_worktrees.pop()
		drop_owned(worktree)
	}
	f_user_settings = []NamedSettings{}
	f_tree_settings = map[u64][]NamedSettings{}
	f_registry_ids = []string{}
	f_descriptor_names = map[u64]string{}
	f_future_names = map[u64]string{}
	f_command_polls = map[u64]int{}
	f_command_delays = map[string]int{}
	f_command_errors = map[string]string{}
	f_started_commands = []string{}
	f_expected_starts = 0
	f_time = 0
	f_tick = 1000
	f_actions = []string{}
	f_starts = []string{}
	f_stops = []string{}
	f_stdio_directories = []string{}
	f_created_timeouts = []u64{}
	f_start_error = ''
	f_challenge = false
	f_watch = false
	f_shutdown_challenge = false
	f_discovery_available = true
	f_discovery_error = ''
	f_credential_values = map[string]Credential{}
	f_encoded_sessions = map[string]oauth.OAuthSession{}
	f_write_error = false
	f_exchange_error = ''
	f_callback_mismatch = false
	f_open_urls = []string{}
	f_registration_secrets = []string{}
	f_refresh = []oauth.OAuthSession{}
}

fn fixture_release(id u64) {
	f_releases[id] = (f_releases[id] or { 0 }) + 1
	mut removed_jobs := []Job{}
	mut jobs := []Job{}
	mut job_ids := []u64{}
	for f_jobs.len > 0 {
		job := f_jobs.pop()
		job_id := f_job_ids.pop()
		if job_id == id {
			removed_jobs << job
		} else {
			jobs << job
			job_ids << job_id
		}
	}
	for jobs.len > 0 {
		f_jobs << jobs.pop()
		f_job_ids << job_ids.pop()
	}
	drop_owned(removed_jobs)
	mut removed_specs := []SubscriptionSpec{}
	mut specs := []SubscriptionSpec{}
	mut spec_ids := []u64{}
	for f_specs.len > 0 {
		spec := f_specs.pop()
		spec_id := f_spec_ids.pop()
		if spec_id == id {
			removed_specs << spec
		} else {
			specs << spec
			spec_ids << spec_id
		}
	}
	for specs.len > 0 {
		f_specs << specs.pop()
		f_spec_ids << spec_ids.pop()
	}
	drop_owned(removed_specs)
	mut captures := []FixtureCapture{}
	mut removed := []FixtureCapture{}
	for f_captures.len > 0 {
		capture := f_captures.pop()
		if capture.id == id { removed << capture } else { captures << capture }
	}
	for captures.len > 0 { f_captures << captures.pop() }
	drop_owned(removed)
}

fn fixture_resource() Resource {
	f_next++
	f_allocated << f_next
	return Resource{ id: f_next, release: fixture_release }
}

fn fixture_arc() arc.Arc[contextserverstore.Resource] { return arc.new(fixture_resource()) }

fn fixture_id() u64 { return 42 }

fn fixture_ai() bool { return f_ai_disabled }

fn fixture_trees(_ &Resource) []WorktreeInfo { return f_worktrees.clone() }

fn fixture_settings(id ?u64) []NamedSettings {
	if value := id {
		if entries := f_tree_settings[value] { return entries.clone() }
	}
	return f_user_settings.clone()
}

fn fixture_timeout(id ?u64) u64 {
	if value := id { return value * 10 }
	return 60
}

fn fixture_registry_ids(_ &Resource) []string { return f_registry_ids.clone() }

fn fixture_descriptor(_ &Resource, id &string) ?arc.Arc[contextserverstore.Resource] {
	if *id !in f_registry_ids { return none }
	native := fixture_resource()
	f_descriptor_names[native.id] = id.clone()
	return arc.new(native)
}

fn fixture_command(descriptor arc.Arc[contextserverstore.Resource], worktrees arc.Arc[contextserverstore.Resource]) !Resource {
	name := f_descriptor_names[descriptor.get().id].clone()
	f_started_commands << name.clone()
	native := fixture_resource()
	f_future_names[native.id] = name
	f_captures << FixtureCapture{ id: native.id, arcs: [descriptor, worktrees] }
	return native
}

fn fixture_poll_command(resource &Resource) !CommandPoll {
	assert f_started_commands.len >= f_expected_starts
	name := f_future_names[resource.id].clone()
	f_command_polls[resource.id] = f_command_polls[resource.id] + 1
	return CommandPoll{ ready: f_command_polls[resource.id] > f_command_delays[name], command: Command{ path: 'extension-${name}' }, error_message: f_command_errors[name].clone() }
}

fn fixture_clock() u64 { return f_time }

fn fixture_wait() ! {
	f_time += f_tick
	for f_drop_on_wait.len > 0 {
		owner := f_drop_on_wait.pop()
		drop_owned(owner)
	}
}

fn fixture_subscribe(spec SubscriptionSpec) !Resource {
	native := fixture_resource()
	f_spec_ids << native.id
	f_specs << spec
	return native
}

fn fixture_enqueue(job Job) !Resource {
	native := fixture_resource()
	f_job_ids << native.id
	f_jobs << job
	return native
}

fn fixture_detach(task Task) { f_detached << task }

fn fixture_event(_ u64, event Event) { f_events << event }

fn fixture_log(message &string) { f_actions << message.clone() }

fn fixture_start(server &arc.Arc[contextserverstore.Server]) ! {
	f_starts << server.get().id.clone()
	if f_start_error != '' { return error(f_start_error.clone()) }
}

fn fixture_stop(server &Server) ! { f_stops << server.id.clone() }

fn fixture_has_client(_ &Server) bool { return true }

fn fixture_shutdown(_ &Server) ?Resource {
	if f_watch { return fixture_resource() }
	return none
}

fn fixture_poll_shutdown(_ &Resource) !ShutdownPoll {
	return ShutdownPoll{ ready: true, challenge: if f_shutdown_challenge {
		[oauth.WwwAuthenticate{}]
	} else {
		[]oauth.WwwAuthenticate{}
	} }
}

fn fixture_auth_challenge(_ &Server) ?oauth.WwwAuthenticate {
	if f_challenge { return oauth.WwwAuthenticate{} }
	return none
}

fn fixture_http(id &string, spec HttpSpec) !arc.Arc[contextserverstore.Server] {
	native := fixture_resource()
	f_created_timeouts << spec.timeout
	f_captures << FixtureCapture{ id: native.id, http: [spec] }
	return arc.new(Server{ id: id.clone(), native: native })
}

fn fixture_stdio(id &string, spec StdioSpec) !arc.Arc[contextserverstore.Server] {
	native := fixture_resource()
	f_created_timeouts << (spec.command.timeout or { 0 })
	f_stdio_directories << (spec.working_directory.text() or { '<none>' })
	f_actions << 'stdio:${spec.command.path}'
	if prefix := spec.stdin_prefix { f_actions << 'prefix:${prefix.bytestr()}' }
	f_captures << FixtureCapture{ id: native.id, stdio: [spec] }
	return arc.new(Server{ id: id.clone(), native: native })
}

fn fixture_url(text &string) !oauth.Url {
	if !text.starts_with('https://') { return error('bad URL') }
	tail := text[8..]
	hostname := tail.all_before('/').to_lower()
	path := if tail.contains('/') { '/' + tail.all_after('/') } else { '/' }
	return oauth.Url{ serialized: text.clone(), scheme: 'https', host: hostname, authority: hostname.clone(), host_kind: .domain, path: path, origin: 'https://${hostname}' }
}

fn fixture_read(_ &Resource, key &string) !CredentialOption {
	if value := f_credential_values[*key] {
		return CredentialOption{ present: true, value: value.clone() }
	}
	return CredentialOption{}
}

fn fixture_write(_ &Resource, key &string, username &string, bytes &[]u8) ! {
	if f_write_error { return error('keychain locked') }
	f_credential_values[*key] = Credential{ username: username.clone(), password: bytes.clone() }
	f_actions << 'write:${*key}:${*username}'
}

fn fixture_delete(_ &Resource, key &string) ! {
	f_credential_values.delete(*key)
	f_actions << 'delete:${*key}'
}

fn fixture_encode(session &oauth.OAuthSession) !string {
	encoded := 'session:${session.tokens.access_token}'
	f_encoded_sessions[encoded] = session.clone()
	return encoded
}

fn fixture_decode(bytes &[]u8) !oauth.OAuthSession {
	if session := f_encoded_sessions[bytes.bytestr()] { return session.clone() }
	return error('invalid serialized session')
}

fn fixture_discovery(_ &Resource, url &oauth.Url, _ &oauth.WwwAuthenticate) !oauth.OAuthDiscovery {
	if f_discovery_error != '' { return error(f_discovery_error.clone()) }
	authorize := 'https://auth.test/authorize'
	token := 'https://auth.test/token'
	return oauth.OAuthDiscovery{ resource_metadata: oauth.ProtectedResourceMetadata{ resource: url.clone() }, auth_server_metadata: oauth.AuthServerMetadata{ issuer: url.clone(), authorization_endpoint: fixture_url(&authorize)!, token_endpoint: fixture_url(&token)!, client_id_metadata_document_supported: f_discovery_available }, scopes: ['read'] }
}

fn fixture_random() [32]u8 { return [32]u8{init: u8(0x11)} }

fn fixture_pkce() oauth.PkceChallenge {
	return oauth.PkceChallenge{ verifier: 'verifier', challenge: 'challenge' }
}

fn fixture_callback() !Callback {
	return Callback{ native: fixture_resource(), redirect_uri: 'http://127.0.0.1:4567/callback' }
}

fn fixture_poll_callback(_ &Resource) !oauth.CallbackPoll {
	return oauth.CallbackPoll{ ready: true, callback: oauth.OAuthCallback{ code: 'code', state: if f_callback_mismatch {
		'wrong'
	} else {
		'11'.repeat(32)
	} } }
}

fn fixture_registration(_ &Resource, _ &oauth.OAuthDiscovery, _ &string) !oauth.OAuthClientRegistration {
	return oauth.OAuthClientRegistration{ client_id: 'dynamic' }
}

fn fixture_open(url &string) { f_open_urls << url.clone() }

fn fixture_exchange(_ &Resource, _ &oauth.AuthServerMetadata, code &string, client_id &string, redirect &string, verifier &string, resource &string, secret &oauth.Text) !oauth.OAuthTokens {
	assert *code == 'code' && *verifier == 'verifier' && redirect.starts_with('http://127.0.0.1:')
	assert *resource == 'https://mcp.test/api'
	f_registration_secrets << '${*client_id}:${if secret.present { secret.value } else { '<none>' }}'
	if f_exchange_error != '' {
		return FlowError{ message: 'invalid client', oauth_error: f_exchange_error.clone() }
	}
	return oauth.OAuthTokens{ access_token: 'access', refresh_token: oauth.some_text('refresh') }
}

fn fixture_refresh_channel() !RefreshChannel {
	return RefreshChannel{ endpoints: [fixture_resource(), fixture_resource()] }
}

fn fixture_poll_refresh(_ &Resource) !RefreshPoll {
	if f_refresh.len == 0 { return RefreshPoll{ closed: true } }
	return RefreshPoll{ ready: true, session: f_refresh.pop() }
}

fn fixture_provider(session oauth.OAuthSession, http arc.Arc[contextserverstore.Resource], sender Resource) !arc.Arc[contextserverstore.Resource] {
	f_actions << 'provider:${session.tokens.access_token}'
	native := fixture_resource()
	f_captures << FixtureCapture{ id: native.id, arcs: [http], unique: [sender] }
	return arc.new(native)
}

fn fixture_remote_command(_ &Resource, request RemoteCommandRequest) !Command {
	f_actions << 'remote:${request.project_id}:${request.server_id}:${request.root_dir or { '<none>' }}'
	return Command{ path: '/remote/program', args: ['--remote'], env: Environment{ present: true, values: {
		'A': 'B'
	} } }
}

fn fixture_launcher(_ &Resource, command RemoteCommand) !RemoteStdioLauncher {
	assert command.program == '/remote/program' && command.env['A'] == 'B'
	return RemoteStdioLauncher{ command: Command{ path: '/local/ssh', args: ['host'], env: Environment{ present: true } }, stdin_prefix: 'bootstrap'.bytes() }
}

fn fixture_host() Host {
	return Host{ new_id: fixture_id, global_registry: fixture_arc, ai_disabled: fixture_ai, visible_worktrees: fixture_trees, settings: fixture_settings, global_timeout: fixture_timeout, registry_ids: fixture_registry_ids, descriptor: fixture_descriptor, begin_command: fixture_command, poll_command: fixture_poll_command, clock_ms: fixture_clock, wait_io: fixture_wait, subscribe: fixture_subscribe, enqueue: fixture_enqueue, detach: fixture_detach, emit: fixture_event, log: fixture_log, create_http: fixture_http, create_stdio: fixture_stdio, start: fixture_start, stop: fixture_stop, has_client: fixture_has_client, shutdown_future: fixture_shutdown, poll_shutdown: fixture_poll_shutdown, auth_challenge: fixture_auth_challenge, http_client: fixture_arc, credentials: fixture_arc, parse_url: fixture_url, remote_command: fixture_remote_command, build_stdio_command: fixture_launcher, read_credentials: fixture_read, write_credentials: fixture_write, delete_credentials: fixture_delete, encode_session: fixture_encode, decode_session: fixture_decode, discover: fixture_discovery, pkce: fixture_pkce, random_state: fixture_random, start_callback: fixture_callback, poll_callback: fixture_poll_callback, resolve_registration: fixture_registration, open_url: fixture_open, exchange_code: fixture_exchange, refresh_channel: fixture_refresh_channel, poll_refresh: fixture_poll_refresh, new_token_provider: fixture_provider }
}

fn fixture_owner(maintain bool) arc.Arc[contextserverstore.StoreCell] {
	return new_internal(maintain, fixture_arc(), fixture_arc(), []arc.Weak[contextserverstore.Resource]{}, .local, !maintain, 0, []arc.Arc[contextserverstore.Resource]{}, []Factory{}, fixture_host()) or { panic(err) }
}

fn run_kind(kind JobKind) {
	mut retained := []Job{}
	mut retained_ids := []u64{}
	mut selected := []Job{}
	f_jobs.reverse_in_place()
	f_job_ids.reverse_in_place()
	for f_jobs.len > 0 {
		job := f_jobs.pop()
		id := f_job_ids.pop()
		if selected.len == 0 && job.data.get().kind == kind {
			selected << job
		} else {
			retained << job
			retained_ids << id
		}
	}
	retained.reverse_in_place()
	retained_ids.reverse_in_place()
	for retained.len > 0 {
		f_jobs << retained.pop()
		f_job_ids << retained_ids.pop()
	}
	assert selected.len == 1, 'missing queued ${kind}'
	run_job(selected.pop())
}

fn drain_detached() {
	for f_detached.len > 0 {
		task := f_detached.pop()
		drop_owned(task)
	}
}

fn assert_released() {
	mut failures := []string{}
	for id in f_allocated { if f_releases[id] != 1 { failures << '${id}:${f_releases[id]}' } }
	assert failures.len == 0, failures.join(', ')
	assert f_jobs.len == 0 && f_specs.len == 0 && f_captures.len == 0
}

fn status_kind(owner &arc.Arc[contextserverstore.StoreCell], id string) StatusKind {
	status := status_for_server(owner, &id) or { panic('missing status ${id}') }
	return status.kind
}

fn test_configuration_merge_sort_timeout_and_borrowed_views() {
	fixture_reset()
	same := 'same'
	disabled := 'disabled'
	alpha := 'alpha'
	f_user_settings = [NamedSettings{ id: 'z', settings: Settings{ command: Command{ path: 'user' } } }]
	config_owner := fixture_owner(false)
	assert configured_server_ids(&config_owner) == ['z']
	f_worktrees << [WorktreeInfo{ id: 1, root: path_value('/first') },
		WorktreeInfo{ id: 2, root: path_value('/second') }]
	f_tree_settings[1] = [
		NamedSettings{ id: 'same', settings: Settings{ command: Command{ path: 'first' } } },
		NamedSettings{ id: 'disabled', settings: Settings{ enabled: false } },
	]
	f_tree_settings[2] = [
		NamedSettings{ id: 'same', settings: Settings{ command: Command{ path: 'second' } } },
		NamedSettings{ id: 'other', settings: Settings{} },
	]
	settings_changed(&config_owner) or { panic(err) }
	{
		borrowed := view(&config_owner)
		settings := borrowed.settings_for_server(&same) or { panic('missing settings') }
		assert settings.command.path == 'first'
		drop_owned(borrowed)
	}
	assert timeout_for_server(&config_owner, &same) == 10
	assert !is_server_enabled(&config_owner, &disabled)
	f_registry_ids = ['mcp-server-z', 'mcp-server-a', 'alpha', 'same']
	populate_server_ids(&config_owner)
	{
		borrowed := view(&config_owner)
		assert *borrowed.server_ids() == ['alpha', 'disabled', 'other', 'same', 'mcp-server-a',
			'mcp-server-z']
		drop_owned(borrowed)
	}
	assert is_extension_provided(&config_owner, &alpha)
	assert !is_extension_provided(&config_owner, &same)
	assert bounded_timeout(900, 60) == 600 && bounded_timeout(0, 60) == 0 && bounded_timeout(none, 33) == 33
	assert Configuration{ kind: .http, headers: {
		'aUtHoRiZaTiOn': 'Bearer'
	} }.has_static_auth_header()
	host := fixture_host()
	http_configuration := from_settings(Settings{ kind: .http, url: 'https://mcp.test/api/'.clone(), oauth: OAuthClientSettings{ client_id: 'owned-client'.clone(), client_secret: 'owned-secret'.clone() } }, 'http', fixture_arc(), fixture_arc(), &host) or { panic('HTTP settings were not resolved') }
	client := http_configuration.oauth or { panic('OAuth settings were lost') }
	assert client.client_id == 'owned-client' && (client.client_secret or { '' }) == 'owned-secret'
	a_json := '{"a":1,"b":1.0}'
	b_json := '{"b":1e0,"a":1}'
	a := chatcompletion.parse_json(&a_json) or { panic(err) }
	b := chatcompletion.parse_json(&b_json) or { panic(err) }
	assert json_equal(&a, &b)
	assert !json_equal(&chatcompletion.JsonValue{ text: '"one"' }, &chatcompletion.JsonValue{ text: '"three"' })
	drop_owned(config_owner)
	drain_detached()
	assert_released()
}

fn test_concurrent_configuration_timeout_root_restart_disable_remove_and_ai() {
	fixture_reset()
	f_registry_ids = ['slow', 'fast']
	f_command_delays['slow'] = 100
	f_tick = 30000
	f_expected_starts = 2
	maintenance_owner := fixture_owner(true)
	weak := maintenance_owner.downgrade()
	run_kind(.maintain)
	assert f_started_commands == ['slow', 'fast']
	assert status_kind(&maintenance_owner, 'fast') == .starting
	slow := 'slow'
	assert status_for_server(&maintenance_owner, &slow) == none
	assert f_actions.any(it.contains('Timed out resolving command'))
	run_kind(.start)
	assert status_kind(&maintenance_owner, 'fast') == .running
	assert f_stdio_directories == ['<none>']
	f_worktrees << [WorktreeInfo{ id: 1, root: path_value('/root') }]
	worktrees_changed(&maintenance_owner, .added) or { panic(err) }
	run_kind(.maintain)
	run_kind(.start)
	assert f_stdio_directories == ['<none>', '/root']
	assert f_stops == ['fast']
	f_ai_disabled = true
	settings_changed(&maintenance_owner) or { panic(err) }
	assert status_kind(&maintenance_owner, 'fast') == .stopped
	f_ai_disabled = false
	settings_changed(&maintenance_owner) or { panic(err) }
	run_kind(.maintain)
	run_kind(.start)
	assert status_kind(&maintenance_owner, 'fast') == .running
	f_user_settings = [NamedSettings{ id: 'fast', settings: Settings{ kind: .extension, enabled: false } }]
	settings_changed(&maintenance_owner) or { panic(err) }
	run_kind(.maintain)
	assert status_kind(&maintenance_owner, 'fast') == .stopped
	f_registry_ids = []string{}
	f_user_settings = []NamedSettings{}
	settings_changed(&maintenance_owner) or { panic(err) }
	run_kind(.maintain)
	fast := 'fast'
	assert get_server(&maintenance_owner, &fast) == none
	drop_owned(maintenance_owner)
	assert weak.upgrade() == none
	drain_detached()
	assert_released()
}

fn fixture_http_configuration(preregistered bool, static_header bool) arc.Arc[contextserverstore.Configuration] {
	url := 'https://mcp.test/api/'
	mut headers := map[string]string{}
	if static_header { headers['Authorization'] = 'Bearer fixed' }
	return arc.new(Configuration{ kind: .http, url: fixture_url(&url) or { panic(err) }, headers: headers, timeout: 900, oauth: if preregistered {
		?OAuthClientSettings(OAuthClientSettings{ client_id: 'registered' })
	} else {
		?OAuthClientSettings(none)
	} })
}

fn fixture_start_configuration(owner &arc.Arc[contextserverstore.StoreCell], id string, configuration arc.Arc[contextserverstore.Configuration]) {
	created := create_context_server(owner.downgrade(), id, configuration, &owner.get().host) or { panic(err) }
	defer { drop_owned(created) }
	run_server(owner, created.server.clone(), created.configuration.clone()) or { panic(err) }
}

fn test_post_initialize_challenge_and_stale_server_identity() {
	fixture_reset()
	challenge_owner := fixture_owner(false)
	f_watch = true
	fixture_start_configuration(&challenge_owner, 'mcp', fixture_http_configuration(false, false))
	run_kind(.start)
	assert status_kind(&challenge_owner, 'mcp') == .running
	stale := arc.new(Server{ id: 'mcp', native: fixture_resource() })
	handle_auth_challenge(&challenge_owner, stale, oauth.WwwAuthenticate{}) or { panic(err) }
	assert status_kind(&challenge_owner, 'mcp') == .running
	assert f_stops.len == 0
	f_shutdown_challenge = true
	run_kind(.watch)
	assert status_kind(&challenge_owner, 'mcp') == .starting
	assert f_stops == ['mcp']
	run_kind(.auth_challenge)
	assert status_kind(&challenge_owner, 'mcp') == .auth_required
	mcp := 'mcp'
	config := configuration_for_server(&challenge_owner, &mcp) or { panic('missing configuration') }
	weak_config := config.downgrade()
	drop_owned(config)
	drop_owned(challenge_owner)
	drain_detached()
	assert weak_config.upgrade() == none
	assert_released()
}

fn test_oauth_client_secret_retry_success_refresh_and_logout() {
	fixture_reset()
	auth_owner := fixture_owner(false)
	f_start_error = 'startup timeout'
	f_challenge = true
	fixture_start_configuration(&auth_owner, 'mcp', fixture_http_configuration(true, false))
	run_kind(.start)
	mcp := 'mcp'
	assert status_kind(&auth_owner, 'mcp') == .auth_required
	authenticate_server(&auth_owner, &mcp) or { panic(err) }
	assert status_kind(&auth_owner, 'mcp') == .authenticating
	run_kind(.authenticate)
	assert status_kind(&auth_owner, 'mcp') == .client_secret_required
	f_exchange_error = 'unauthorized_client'
	submit_client_secret(&auth_owner, &mcp, 'bad') or { panic(err) }
	run_kind(.submit_secret)
	assert status_kind(&auth_owner, 'mcp') == .client_secret_required
	assert 'mcp-oauth-client-secret:https://mcp.test/api' !in f_credential_values
	failed := status_for_server(&auth_owner, &mcp) or { panic('status missing') }
	assert failed.errors.len == 1 && failed.errors[0].get().value.contains('invalid client')
	drop_owned(failed)
	f_exchange_error = ''
	f_start_error = ''
	submit_client_secret(&auth_owner, &mcp, 'good') or { panic(err) }
	run_kind(.submit_secret)
	assert status_kind(&auth_owner, 'mcp') == .starting
	assert f_registration_secrets == ['registered:bad', 'registered:good']
	assert f_open_urls.len == 2
	assert f_open_urls[1].contains('state=' + '11'.repeat(32))
	assert f_open_urls[1].contains('redirect_uri=http%3A%2F%2F127.0.0.1%3A4567%2Fcallback')
	assert f_credential_values['mcp-oauth:https://mcp.test/api'].username == 'mcp-oauth'
	f_refresh << oauth.OAuthSession{ tokens: oauth.OAuthTokens{ access_token: 'refreshed' } }
	run_kind(.persist)
	assert f_credential_values['mcp-oauth:https://mcp.test/api'].password.bytestr() == 'session:refreshed'
	run_kind(.start)
	assert status_kind(&auth_owner, 'mcp') == .running
	assert f_created_timeouts == [u64(600), 600]
	logout_server(&auth_owner, &mcp) or { panic(err) }
	run_kind(.logout)
	assert status_kind(&auth_owner, 'mcp') == .stopped
	assert f_credential_values.len == 0
	drop_owned(auth_owner)
	drain_detached()
	assert_released()
}

fn test_oauth_state_mismatch_and_strict_client_secret_utf8() {
	fixture_reset()
	csrf_owner := fixture_owner(false)
	f_start_error = 'unauthorized'
	f_challenge = true
	fixture_start_configuration(&csrf_owner, 'mcp', fixture_http_configuration(false, false))
	run_kind(.start)
	f_callback_mismatch = true
	mcp := 'mcp'
	authenticate_server(&csrf_owner, &mcp) or { panic(err) }
	run_kind(.authenticate)
	status := status_for_server(&csrf_owner, &mcp) or { panic('missing status') }
	assert status.kind == .error && status.errors[0].get().value.contains('state parameter mismatch')
	drop_owned(status)
	assert f_registration_secrets.len == 0 && f_credential_values.len == 0
	credentials := fixture_arc()
	url_text := 'https://mcp.test/api/'
	url := fixture_url(&url_text) or { panic(err) }
	f_credential_values[client_secret_keychain_key(&url)] = Credential{ password: [u8(0xff)] }
	if _ := load_client_secret(&credentials, &url, &csrf_owner.get().host) {
		panic('invalid UTF-8 accepted')
	}
	drop_owned(credentials)
	drop_owned(csrf_owner)
	drain_detached()
	assert_released()
}

fn test_start_failure_cached_session_static_header_and_registration_strategy() {
	fixture_reset()
	failure_owner := fixture_owner(false)
	encoded := 'session:cached'
	f_encoded_sessions[encoded] = oauth.OAuthSession{ tokens: oauth.OAuthTokens{ access_token: 'cached' } }
	f_credential_values['mcp-oauth:https://mcp.test/api'] = Credential{ password: encoded.bytes() }
	f_start_error = 'timeout without a challenge'
	fixture_start_configuration(&failure_owner, 'stale', fixture_http_configuration(false, false))
	run_kind(.start)
	assert status_kind(&failure_owner, 'stale') == .auth_required
	assert 'mcp-oauth:https://mcp.test/api' !in f_credential_values
	f_challenge = true
	fixture_start_configuration(&failure_owner, 'static', fixture_http_configuration(false, true))
	run_kind(.start)
	static_id := 'static'
	static_status := status_for_server(&failure_owner, &static_id) or { panic('missing static status') }
	assert static_status.kind == .error && static_status.errors[0].get().value.contains('configured Authorization header')
	drop_owned(static_status)
	fixture_start_configuration(&failure_owner, 'stdio', arc.new(Configuration{ command_value: Command{ path: 'program' } }))
	run_kind(.start)
	stdio_id := 'stdio'
	stdio_status := status_for_server(&failure_owner, &stdio_id) or { panic('missing stdio status') }
	assert stdio_status.kind == .error && stdio_status.errors[0].get().value.contains('non-HTTP transport')
	drop_owned(stdio_status)
	f_discovery_available = false
	fixture_start_configuration(&failure_owner, 'unavailable', fixture_http_configuration(false, false))
	run_kind(.start)
	assert status_kind(&failure_owner, 'unavailable') == .error
	fixture_start_configuration(&failure_owner, 'registered', fixture_http_configuration(true, false))
	run_kind(.start)
	assert status_kind(&failure_owner, 'registered') == .auth_required
	drop_owned(failure_owner)
	drain_detached()
	assert_released()
}

fn test_remote_launcher_and_headless_command_response() {
	fixture_reset()
	f_ai_disabled = true
	f_worktrees << [WorktreeInfo{ id: 1, root: path_value('/remote/root') }]
	remote_owner := remote(9, fixture_arc(), fixture_arc(), []arc.Weak[contextserverstore.Resource]{}, fixture_host()) or { panic(err) }
	f_ai_disabled = false
	created := create_context_server(remote_owner.downgrade(), 'remote-server', arc.new(Configuration{ remote_flag: true, command_value: Command{ path: 'ignored', timeout: 999 } }), &remote_owner.get().host) or { panic(err) }
	assert created.configuration.get().command_value.path == '/remote/program'
	assert created.configuration.get().launcher[0].command.path == '/local/ssh'
	assert f_stdio_directories == ['<none>']
	assert f_created_timeouts == [u64(60)]
	assert 'remote:9:remote-server:/remote/root' in f_actions
	assert 'prefix:bootstrap' in f_actions
	if _ := handle_get_context_server_command(&remote_owner, &RemoteCommandRequest{ server_id: 'custom' }) {
		panic('remote store accepted headless RPC')
	}
	drop_owned(created)
	drop_owned(remote_owner)
	f_user_settings = [NamedSettings{ id: 'custom', settings: Settings{ enabled: false, command: Command{ path: 'custom-program', args: ['one'] } } }]
	headless_owner := fixture_owner(false)
	command := handle_get_context_server_command(&headless_owner, &RemoteCommandRequest{ server_id: 'custom' }) or { panic(err) }
	assert command.path == 'custom-program' && command.args == ['one'] && command.env.present
	drop_owned(headless_owner)
	drain_detached()
	assert_released()
}

fn test_queued_and_inflight_maintenance_cancellation_releases_all_owners() {
	fixture_reset()
	cancel_owner := fixture_owner(false)
	weak := cancel_owner.downgrade()
	configuration := arc.new(Configuration{ command_value: Command{ path: 'program' } })
	weak_configuration := configuration.downgrade()
	fixture_start_configuration(&cancel_owner, 'pending', configuration)
	assert f_jobs.len == 1
	drop_owned(cancel_owner)
	assert weak.upgrade() == none && weak_configuration.upgrade() == none
	assert f_jobs.len == 0
	drain_detached()
	assert_released()
	fixture_reset()
	f_registry_ids = ['slow']
	f_command_delays['slow'] = 100
	inflight_owner := fixture_owner(true)
	inflight_weak := inflight_owner.downgrade()
	f_drop_on_wait << inflight_owner
	run_kind(.maintain)
	assert inflight_weak.upgrade() == none
	drain_detached()
	assert_released()
}
