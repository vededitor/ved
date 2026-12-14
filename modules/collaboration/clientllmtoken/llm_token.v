// Port of crates/client/src/llm_token.rs (rank 1317).
module clientllmtoken

import modules.llm.providers.cloudllmclient

pub interface NeedsLlmTokenRefresh {
	// Returns whether the LLM token needs to be refreshed.
	needs_llm_token_refresh() bool
}

// Sibling HTTP response adapter; header names are case-insensitive.
pub struct ResponseHeaders {
pub:
	headers map[string]string
}

pub fn (response &ResponseHeaders) needs_llm_token_refresh() bool {
	for name, _ in response.headers {
		lower := name.to_lower()
		if lower == cloudllmclient.expired_llm_token_header_name || lower == cloudllmclient.outdated_llm_token_header_name {
			return true
		}
	}
	return false
}

enum TokenRefreshMode {
	refresh
	clear_and_refresh
}

pub enum MessageToClient {
	user_updated
	notifications_updated
	settings_updated
}

pub enum UserEvent {
	organization_changed
	other
}

// Stable handles refer to the host-owned shared token, client and user store.
// Cloning a token handle preserves shared state, not a snapshot of a secret.
pub struct LlmApiToken {
pub:
	handle u64
}

pub struct LlmTokenRefreshedEvent {}

// Sibling client, cloud token and V UI application context boundary.
// Host registrations hold weak listener IDs and detach when released.
pub interface TokenHost {
mut:
	new_token() !LlmApiToken
	current_organization(user_store u64) ?string
	refresh_llm_token(client u64, token LlmApiToken, organization_id &string) !
	clear_and_refresh_llm_token(client u64, token LlmApiToken, organization_id &string) !
	clear(token LlmApiToken) !
	allocate_listener() !u64
	add_message_handler(client u64, listener u64) !
	subscribe_user(user_store u64, listener u64) !u64
	watch_status(client u64, listener u64, token LlmApiToken) !u64
	set_global_listener(listener u64) !
	global_token() !LlmApiToken
	listener_alive(listener u64) bool
	emit_refreshed(listener u64)
	log_error(message string)
	release_subscription(subscription u64)
	cancel_task(task u64)
	release_listener(listener u64)
}

pub struct RefreshLlmTokenListener {
pub:
	client u64
	user_store u64
	llm_api_token LlmApiToken
	id u64
mut:
	clear_llm_token_on_sign_out u64
	subscription u64
}

pub fn register(client u64, user_store u64, mut host TokenHost) !RefreshLlmTokenListener {
	id := host.allocate_listener()!
	token := host.new_token() or {
		host.release_listener(id)
		return err
	}
	host.add_message_handler(client, id) or {
		host.release_listener(id)
		return err
	}
	subscription := host.subscribe_user(user_store, id) or {
		host.release_listener(id)
		return err
	}
	task := host.watch_status(client, id, token) or {
		host.release_subscription(subscription)
		host.release_listener(id)
		return err
	}
	host.set_global_listener(id) or {
		host.cancel_task(task)
		host.release_subscription(subscription)
		host.release_listener(id)
		return err
	}
	return RefreshLlmTokenListener{client: client, user_store: user_store, llm_api_token: token, id: id, clear_llm_token_on_sign_out: task, subscription: subscription}
}

pub fn global_llm_token(mut host TokenHost) !LlmApiToken {
	return host.global_token()
}

pub fn (listener &RefreshLlmTokenListener) refresh(mode TokenRefreshMode, mut host TokenHost) ! {
	organization := host.current_organization(listener.user_store) or {
		return error('No organization selected.')
	}
	match mode {
		.refresh { host.refresh_llm_token(listener.client, listener.llm_api_token, &organization)! }
		.clear_and_refresh { host.clear_and_refresh_llm_token(listener.client, listener.llm_api_token, &organization)! }
	}
	if host.listener_alive(listener.id) {
		host.emit_refreshed(listener.id)
	}
}

pub fn (listener &RefreshLlmTokenListener) handle_refresh_llm_token(message MessageToClient, mut host TokenHost) {
	if !host.listener_alive(listener.id) { return }
	match message {
		.user_updated {
			listener.refresh(.refresh, mut host) or { host.log_error(err.msg()) }
		}
		.notifications_updated, .settings_updated {}
	}
}

pub fn (listener &RefreshLlmTokenListener) on_user_event(event UserEvent, mut host TokenHost) {
	if event == .organization_changed && host.listener_alive(listener.id) {
		listener.refresh(.clear_and_refresh, mut host) or { host.log_error(err.msg()) }
	}
}

pub fn (listener &RefreshLlmTokenListener) on_status(signed_out bool, mut host TokenHost) ! {
	if signed_out { host.clear(listener.llm_api_token)! }
}

// The V UI host must invoke this when releasing the application listener.
pub fn (mut listener RefreshLlmTokenListener) close(mut host TokenHost) {
	host.cancel_task(listener.clear_llm_token_on_sign_out)
	host.release_subscription(listener.subscription)
	host.release_listener(listener.id)
	listener.clear_llm_token_on_sign_out = 0
	listener.subscription = 0
}
