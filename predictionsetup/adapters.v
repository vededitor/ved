// SPDX-License-Identifier: GPL-3.0-or-later
// Typed boundaries for dependencies of edit_prediction_provider_setup.rs.
module predictionsetup

import sync.arc

pub const codestral_api_url = 'https://codestral.mistral.ai'
pub const mercury_credentials_url = 'https://api.inceptionlabs.ai/v1/edit/completions'

pub struct NativeLease implements Owned, Drop {
pub:
	id      u64
	release fn (u64) @[required]
mut:
	released bool
}

pub fn (mut lease NativeLease) drop() {
	if !lease.released {
		lease.released = true
		lease.release(lease.id)
	}
}

pub struct Handle implements Owned, IClone, Drop {
	owner arc.Arc[NativeLease]
}

pub struct WeakHandle implements Owned, IClone, Drop {
	owner arc.Weak[NativeLease]
}

pub fn new_handle(id u64, release fn (u64)) Handle {
	return Handle{ owner: arc.new(NativeLease{ id: id, release: release }) }
}

pub fn (handle &Handle) clone() Handle { return Handle{ owner: handle.owner.clone() } }

pub fn (handle &Handle) id() u64 { return handle.owner.get().id }

pub fn (handle &Handle) strong_count() int { return handle.owner.strong_count() }

pub fn (handle &Handle) downgrade() WeakHandle {
	return WeakHandle{ owner: handle.owner.downgrade() }
}

pub fn (handle &WeakHandle) clone() WeakHandle { return WeakHandle{ owner: handle.owner.clone() } }

pub fn (handle &WeakHandle) upgrade() ?Handle {
	owner := handle.owner.upgrade() or { return none }
	return Handle{ owner: owner }
}

pub fn (mut handle Handle) drop() { handle.owner.drop() }

pub fn (mut handle WeakHandle) drop() { handle.owner.drop() }

pub enum Provider {
	none
	copilot
	zed
	codestral
	ollama
	open_ai_compatible_api
	mercury
}

// This imported enum's display names are preserved from settings_content.
pub fn (provider Provider) display_name() ?string {
	return match provider {
		.none { none }
		.copilot { 'GitHub Copilot' }
		.zed { 'Zed AI' }
		.codestral { 'Codestral' }
		.ollama { 'Ollama' }
		.open_ai_compatible_api { 'OpenAI-Compatible API' }
		.mercury { 'Mercury' }
	}
}

pub enum ApiProvider {
	mercury
	codestral
	open_ai_compatible
}

pub struct ApiKeySnapshot implements Owned {
pub:
	has_key          bool
	env_var_name     string
	from_environment bool
}

pub enum PollState {
	pending
	succeeded
	failed
}

pub enum ConfigurationMode {
	edit_prediction
}

// The constructor retains this executable, non-copy callback. It queries the
// current global auth each time the native configuration view invokes it.
pub struct CopilotAuthentication implements Owned {}

pub fn (callback &CopilotAuthentication) is_authenticated(mut runtime Runtime) bool {
	app_state := runtime.global_app_state()
	mut auth := runtime.try_get_or_init_copilot(app_state) or { return false }
	defer { auth.drop() }
	return runtime.copilot_is_authenticated(&auth)
}

pub type CurrentUrl = fn (mut Runtime) string

pub fn mercury_url(mut runtime Runtime) string { return mercury_credentials_url }

pub fn codestral_url(mut runtime Runtime) string { return runtime.current_codestral_url() }

pub fn open_ai_compatible_url(mut runtime Runtime) string {
	return runtime.current_open_ai_compatible_url()
}

// Native futures are represented by owned leases; load completion is polled by
// KeyLoadTask below. Store tasks are transferred to the native detached executor.
pub interface Runtime {
mut:
	current_provider() Provider
	available_providers() []Provider
	global_filesystem() Handle
	set_completion_provider(filesystem Handle, provider Provider)
	global_credentials_provider() Handle
	api_key_state(provider ApiProvider) Handle
	api_key_snapshot(state &Handle) ApiKeySnapshot
	current_codestral_url() string
	current_open_ai_compatible_url() string
	load_key_if_needed(state &Handle, url string, credentials Handle) NativeLease
	poll_key_load(task &NativeLease) PollState
	schedule_key_load_poll()
	register_key_load_wait(task &NativeLease)
	notify_page(page &Handle)
	store_key(state &Handle, url string, value ?string, credentials Handle) NativeLease
	detach_and_log_error(task NativeLease)
	global_app_state() Handle
	try_get_or_init_copilot(app_state Handle) ?Handle
	copilot_is_authenticated(auth &Handle) bool
	new_copilot_configuration(callback CopilotAuthentication, mode ConfigurationMode) Handle
	render_sub_page_items_section(page &Handle, fields []IndexedSettingItem, sub_page bool) Node
}
