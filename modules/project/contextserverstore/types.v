// SPDX-License-Identifier: GPL-3.0-or-later
module contextserverstore

import modules.llm.chatcompletion
import modules.agent.contextserveroauth as oauth
import sync.arc

pub const max_timeout_secs = u64(600)
pub const extension_command_timeout_ms = u64(30000)

// Restarts the context server. The imported GPUI action registry associates
// this zero-data, copyable action with its source namespace.
pub struct Restart implements Copy {}

pub fn (_ &Restart) action_name() string { return 'context_server::Restart' }

pub struct Resource implements Owned, Drop {
pub:
	id      u64
	release fn (u64) = no_release
mut:
	released bool
}

@[markused]
fn (mut resource Resource) drop() {
	if !resource.released {
		resource.released = true
		resource.release(resource.id)
	}
}

pub struct Text implements IClone {
pub:
	value string
}

pub struct Environment implements IClone {
pub:
	present bool
	values  map[string]string
}

pub struct Command implements IClone {
pub:
	path string
	args []string
	env  Environment
pub mut:
	timeout ?u64
}

pub struct OAuthClientSettings implements IClone {
pub:
	client_id     string
	client_secret ?string
}

pub enum ConfigurationKind {
	custom
	extension
	http
}

pub struct Settings implements IClone {
pub:
	kind               ConfigurationKind
	enabled            bool = true
	command            Command
	remote             bool
	extension_settings chatcompletion.JsonValue
	url                string
	headers            map[string]string
	timeout            ?u64
	oauth              ?OAuthClientSettings
}

pub struct RemoteStdioLauncher implements IClone {
pub:
	command      Command
	stdin_prefix []u8
}

pub struct Configuration implements IClone, Owned, Drop {
pub:
	kind               ConfigurationKind
	command_value      Command
	remote_flag        bool
	launcher           []RemoteStdioLauncher
	extension_settings chatcompletion.JsonValue
	url                oauth.Url
	headers            map[string]string
	timeout            ?u64
	oauth              ?OAuthClientSettings
}

// An explicit destructor anchors command borrows to this Rust enum owner.
// Drop through exclusive payload parameters: passing a borrowed field directly
// to drop_owned would clone the field before dropping it in current upstream V.
@[markused]
fn (mut configuration Configuration) drop() {
	mut command := unsafe { &configuration.command_value }
	release_configuration_command(mut command)
	mut launchers := unsafe { &configuration.launcher }
	release_configuration_launchers(mut launchers)
	mut settings := unsafe { &configuration.extension_settings }
	release_configuration_json(mut settings)
	mut url := unsafe { &configuration.url }
	release_configuration_url(mut url)
	mut headers := unsafe { &configuration.headers }
	release_configuration_headers(mut headers)
	if oauth_settings := configuration.oauth { drop_owned(oauth_settings) }
}

// The private mutable loans exist only during the owner's destruction. They
// release each original payload in place; no clone or replacement is allocated.
fn release_configuration_command(mut payload Command) { drop_owned(payload) }

fn release_configuration_launchers(mut payload []RemoteStdioLauncher) { drop_owned(payload) }

fn release_configuration_json(mut payload chatcompletion.JsonValue) { drop_owned(payload) }

fn release_configuration_url(mut payload oauth.Url) { drop_owned(payload) }

fn release_configuration_headers(mut payload map[string]string) { drop_owned(payload) }

pub fn (configuration &'a Configuration) command['a]() ?&'a Command {
	if configuration.kind == .http { return none }
	return &configuration.command_value
}

pub fn (configuration &Configuration) has_static_auth_header() bool {
	if configuration.kind != .http { return false }
	for key, _ in configuration.headers { if key.to_lower() == 'authorization' { return true } }
	return false
}

pub fn (configuration &Configuration) remote() bool {
	return configuration.kind != .http && configuration.remote_flag
}

pub struct Server implements Owned {
pub:
	id     string
	native Resource
}

pub enum StatusKind {
	starting
	running
	stopped
	error
	auth_required
	client_secret_required
	authenticating
}

pub struct Status implements IClone {
pub:
	kind   StatusKind
	errors []arc.Arc[contextserverstore.Text]
}

fn (status &Status) clone() Status {
	mut errors := []arc.Arc[contextserverstore.Text]{}
	for i := 0; i < status.errors.len; i++ { errors << status.errors[i].clone() }
	return Status{ kind: status.kind, errors: errors }
}

struct ServerState implements Owned {
	id            string
	kind          StatusKind
	server        arc.Arc[contextserverstore.Server]
	configuration arc.Arc[contextserverstore.Configuration]
	tasks         []Task
	errors        []arc.Arc[contextserverstore.Text]
	discovery     []arc.Arc[oauth.OAuthDiscovery]
}

fn status_from_state(state &ServerState) Status {
	mut errors := []arc.Arc[contextserverstore.Text]{}
	for i := 0; i < state.errors.len; i++ { errors << state.errors[i].clone() }
	return Status{ kind: state.kind, errors: errors }
}

fn (state &ServerState) server_owner() arc.Arc[contextserverstore.Server] {
	return state.server.clone()
}

fn (state &ServerState) configuration_owner() arc.Arc[contextserverstore.Configuration] {
	return state.configuration.clone()
}

pub struct NamedSettings implements IClone {
pub:
	id       string
	settings Settings
}

pub struct SettingsEntry implements IClone {
pub:
	id          string
	worktree_id ?u64
	settings    Settings
}

pub struct WorktreeInfo implements IClone {
pub:
	id   u64
	root OptionalPath
}

struct WorkingDirectory implements IClone {
	id   string
	path OptionalPath
}

pub struct Event implements IClone {
pub:
	server_id string
	status    Status
}

fn (event &Event) clone() Event {
	return Event{ server_id: event.server_id.clone(), status: event.status.clone() }
}

pub enum StoreKind {
	local
	remote
}

pub enum SubscriptionKind {
	settings
	registry
	worktrees
}

pub enum WorktreeEvent {
	added
	removed
	other
}

pub struct SubscriptionSpec implements Owned {
pub:
	kind      SubscriptionKind
	target    arc.Weak[contextserverstore.StoreCell]
	source_id u64
}

pub struct CommandPoll implements IClone {
pub:
	ready         bool
	command       Command
	error_message string
}

pub struct ShutdownPoll implements IClone {
pub:
	ready     bool
	challenge []oauth.WwwAuthenticate
}

pub struct Callback implements Owned {
pub:
	native       Resource
	redirect_uri string
}

pub struct Credential implements IClone {
pub:
	username string
	password []u8
}

pub struct RemoteCommandRequest implements IClone {
pub:
	project_id u64
	server_id  string
	root_dir   ?string
}

pub struct RemoteCommand implements IClone {
pub:
	program     string
	args        []string
	env         map[string]string
	working_dir ?string
}

pub struct HttpSpec implements Owned {
pub:
	http      arc.Arc[contextserverstore.Resource]
	url       string
	headers   map[string]string
	timeout   u64
	providers []arc.Arc[contextserverstore.Resource]
}

pub struct StdioSpec implements Owned {
pub:
	command           Command
	working_directory OptionalPath
	stdin_prefix      ?[]u8
}

pub struct RefreshChannel implements Owned {
pub mut:
	// The imported unbounded channel returns sender, then receiver. Removing
	// each endpoint with pop transfers a whole owner without a partial move.
	endpoints []Resource
}

pub struct RefreshPoll implements IClone {
pub:
	ready   bool
	closed  bool
	session oauth.OAuthSession
}

pub struct FlowError implements IError {
pub:
	message     string
	oauth_error string
}

pub fn (err &FlowError) msg() string { return err.message.clone() }

pub fn (_ &FlowError) code() int { return 0 }

fn error_context(err IError, context string) IError {
	mut kind := ''
	if err is FlowError { kind = err.oauth_error.clone() }
	if err is oauth.OAuthTokenError { kind = err.error.clone() }
	return FlowError{ message: '${context}: ${err.msg()}', oauth_error: kind }
}

pub struct CredentialOption implements IClone {
pub:
	present bool
	value   Credential
}

pub struct SessionOption implements IClone {
pub:
	present bool
	value   oauth.OAuthSession
}

pub struct PathValue implements IClone {
pub:
	value string
}

pub struct OptionalPath implements IClone {
pub:
	owners []arc.Arc[contextserverstore.PathValue]
}

pub fn path_value(value string) OptionalPath {
	return OptionalPath{ owners: [arc.new(PathValue{ value: value })] }
}

fn (path &OptionalPath) clone() OptionalPath {
	mut owners := []arc.Arc[contextserverstore.PathValue]{}
	for i := 0; i < path.owners.len; i++ { owners << path.owners[i].clone() }
	return OptionalPath{ owners: owners }
}

pub fn (path &OptionalPath) text() ?string {
	if path.owners.len == 0 { return none }
	return path.owners[0].get().value.clone()
}

fn paths_equal(left &OptionalPath, right &OptionalPath) bool {
	if left.owners.len != right.owners.len { return false }
	if left.owners.len == 0 { return true }
	return left.owners[0].get().value == right.owners[0].get().value
}
