// SPDX-License-Identifier: GPL-3.0-or-later
module contextserverstore

import modules.agent.contextserveroauth as oauth
import sync.arc

pub struct Host implements Copy {
pub:
	new_id                   fn () u64      = zero_id
	extension_init           fn ()          = no_action
	register_headless        fn (&Resource) = no_resource
	global_registry          fn () arc.Arc[contextserverstore.Resource] = missing_registry
	ai_disabled              fn () bool                    = default_ai
	visible_worktrees        fn (&Resource) []WorktreeInfo = no_worktrees
	active_project_directory fn (&Resource) OptionalPath   = no_root
	settings                 fn (?u64) []NamedSettings     = no_settings
	global_timeout           fn (?u64) u64                 = default_timeout
	registry_ids             fn (&Resource) []string       = no_ids
	descriptor               fn (&Resource, &string) ?arc.Arc[contextserverstore.Resource] = no_descriptor
	begin_command            fn (arc.Arc[contextserverstore.Resource], arc.Arc[contextserverstore.Resource]) !Resource = missing_begin_command
	poll_command             fn (&Resource) !CommandPoll     = missing_poll_command
	clock_ms                 fn () u64                       = missing_clock
	wait_io                  fn () !                         = missing_wait
	subscribe                fn (SubscriptionSpec) !Resource = missing_subscribe
	enqueue                  fn (Job) !Resource              = missing_enqueue
	detach                   fn (Task)                       = missing_detach
	emit                     fn (u64, Event)                 = ignore_event
	notify                   fn (u64)                        = no_release
	log                      fn (&string)                    = ignore_log
	create_http              fn (&string, HttpSpec) !arc.Arc[contextserverstore.Server]  = missing_http
	create_stdio             fn (&string, StdioSpec) !arc.Arc[contextserverstore.Server] = missing_stdio
	start                    fn (&arc.Arc[contextserverstore.Server]) !                  = missing_start
	stop                     fn (&Server) !                                     = missing_stop
	has_client               fn (&Server) bool                                  = no_client
	shutdown_future          fn (&Server) ?Resource                             = no_shutdown
	poll_shutdown            fn (&Resource) !ShutdownPoll                       = missing_shutdown_poll
	auth_challenge           fn (&Server) ?oauth.WwwAuthenticate                = no_challenge
	http_client              fn () arc.Arc[contextserverstore.Resource]         = missing_http_client
	credentials              fn () arc.Arc[contextserverstore.Resource]         = missing_credentials
	parse_url                fn (&string) !oauth.Url                            = missing_url
	remote_command           fn (&Resource, RemoteCommandRequest) !Command      = missing_remote_command
	build_stdio_command      fn (&Resource, RemoteCommand) !RemoteStdioLauncher = missing_remote_launcher
	read_credentials         fn (&Resource, &string) !CredentialOption          = missing_read
	write_credentials        fn (&Resource, &string, &string, &[]u8) !          = missing_write
	delete_credentials       fn (&Resource, &string) !        = missing_delete
	encode_session           fn (&oauth.OAuthSession) !string = missing_encode_session
	decode_session           fn (&[]u8) !oauth.OAuthSession   = missing_decode_session
	discover                 fn (&Resource, &oauth.Url, &oauth.WwwAuthenticate) !oauth.OAuthDiscovery = missing_discover
	pkce                     fn () oauth.PkceChallenge          = default_pkce
	random_state             fn () [32]u8                       = missing_random
	start_callback           fn () !Callback                    = missing_callback
	poll_callback            fn (&Resource) !oauth.CallbackPoll = missing_callback_poll
	resolve_registration     fn (&Resource, &oauth.OAuthDiscovery, &string) !oauth.OAuthClientRegistration = missing_registration
	open_url                 fn (&string) = missing_open_url
	exchange_code            fn (&Resource, &oauth.AuthServerMetadata, &string, &string, &string, &string, &string, &oauth.Text) !oauth.OAuthTokens = missing_exchange
	refresh_channel          fn () !RefreshChannel       = missing_channel
	poll_refresh             fn (&Resource) !RefreshPoll = missing_refresh_poll
	new_token_provider       fn (oauth.OAuthSession, arc.Arc[contextserverstore.Resource], Resource) !arc.Arc[contextserverstore.Resource] = missing_provider
}

fn zero_id() u64 {
	return 0
}

fn no_action() {
}

fn no_resource(_ &Resource) {
}

fn missing_registry() arc.Arc[contextserverstore.Resource] {
	panic('missing ContextServerDescriptorRegistry global adapter')
}

fn default_ai() bool {
	return false
}

fn no_worktrees(_ &Resource) []WorktreeInfo {
	return []WorktreeInfo{}
}

fn no_root(_ &Resource) OptionalPath {
	return OptionalPath{}
}

fn no_settings(_ ?u64) []NamedSettings {
	return []NamedSettings{}
}

fn default_timeout(_ ?u64) u64 {
	return 60
}

fn no_ids(_ &Resource) []string {
	return []string{}
}

fn no_descriptor(_ &Resource, _ &string) ?arc.Arc[contextserverstore.Resource] {
	return none
}

fn missing_begin_command(descriptor arc.Arc[contextserverstore.Resource], worktrees arc.Arc[contextserverstore.Resource]) !Resource {
	drop_owned(descriptor)
	drop_owned(worktrees)
	return error('missing extension descriptor command future adapter')
}

fn missing_poll_command(_ &Resource) !CommandPoll {
	return error('missing extension descriptor command poll adapter')
}

fn missing_clock() u64 {
	panic('missing monotonic clock adapter')
}

fn missing_wait() ! {
	return error('missing asynchronous wait adapter')
}

fn missing_subscribe(arg0 SubscriptionSpec) !Resource {
	drop_owned(arg0)
	return error('missing GPUI subscription adapter')
}

fn missing_enqueue(arg0 Job) !Resource {
	drop_owned(arg0)
	return error('missing GPUI task scheduler adapter')
}

fn missing_detach(arg0 Task) {
	drop_owned(arg0)
}

fn ignore_event(_ u64, arg1 Event) {
	drop_owned(arg1)
}

fn no_release(_ u64) {
}

fn ignore_log(_ &string) {
}

fn missing_http(_ &string, arg1 HttpSpec) !arc.Arc[contextserverstore.Server] {
	drop_owned(arg1)
	return error('missing ContextServer HTTP transport constructor adapter')
}

fn missing_stdio(_ &string, arg1 StdioSpec) !arc.Arc[contextserverstore.Server] {
	drop_owned(arg1)
	return error('missing ContextServer stdio constructor adapter')
}

fn missing_start(_ &arc.Arc[contextserverstore.Server]) ! {
	return error('missing ContextServer.start future adapter')
}

fn missing_stop(_ &Server) ! {
	return error('missing ContextServer.stop adapter')
}

fn no_client(_ &Server) bool {
	return false
}

fn no_shutdown(_ &Server) ?Resource {
	return none
}

fn missing_shutdown_poll(_ &Resource) !ShutdownPoll {
	return error('missing MCP client shutdown receiver adapter')
}

fn no_challenge(_ &Server) ?oauth.WwwAuthenticate {
	return none
}

fn missing_http_client() arc.Arc[contextserverstore.Resource] {
	panic('missing HttpClient global adapter')
}

fn missing_credentials() arc.Arc[contextserverstore.Resource] {
	panic('missing CredentialsProvider global adapter')
}

fn missing_url(_ &string) !oauth.Url {
	return error('missing url::Url parser adapter')
}

fn missing_remote_command(_ &Resource, arg1 RemoteCommandRequest) !Command {
	drop_owned(arg1)
	return error('missing GetContextServerCommand RPC adapter')
}

fn missing_remote_launcher(_ &Resource, arg1 RemoteCommand) !RemoteStdioLauncher {
	drop_owned(arg1)
	return error('missing RemoteClient.build_stdio_command adapter')
}

fn missing_read(_ &Resource, _ &string) !CredentialOption {
	return error('missing credential read adapter')
}

fn missing_write(_ &Resource, _ &string, _ &string, _ &[]u8) ! {
	return error('missing credential write adapter')
}

fn missing_delete(_ &Resource, _ &string) ! {
	return error('missing credential delete adapter')
}

fn missing_encode_session(_ &oauth.OAuthSession) !string {
	return error('missing serde OAuthSession encoder adapter')
}

fn missing_decode_session(_ &[]u8) !oauth.OAuthSession {
	return error('missing serde OAuthSession decoder adapter')
}

fn missing_discover(_ &Resource, _ &oauth.Url, _ &oauth.WwwAuthenticate) !oauth.OAuthDiscovery {
	return error('missing context_server::oauth::discover adapter')
}

fn default_pkce() oauth.PkceChallenge {
	return oauth.generate_pkce_challenge()
}

fn missing_random() [32]u8 {
	panic('missing cryptographic random state adapter')
}

fn missing_callback() !Callback {
	return error('missing OAuth loopback listener adapter')
}

fn missing_callback_poll(_ &Resource) !oauth.CallbackPoll {
	return error('missing OAuth callback receiver adapter')
}

fn missing_registration(_ &Resource, _ &oauth.OAuthDiscovery, _ &string) !oauth.OAuthClientRegistration {
	return error('missing OAuth client registration adapter')
}

fn missing_open_url(_ &string) {
	panic('missing application open_url adapter')
}

fn missing_exchange(_ &Resource, _ &oauth.AuthServerMetadata, _ &string, _ &string, _ &string, _ &string, _ &string, _ &oauth.Text) !oauth.OAuthTokens {
	return error('missing OAuth code exchange adapter')
}

fn missing_channel() !RefreshChannel {
	return error('missing unbounded OAuth refresh channel adapter')
}

fn missing_refresh_poll(_ &Resource) !RefreshPoll {
	return error('missing OAuth refreshed session receiver adapter')
}

fn missing_provider(arg0 oauth.OAuthSession, arg1 arc.Arc[contextserverstore.Resource], arg2 Resource) !arc.Arc[contextserverstore.Resource] {
	drop_owned(arg0)
	drop_owned(arg1)
	drop_owned(arg2)
	return error('missing McpOAuthTokenProvider constructor adapter')
}

fn (host &Host) log_message(message string) { host.log(&message) }

fn missing_factory(_ &Resource, _ &string, configuration arc.Arc[contextserverstore.Configuration]) !arc.Arc[contextserverstore.Server] {
	drop_owned(configuration)
	return error('missing context server factory adapter')
}
