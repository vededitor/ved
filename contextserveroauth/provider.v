// SPDX-License-Identifier: GPL-3.0-or-later
module contextserveroauth

import sync.arc

pub fn new_provider(session OAuthSession, host Host, refresh_sender_ids []u64) McpOAuthTokenProvider {
	if refresh_sender_ids.len > 1 { panic('OAuth provider accepts at most one refreshed-session sender') }
	shared data := ProviderData{session: session}
	return McpOAuthTokenProvider{core: arc.new(ProviderCore{data: data, host: host, senders: refresh_sender_ids})}
}

pub fn (provider &McpOAuthTokenProvider) clone() McpOAuthTokenProvider {
	return McpOAuthTokenProvider{core: provider.core.clone()}
}

@[markused]
pub fn (mut provider McpOAuthTokenProvider) drop() { provider.core.drop() }

@[markused]
fn (mut core ProviderCore) drop() {
	lock core.data { core.data.session = OAuthSession{} }
	close_senders(&core.host, &core.senders)
	core.senders.clear()
	core.host.drop()
}

fn close_senders(host &Host, senders &[]u64) {
	service := host.core.get()
	for sender in senders { service.api.close_sender(service.id, sender) }
}

pub fn provider_count(provider &McpOAuthTokenProvider) u64 { return provider.core.strong_count() }

pub fn (provider &McpOAuthTokenProvider) session_snapshot() OAuthSession {
	core := provider.core.get()
	mut snapshot := OAuthSession{}
	rlock core.data { snapshot = core.data.session.clone() }
	return snapshot
}

pub fn access_token_is_expired(tokens &OAuthTokens, current Instant) bool {
	if !tokens.expires_at.present { return false }
	// SystemTime::checked_add returns None on overflow, so this predicate is
	// false in that case. Preserve subsecond comparisons at the 30s boundary.
	if current.seconds > i64(9223372036854775807) - 30 { return false }
	buffered := current.seconds + 30
	return tokens.expires_at.value.seconds < buffered
		|| (tokens.expires_at.value.seconds == buffered && tokens.expires_at.value.nanoseconds <= current.nanoseconds)
}

pub fn (provider &McpOAuthTokenProvider) access_token() Text {
	core := provider.core.get()
	mut result := Text{}
	rlock core.data {
		if !core.data.session.tokens.expires_at.present
			|| !access_token_is_expired(&core.data.session.tokens, now(&core.host)) {
			result = some_text(core.data.session.tokens.access_token.clone())
		}
	}
	return result
}

pub fn (provider &McpOAuthTokenProvider) try_refresh() !bool {
	core := provider.core.get()
	mut input := RefreshInput{}
	rlock core.data {
		if core.data.session.tokens.refresh_token.present {
			input = RefreshInput{refresh_token: core.data.session.tokens.refresh_token.clone(),
				token_endpoint: core.data.session.token_endpoint.clone(), resource: core.data.session.resource.clone(),
				client_id: core.data.session.client_registration.client_id.clone(),
				client_secret: core.data.session.client_registration.client_secret.clone()}
		}
	}
	if !input.refresh_token.present { return false }
	resource := canonical_server_uri(&input.resource)
	// No session lock is held during HTTP. Concurrent refreshes retain the
	// original source's completion order, with the last completion winning.
	mut new_tokens := refresh_tokens(&core.host, &input.token_endpoint,
		&input.refresh_token.value, &input.client_id,
		&resource, &input.client_secret) or {
		log_message(&core.host, true, 'OAuth token refresh failed: ${err.msg()}')
		return false
	}
	if !new_tokens.refresh_token.present {
		new_tokens.refresh_token = input.refresh_token.clone()
	}
	lock core.data {
		core.data.session.tokens = new_tokens
		if core.senders.len > 0 {
			// The unbounded send is attempted under the same lock, after the
			// session update. A closed persistence receiver is deliberately ignored.
			update := core.data.session.clone()
			service := core.host.core.get()
			service.api.notify_session(service.id, core.senders[0], &update) or {}
		}
	}
	return true
}

pub fn consume_provider(provider McpOAuthTokenProvider) { _ = provider_count(&provider) }
