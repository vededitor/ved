// SPDX-License-Identifier: GPL-3.0-or-later
module bedrock

import sync.arc

pub enum HostOperationKind {
	subscribe_settings
	list_models
	load_catalog_cache
	fetch_catalog
	store_catalog_cache
	wait_catalog_refresh
	read_credentials
	write_credentials
	delete_credentials
	resolve_credentials
	converse_stream
	mantle_http
}

pub struct HostOperation implements IClone {
pub mut:
	kind               HostOperationKind
	target             ?WeakState
	rate_limiter_model string
	ticket             TaskTicket
	auth               ?Auth
	region             string
	endpoint           ?string
	profile_name       ?string
	deadline           i64
	path               string
	body               string
	credentials        ?Credentials
	request            ?BedrockRequest
	http_request       ?HttpRequest
	client_config      ?SdkConfig
	headers            map[string]string
}

struct CredentialOperation {
mut:
	kind        HostOperationKind
	task        TaskOwner
	generation  u64
	credentials ?Credentials
	auth        ?Auth
}

struct CredentialResolution {
mut:
	task       TaskOwner
	auth       Auth
	region     string
	generation u64
	deadline   i64
}

pub struct ExpiringCredentials implements IClone {
pub mut:
	auth        ?Auth
	region      string
	credentials Credentials
}

pub struct AuthResolution implements IClone {
pub mut:
	ticket TaskTicket
	ready  bool
	auth   ?RequestAuth
	error  ?string
}

pub struct StateSnapshot implements IClone {
pub mut:
	auth                          ?Auth
	settings                      Settings
	credentials_from_env          bool
	credential_delete_error       ?string
	expiring_credentials          ?ExpiringCredentials
	auth_generation               u64
	model_catalog                 ?Catalog
	list_models_error             ?string
	capability_catalog            Catalog
	last_capability_catalog_error ?string
	environment                   map[string]string
}

pub struct State {
pub mut:
	auth                          ?Auth
	settings                      Settings
	credentials_from_env          bool
	credential_delete_error       ?string
	expiring_credentials          ?ExpiringCredentials
	auth_generation               u64
	model_catalog                 ?Catalog
	list_models_error             ?string
	capability_catalog            Catalog
	capability_catalog_cache_path string
	last_capability_catalog_error ?string
	environment                   map[string]string
	notifications                 u64
mut:
	services                        arc.Arc[NativeServices]
	next_id                         u64 = 1
	settings_subscription           ?TaskOwner
	fetch_models_task               ?TaskOwner
	listing_auth_id                 u64
	listing_region                  string
	listing_profile                 ?string
	listing_deadline                i64
	refresh_capability_catalog_task ?TaskOwner
	catalog_force_fetch             bool
	catalog_refresh_at              ?i64
	credential_operations           []CredentialOperation
	credential_results              map[u64]string
	auth_resolutions                map[u64]CredentialResolution
	auth_results                    map[u64]AuthResolution
	effects                         []HostOperation
}

pub fn new_state(settings Settings, services arc.Arc[NativeServices], cache_path string, environment map[string]string) State {
	mut state := State{ settings: settings, services: services, capability_catalog_cache_path: cache_path, environment: environment }
	task := state.task()
	state.effects << HostOperation{ kind: .subscribe_settings, ticket: task.ticket() }
	state.settings_subscription = task
	return state
}

pub fn (state &State) snapshot() StateSnapshot {
	return StateSnapshot{ auth: clone_auth_option(state.auth), settings: state.settings.clone(), credentials_from_env: state.credentials_from_env, credential_delete_error: state.credential_delete_error, expiring_credentials: state.expiring_credentials, auth_generation: state.auth_generation, model_catalog: state.model_catalog, list_models_error: state.list_models_error, capability_catalog: state.capability_catalog.clone(), last_capability_catalog_error: state.last_capability_catalog_error, environment: state.environment.clone() }
}

fn clone_auth_option(value ?Auth) ?Auth {
	if auth := value { return auth.clone() }
	return none
}

pub fn (credentials Credentials) into_auth() ?Auth {
	if key := credentials.bearer_token {
		if key.len > 0 { return Auth{ kind: .api_key, api_key: key.clone() } }
	}
	if credentials.access_key_id.len > 0 && credentials.secret_access_key.len > 0 {
		mut token := ?string(none)
		if value := credentials.session_token {
			if value.len > 0 { token = value.clone() }
		}
		return Auth{ kind: .iam_credentials, access_key_id: credentials.access_key_id.clone(), secret_access_key: credentials.secret_access_key.clone(), session_token: token }
	}
	return none
}

pub fn environment_bearer_token(environment &map[string]string) ?string {
	if token := environment['AWS_BEARER_TOKEN_BEDROCK'] { return token.clone() }
	if token := environment['AWS_BEARER_TOKEN'] { return token.clone() }
	return none
}

pub fn bedrock_region(settings &Settings, environment &map[string]string) string {
	if region := environment['ZED_AWS_REGION'] {
		if region.len > 0 { return region.clone() }
	}
	return settings.region or { 'us-east-1' }
}

pub fn (state &State) get_region() string {
	return bedrock_region(&state.settings, &state.environment)
}

pub fn (state &State) get_allow_global() bool { return state.settings.allow_global or { false } }

pub fn (state &State) get_guardrail_config() (?string, ?string) {
	return state.settings.guardrail_identifier, state.settings.guardrail_version
}

pub fn (state &State) is_authenticated() bool { return state.auth != none }

pub fn (state &State) settings_auth() ?Auth {
	kind := state.settings.authentication_method or { return none }
	profile := state.settings.profile_name or { 'default' }
	return match kind {
		.automatic { Auth{ kind: .automatic } }
		.named_profile, .single_sign_on { Auth{ kind: kind, profile_name: profile } }
		.api_key, .iam_credentials { none }
	}
}

pub fn (mut state State) set_auth(auth ?Auth) {
	state.auth = auth
	state.expiring_credentials = none
	state.auth_generation++
}

pub fn (mut state State) change_auth(auth ?Auth, from_environment bool, now i64) {
	state.set_auth(auth)
	state.credentials_from_env = from_environment
	state.model_catalog = none
	state.list_models_error = none
	state.restart_fetch_models_task(now)
	state.notifications++
}

pub fn (mut state State) sync_settings(settings Settings, now i64) {
	if state.settings == settings { return }
	method := settings.authentication_method or { AuthMethod.api_key }
	auth_changed := state.settings.authentication_method != settings.authentication_method || (method in [
		.named_profile,
		.single_sign_on,
	] && state.settings.profile_name != settings.profile_name)
	region_changed := state.get_region() != bedrock_region(&settings, &state.environment)
	endpoint_changed := state.settings.endpoint != settings.endpoint
	state.settings = settings
	if auth_changed {
		mut auth := state.settings_auth()
		if auth == none {
			if old := state.auth_copy() {
				if old.kind in [.iam_credentials, .api_key] { auth = old.clone() }
			}
		}
		from_env := auth == state.auth && state.credentials_from_env
		was_authenticated := state.is_authenticated()
		state.change_auth(auth, from_env, now)
		if was_authenticated && !state.is_authenticated() { state.authenticate(now) }
	} else if region_changed || endpoint_changed {
		state.expiring_credentials = none
		state.model_catalog = none
		state.list_models_error = none
		state.restart_fetch_models_task(now)
	}
	state.notifications++
}

pub fn (state &State) uses_custom_endpoint() bool {
	if endpoint := state.settings.endpoint { return endpoint.len > 0 }
	return false
}

pub fn (state &State) uses_public_catalog() bool {
	return state.is_authenticated() && state.model_catalog == none && (state.uses_custom_endpoint() || state.list_models_error != none)
}

fn (mut state State) task() TaskOwner {
	id := state.next_id
	state.next_id++
	return TaskOwner{ id: id, lease: arc.new(TaskLease{ id: id, services: state.services.clone(), control: arc.new(TaskControl{ finished: arc.new_atomic(false), cancelled: arc.new_atomic(false) }) }) }
}

pub fn (mut state State) take_effects() []HostOperation {
	effects := state.effects.clone()
	state.effects = []HostOperation{}
	return effects
}

pub fn (mut state State) restart_fetch_models_task(now i64) {
	// Replacing the owner cancels old native work and invalidates its weak ticket.
	state.cancel_listing_task()
	if !state.is_authenticated() {
		state.refresh_capability_catalog_task = none
		state.last_capability_catalog_error = none
		state.catalog_refresh_at = none
		return
	}
	if state.refresh_capability_catalog_task == none {
		state.refresh_capability_catalog(false, now)
	}
	if state.uses_custom_endpoint() { return }
	task := state.task()
	state.listing_deadline = now + list_models_timeout
	state.listing_region = state.get_region()
	state.listing_profile = aws_profile_name(state.auth)
	state.fetch_models_task = task
	environment := state.environment.clone()
	resolved := state.resolve_cached_request_auth(&environment, now)
	if resolved.ready {
		state.dispatch_model_listing(resolved)
	} else {
		state.listing_auth_id = resolved.ticket.id
	}
}

pub fn (mut state State) complete_model_listing(id u64, catalog ?Catalog, failure ?string) bool {
	if mut task := state.listing_task_copy() {
		defer { task.drop() }
		if task.id != id { return false }
		task.finish()
	} else {
		return false
	}
	state.fetch_models_task = none
	if message := failure {
		state.list_models_error = message.clone()
	} else if models := catalog {
		state.model_catalog = models.clone()
		state.list_models_error = none
	} else {
		state.list_models_error = 'Bedrock listing returned no catalog'
	}
	state.notifications++
	return true
}

pub fn (mut state State) refresh_capability_catalog(fetch_now bool, now i64) TaskTicket {
	state.refresh_capability_catalog_task = none
	task := state.task()
	ticket := task.ticket()
	state.catalog_force_fetch = fetch_now
	state.catalog_refresh_at = none
	state.effects << HostOperation{
		kind:     if state.capability_catalog.models.len == 0 {
			.load_catalog_cache
		} else {
			.fetch_catalog
		}
		ticket:   ticket.clone()
		path:     state.capability_catalog_cache_path.clone()
		deadline: now
	}
	state.refresh_capability_catalog_task = task
	return ticket
}

pub fn (mut state State) complete_catalog_cache(id u64, catalog ?Catalog, fresh bool, now i64) bool {
	if mut task := state.catalog_task_copy() {
		defer { task.drop() }
		if task.id != id { return false }
	} else {
		return false
	}
	mut is_fresh := false
	if cached := catalog {
		state.capability_catalog = cached.clone()
		state.notifications++
		is_fresh = fresh && !state.catalog_force_fetch
	}
	if is_fresh { state.schedule_catalog_refresh(now) } else { state.request_catalog_fetch(now) }
	return true
}

fn (mut state State) request_catalog_fetch(now i64) {
	if mut task := state.catalog_task_copy() {
		defer { task.drop() }
		state.effects << HostOperation{ kind: .fetch_catalog, ticket: task.ticket(), path: state.capability_catalog_cache_path.clone(), deadline: now }
	}
	state.catalog_refresh_at = none
}

fn (mut state State) schedule_catalog_refresh(now i64) {
	state.catalog_refresh_at = now + catalog_refresh_interval
	if mut task := state.catalog_task_copy() {
		defer { task.drop() }
		state.effects << HostOperation{ kind: .wait_catalog_refresh, ticket: task.ticket(), deadline: now + catalog_refresh_interval }
	}
}

pub fn (mut state State) complete_capability_fetch(id u64, catalog ?Catalog, cache_body string, failure ?string, now i64) bool {
	if mut task := state.catalog_task_copy() {
		defer { task.drop() }
		if task.id != id { return false }
	} else {
		return false
	}
	if message := failure {
		state.last_capability_catalog_error = message.clone()
	} else if models := catalog {
		state.capability_catalog = models.clone()
		state.last_capability_catalog_error = none
		if mut task := state.catalog_task_copy() {
			defer { task.drop() }
			state.effects << HostOperation{ kind: .store_catalog_cache, ticket: task.ticket(), path: state.capability_catalog_cache_path.clone(), body: cache_body }
		}
	}
	state.notifications++
	state.schedule_catalog_refresh(now)
	return true
}

pub fn (mut state State) tick(now i64) {
	if due := state.catalog_refresh_at {
		if now >= due { state.request_catalog_fetch(now) }
	}
	if state.fetch_models_task != none && now >= state.listing_deadline {
		state.cancel_listing_task()
		state.list_models_error = 'timed out listing Bedrock models'
		state.notifications++
	}
	mut expired := []u64{}
	for id in state.auth_resolutions.keys() {
		if now >= state.auth_resolutions[id].deadline { expired << id }
	}
	for id in expired { state.timeout_request_auth(id) }
}

pub fn (state &State) listing_message() ?ListingMessage {
	if state.model_catalog != none {
		message := state.list_models_error or { return none }
		return ListingMessage{ text: 'Zed keeps the earlier account list, which may be out of date. ${message}', warning: true }
	}
	if state.uses_public_catalog() {
		reason := state.list_models_error or { 'A custom endpoint is configured.' }
		return ListingMessage{ text: 'Zed shows the models that models.dev lists for your Region. ${reason}', warning: state.list_models_error != none }
	}
	return none
}

pub struct ListingMessage implements IClone {
pub:
	text    string
	warning bool
}

fn (state &State) listing_task_copy() ?TaskInfo {
	if task := state.fetch_models_task { return task.info() }
	return none
}

fn (state &State) catalog_task_copy() ?TaskInfo {
	if task := state.refresh_capability_catalog_task { return task.info() }
	return none
}

fn (state &State) auth_copy() ?Auth {
	if value := state.auth { return value.clone() }
	return none
}

fn (state &State) credentials_cache_copy() ?ExpiringCredentials {
	if value := state.expiring_credentials { return value.clone() }
	return none
}

fn (snapshot &StateSnapshot) model_catalog_copy() ?Catalog {
	if value := snapshot.model_catalog { return value.clone() }
	return none
}

fn (mut state State) cancel_listing_task() {
	state.fetch_models_task = none
	if state.listing_auth_id != 0 {
		state.auth_resolutions.delete(state.listing_auth_id)
		state.auth_results.delete(state.listing_auth_id)
		state.listing_auth_id = 0
	}
}

fn (mut state State) dispatch_model_listing(resolved AuthResolution) {
	mut task := state.listing_task_copy() or { return }
	defer { task.drop() }
	if message := resolved.error {
		state.complete_model_listing(task.id, none, message.clone())
		return
	}
	request_auth := resolved.request_auth_copy() or {
		state.complete_model_listing(task.id, none, 'AWS credential resolution returned no credentials')
		return
	}
	state.effects << HostOperation{
		kind:          .list_models
		ticket:        task.ticket()
		auth:          state.auth_copy()
		region:        state.listing_region.clone()
		profile_name:  state.listing_profile
		deadline:      state.listing_deadline
		client_config: build_control_plane_client(request_auth, state.listing_profile, state.listing_region.clone())
	}
}

fn (mut state State) resume_listing_auth(id u64) {
	if state.listing_auth_id != id { return }
	resolved := state.request_auth_result(id) or { return }
	state.auth_results.delete(id)
	state.listing_auth_id = 0
	state.dispatch_model_listing(resolved)
}

fn (resolved &AuthResolution) request_auth_copy() ?RequestAuth {
	if value := resolved.auth { return value.clone() }
	return none
}
