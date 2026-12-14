// SPDX-License-Identifier: GPL-3.0-or-later
module copilotchat

import modules.llm.chatcompletion
import encoding.utf8
import sync.arc

pub enum StatusKind {
	starting
	signed_out
	signing_in
	authorized
	error
}

pub struct ErrorMessage implements IClone {
pub:
	text string
}

pub struct Status implements IClone {
pub:
	kind        StatusKind
	device_flow []DeviceFlow
	errors      []arc.Arc[copilotchat.ErrorMessage]
}

fn (status &Status) clone() Status {
	mut errors := []arc.Arc[copilotchat.ErrorMessage]{}
	for item in status.errors { errors << item.clone() }
	return Status{ kind: status.kind, device_flow: status.device_flow.clone(), errors: errors }
}

struct ChatState implements Owned {
mut:
	status               Status
	oauth_token          OptionalText
	api_endpoint         OptionalText
	configuration        Configuration
	models               []Model
	models_loaded        bool
	client               arc.Arc[copilotchat.Resource]
	credentials_provider arc.Arc[copilotchat.Resource]
	load_task            []AuthTask
	sign_in_task         []AuthTask
}

struct SnapshotData implements Owned {
	token                OptionalText
	endpoint             OptionalText
	configuration        Configuration
	client               arc.Arc[copilotchat.Resource]
	credentials_provider arc.Arc[copilotchat.Resource]
}

struct Snapshot implements Owned, Drop {
	data arc.Arc[copilotchat.SnapshotData]
mut:
	released bool
}

@[markused]
fn (mut captured Snapshot) drop() {
	if captured.released { return }
	captured.released = true
	captured.data.drop()
}

fn (cell &ChatCell) snapshot() Snapshot {
	guard := cell.borrow_mut()
	result := Snapshot{ data: arc.new(SnapshotData{ token: guard.data.oauth_token.clone(), endpoint: guard.data.api_endpoint.clone(), configuration: guard.data.configuration.clone(), client: guard.data.client.clone(), credentials_provider: guard.data.credentials_provider.clone() }) }
	drop_owned(guard)
	return result
}

pub fn oauth_token_from_env(host &Host) ?string {
	if token := host.env(&copilot_oauth_env_var) { return token }
	return host.env(&github_copilot_oauth_env_var)
}

pub fn load_stored_token(provider &arc.Arc[copilotchat.Resource], configuration &Configuration, host &Host) ?string {
	url := configuration.credentials_url()
	credential := host.read_credentials(provider.get(), &url) or { return none }
	if !credential.present { return none }
	text := credential.token.bytestr()
	if !utf8.validate_str(text) { return none }
	return text
}

pub fn init(client arc.Arc[copilotchat.Resource], credentials arc.Arc[copilotchat.Resource], configuration Configuration, id u64, host &Host) ! {
	owner := new(client, credentials, configuration, id, host)!
	host.set_global(owner)
}

pub fn global(host &Host) ?arc.Arc[copilotchat.ChatCell] { return host.get_global() }

pub fn new(client arc.Arc[copilotchat.Resource], credentials arc.Arc[copilotchat.Resource], configuration Configuration, id u64, host &Host) !arc.Arc[copilotchat.ChatCell] {
	mut token := OptionalText{}
	if value := oauth_token_from_env(host) { token = OptionalText{ present: true, text: value } }
	owner := arc.new(ChatCell{ id: id, host: *host, data: ChatState{ status: Status{ kind: .starting }, oauth_token: token, configuration: configuration, client: client, credentials_provider: credentials } })
	{
		mut cell := unsafe { owner.get() }
		cell.mutex.value.init()
		cell.mutex.initialized = true
	}
	// Load a previously-stored token (or the one from the environment) and
	// fetch models if we end up authenticated.
	task := schedule(&owner, .initial_load, []Snapshot{})!
	{
		mut guard := owner.get().borrow_mut()
		guard.data.load_task << task
		drop_owned(guard)
	}
	return owner
}

pub fn (cell &ChatCell) status() Status {
	guard := cell.borrow_mut()
	value := guard.data.status.clone()
	drop_owned(guard)
	return value
}

pub fn (cell &ChatCell) is_authenticated() bool {
	guard := cell.borrow_mut()
	value := guard.data.oauth_token.present
	drop_owned(guard)
	return value
}

// The returned guard ties the model slice to the borrow of the state owner.
// The lock is released when the caller drops the view, never while it is live.
pub struct ModelsView['a] implements Owned, Drop {
	guard ChatGuard['a]
}

pub fn (cell &'a ChatCell) models['a]() ModelsView['a] {
	return ModelsView{ guard: cell.borrow_mut() }
}

pub fn (view &ModelsView) is_present() bool { return view.guard.data.models_loaded }

pub fn (view &'b ModelsView['a]) values['a, 'b]() &'b []Model { return &view.guard.data.models }

@[markused]
fn (mut view ModelsView) drop() { view.guard.drop() }

pub enum AuthJobKind {
	initial_load
	configuration_load
	sign_in
	sign_out
}

pub struct AuthJob implements Owned {
	kind     AuthJobKind
	target   arc.Weak[copilotchat.ChatCell]
	control  arc.Arc[copilotchat.TaskCell]
	captures []Snapshot
	host     Host
}

fn schedule(owner &arc.Arc[copilotchat.ChatCell], kind AuthJobKind, captures []Snapshot) !AuthTask {
	control := new_task_cell()
	host := owner.get().host
	job := AuthJob{ kind: kind, target: owner.downgrade(), control: control.clone(), captures: captures, host: host }
	native := host.enqueue_auth(job)!
	return AuthTask{ control: control, native: native }
}

fn (job &AuthJob) checkpoint() ! {
	if job.control.get().cancelled() { return error('Copilot Chat task was cancelled') }
}

pub fn run_auth_job(job AuthJob) {
	defer { drop_owned(job) }
	job.execute() or {
		if job.kind == .sign_in && !job.control.get().cancelled() {
			text := 'Copilot agent sign-in failed: ${err.msg()}'
			job.host.log(.error, &text)
			job.set_error(err.msg()) or {}
		}
		job.control.get().finish(err.msg())
		return
	}
	job.control.get().finish('')
}

fn (job &AuthJob) set_error(message string) ! {
	job.checkpoint()!
	owner := job.target.upgrade() or { return error('Copilot Chat entity was released') }
	defer { drop_owned(owner) }
	{
		mut guard := owner.get().borrow_mut()
		guard.data.status = Status{ kind: .error, errors: [arc.new(ErrorMessage{ text: message })] }
		drop_owned(guard)
	}
	job.host.notify(owner.get().id)
}

fn (job &AuthJob) execute() ! {
	job.checkpoint()!
	if job.kind == .sign_out {
		captured := &job.captures[0]
		url := captured.data.get().configuration.credentials_url()
		job.host.delete_credentials(captured.data.get().credentials_provider.get(), &url) or { return error('deleting Copilot agent credentials from the keychain: ${err.msg()}') }
		job.checkpoint()!
		return
	}
	if job.kind == .sign_in {
		job.sign_in_flow()!
		return
	}
	if job.kind == .initial_load {
		owner := job.target.upgrade() or { return error('Copilot Chat entity was released') }
		captured := owner.get().snapshot()
		drop_owned(owner)
		defer { drop_owned(captured) }
		job.load(&captured, true)!
	} else {
		job.load(&job.captures[0], false)!
	}
}

fn (job &AuthJob) load(captured &Snapshot, use_environment bool) ! {
	mut token := OptionalText{}
	if use_environment && captured.data.get().token.present {
		token = captured.data.get().token.clone()
	} else if value := load_stored_token(&captured.data.get().credentials_provider, &captured.data.get().configuration, &job.host) {
		token = OptionalText{ present: true, text: value }
	}
	job.checkpoint()!
	owner := job.target.upgrade() or { return error('Copilot Chat entity was released') }
	defer { drop_owned(owner) }
	mut current := false
	{
		mut guard := owner.get().borrow_mut()
		if guard.data.configuration == captured.data.get().configuration {
			guard.data.oauth_token = token.clone()
			guard.data.status = Status{
				kind: if token.present {
					StatusKind.authorized
				} else {
					StatusKind.signed_out
				}
			}
			current = true
		}
		drop_owned(guard)
	}
	if !current { return }
	job.host.notify(owner.get().id)
	if token.present {
		update_models(&job.target, &job.host, &job.control) or {
			if job.kind == .configuration_load { job.set_error(err.msg())! } else { return err }
		}
	}
}

fn (job &AuthJob) sign_in_flow() ! {
	captured := &job.captures[0]
	device := job.host.request_device_code(captured.data.get().client.get(), &captured.data.get().configuration)!
	job.checkpoint()!
	{
		owner := job.target.upgrade() or { return error('Copilot Chat entity was released') }
		{
			mut guard := owner.get().borrow_mut()
			guard.data.status = Status{ kind: .signing_in, device_flow: [device.clone()] }
			drop_owned(guard)
		}
		job.host.notify(owner.get().id)
		drop_owned(owner)
	}
	token := job.host.poll_access_token(captured.data.get().client.get(), &captured.data.get().configuration, &device)!
	job.checkpoint()!
	url := captured.data.get().configuration.credentials_url()
	username := 'Bearer'
	bytes := token.bytes()
	job.host.write_credentials(captured.data.get().credentials_provider.get(), &url, &username, &bytes) or { return error('writing Copilot agent credentials to the keychain: ${err.msg()}') }
	job.checkpoint()!
	{
		owner := job.target.upgrade() or { return error('Copilot Chat entity was released') }
		{
			mut guard := owner.get().borrow_mut()
			guard.data.oauth_token = OptionalText{ present: true, text: token }
			guard.data.api_endpoint = OptionalText{}
			guard.data.status = Status{ kind: .authorized }
			drop_owned(guard)
		}
		job.host.notify(owner.get().id)
		drop_owned(owner)
	}
	update_models(&job.target, &job.host, &job.control)!
}

// Begins the GitHub OAuth device-code flow. Progress is reported through
// status; observe this entity to react to state changes.
pub fn sign_in(owner &arc.Arc[copilotchat.ChatCell]) ! {
	cell := owner.get()
	{
		mut guard := cell.borrow_mut()
		if guard.data.status.kind in [.signing_in, .authorized] {
			drop_owned(guard)
			return
		}
		cancel_tasks(mut guard.data.load_task)
		drop_owned(guard)
	}
	task := schedule(owner, .sign_in, [cell.snapshot()])!
	{
		mut guard := cell.borrow_mut()
		cancel_tasks(mut guard.data.sign_in_task)
		guard.data.sign_in_task << task
		drop_owned(guard)
	}
	cell.host.notify(cell.id)
}

pub fn sign_out(owner &arc.Arc[copilotchat.ChatCell]) !AuthTask {
	cell := owner.get()
	captured := cell.snapshot()
	{
		mut guard := cell.borrow_mut()
		guard.data.oauth_token = OptionalText{}
		guard.data.api_endpoint = OptionalText{}
		guard.data.models = []Model{}
		guard.data.models_loaded = false
		cancel_tasks(mut guard.data.load_task)
		cancel_tasks(mut guard.data.sign_in_task)
		guard.data.status = Status{ kind: .signed_out }
		drop_owned(guard)
	}
	cell.host.notify(cell.id)
	return schedule(owner, .sign_out, [captured])!
}

pub fn set_configuration(owner &arc.Arc[copilotchat.ChatCell], configuration Configuration) ! {
	cell := owner.get()
	{
		mut guard := cell.borrow_mut()
		same := guard.data.configuration == configuration
		guard.data.configuration = configuration
		if same {
			drop_owned(guard)
			return
		}
		guard.data.oauth_token = OptionalText{}
		guard.data.api_endpoint = OptionalText{}
		guard.data.models = []Model{}
		guard.data.models_loaded = false
		cancel_tasks(mut guard.data.sign_in_task)
		cancel_tasks(mut guard.data.load_task)
		guard.data.status = Status{ kind: .starting }
		drop_owned(guard)
	}
	cell.host.notify(cell.id)
	task := schedule(owner, .configuration_load, [cell.snapshot()])!
	{
		mut guard := cell.borrow_mut()
		guard.data.load_task << task
		drop_owned(guard)
	}
}

fn task_checkpoint(control &arc.Arc[copilotchat.TaskCell]) ! {
	if control.get().cancelled() { return error('Copilot Chat task was cancelled') }
}

fn update_models(target &arc.Weak[copilotchat.ChatCell], host &Host, control &arc.Arc[copilotchat.TaskCell]) ! {
	owner := target.upgrade() or { return error('Copilot Chat entity was released') }
	captured := owner.get().snapshot()
	drop_owned(owner)
	defer { drop_owned(captured) }
	if !captured.data.get().token.present {
		return error('OAuth token is missing while updating Copilot Chat models')
	}
	checks := [control.clone()]
	endpoint := resolve_api_endpoint_checked(target, &captured.data.get().token.text, &captured.data.get().configuration, &captured.data.get().client, host, &checks)!
	task_checkpoint(control)!
	models := get_models(captured.data.get().configuration.models_url(&endpoint), captured.data.get().token.text.clone(), captured.data.get().client.clone(), host)!
	task_checkpoint(control)!
	receiver := target.upgrade() or { return error('Copilot Chat entity was released') }
	{
		mut guard := receiver.get().borrow_mut()
		guard.data.models = models
		guard.data.models_loaded = true
		drop_owned(guard)
	}
	host.notify(receiver.get().id)
	drop_owned(receiver)
}

pub fn resolve_api_endpoint(target &arc.Weak[copilotchat.ChatCell], token &string, configuration &Configuration, client &arc.Arc[copilotchat.Resource], host &Host) !string {
	checks := []arc.Arc[copilotchat.TaskCell]{}
	return resolve_api_endpoint_checked(target, token, configuration, client, host, &checks)!
}

fn resolve_api_endpoint_checked(target &arc.Weak[copilotchat.ChatCell], token &string, configuration &Configuration, client &arc.Arc[copilotchat.Resource], host &Host, checks &[]arc.Arc[copilotchat.TaskCell]) !string {
	endpoint := discover_api_endpoint(token, configuration, client, host) or {
		if configuration.enterprise_uri != none { return err }
		text := 'Failed to discover Copilot API endpoint via GraphQL, falling back to ${default_api_endpoint}: ${err.msg()}'
		host.log(.warning, &text)
		default_api_endpoint.clone()
	}
	for control in checks { task_checkpoint(control)! }
	owner := target.upgrade() or { return error('Copilot Chat entity was released') }
	{
		mut guard := owner.get().borrow_mut()
		guard.data.api_endpoint = OptionalText{ present: true, text: endpoint.clone() }
		drop_owned(guard)
	}
	host.notify(owner.get().id)
	drop_owned(owner)
	return endpoint
}

struct AuthDetailsData implements Owned {
	client        arc.Arc[copilotchat.Resource]
	token         string
	endpoint      string
	configuration Configuration
}

pub struct AuthDetails implements Owned, Drop {
	data arc.Arc[copilotchat.AuthDetailsData]
mut:
	released bool
}

@[markused]
fn (mut details AuthDetails) drop() {
	if details.released { return }
	details.released = true
	details.data.drop()
}

pub fn (details &'a AuthDetails) client['a]() &'a arc.Arc[copilotchat.Resource] {
	return &details.data.get().client
}

pub fn (details &'a AuthDetails) token['a]() &'a string { return &details.data.get().token }

pub fn (details &'a AuthDetails) endpoint['a]() &'a string { return &details.data.get().endpoint }

pub fn (details &'a AuthDetails) configuration['a]() &'a Configuration {
	return &details.data.get().configuration
}

pub fn get_auth_details(owner &arc.Arc[copilotchat.ChatCell]) !AuthDetails {
	captured := owner.get().snapshot()
	defer { drop_owned(captured) }
	if !captured.data.get().token.present { return error('No OAuth token available') }
	mut endpoint := captured.data.get().endpoint.text.clone()
	if !captured.data.get().endpoint.present {
		weak := owner.downgrade()
		endpoint = resolve_api_endpoint(&weak, &captured.data.get().token.text, &captured.data.get().configuration, &captured.data.get().client, &owner.get().host)!
		drop_owned(weak)
	}
	return AuthDetails{ data: arc.new(AuthDetailsData{ client: captured.data.get().client.clone(), token: captured.data.get().token.text.clone(), endpoint: endpoint, configuration: captured.data.get().configuration.clone() }) }
}

pub fn stream_completion(owner arc.Arc[copilotchat.ChatCell], request Request, location ChatLocation, initiated bool) !CompletionStream {
	defer { drop_owned(owner) }
	details := get_auth_details(&owner)!
	defer { drop_owned(details) }
	return stream_chat_completion(details.client().clone(), details.token().clone(), details.configuration().chat_completions_url(details.endpoint()), request, initiated, location, &owner.get().host)!
}

pub fn stream_response(owner arc.Arc[copilotchat.ChatCell], request chatcompletion.JsonValue, location ChatLocation, initiated bool) !ExternalStream {
	defer { drop_owned(owner) }
	details := get_auth_details(&owner)!
	defer { drop_owned(details) }
	url := details.configuration().responses_url(details.endpoint())
	return owner.get().host.response_stream(details.client().get(), details.token(), &url, request, initiated, location)!
}

pub fn stream_messages_for_chat(owner arc.Arc[copilotchat.ChatCell], body string, location ChatLocation, initiated bool, beta ?string) !MessagesStream {
	defer { drop_owned(owner) }
	details := get_auth_details(&owner)!
	defer { drop_owned(details) }
	return stream_messages(details.client().clone(), details.token().clone(), details.configuration().messages_url(details.endpoint()), body, initiated, location, beta, &owner.get().host)!
}
