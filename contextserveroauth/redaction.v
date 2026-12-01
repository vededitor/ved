// SPDX-License-Identifier: GPL-3.0-or-later
module contextserveroauth

fn redacted_optional(value &Text) string {
	return if value.present { 'Some("[redacted]")' } else { 'None' }
}

fn display_optional(value &Text) string {
	return if value.present { 'Some(${json_quote(&value.value)})' } else { 'None' }
}

fn display_expiry(value Expiry) string {
	return if value.present { 'Some(${value.value.seconds}s + ${value.value.nanoseconds}ns)' } else { 'None' }
}

pub fn (value &OAuthClientRegistration) str() string {
	return 'OAuthClientRegistration { client_id: ${json_quote(&value.client_id)}, client_secret: ${redacted_optional(&value.client_secret)} }'
}

pub fn (value &OAuthTokens) str() string {
	return 'OAuthTokens { access_token: "[redacted]", refresh_token: ${redacted_optional(&value.refresh_token)}, expires_at: ${display_expiry(value.expires_at)} }'
}

pub fn (value &OAuthSession) str() string {
	return 'OAuthSession { token_endpoint: ${value.token_endpoint.serialized}, resource: ${value.resource.serialized}, client_registration: ${value.client_registration.str()}, tokens: ${value.tokens.str()} }'
}

pub fn (value &PkceChallenge) str() string {
	return 'PkceChallenge { verifier: "[redacted]", challenge: ${json_quote(&value.challenge)} }'
}

pub fn (value &TokenResponse) str() string {
	expires := if value.expires_in.present { 'Some(${value.expires_in.value})' } else { 'None' }
	return 'TokenResponse { access_token: "[redacted]", refresh_token: ${redacted_optional(&value.refresh_token)}, expires_in: ${expires}, token_type: ${display_optional(&value.token_type)} }'
}

pub fn (value &OAuthCallback) str() string {
	return 'OAuthCallback { code: "[redacted]", state: "[redacted]" }'
}

pub fn (value &OAuthTokenError) str() string { return value.msg() }

pub fn (value &OAuthTokenError) msg() string {
	mut message := 'OAuth token error: ${value.error}'
	if value.error_description.present { message += ' (${value.error_description.value})' }
	return message
}

pub fn (_ &OAuthTokenError) code() int { return 0 }

pub fn (_ &McpOAuthTokenProvider) str() string { return 'McpOAuthTokenProvider { session: [redacted] }' }
pub fn (_ &CallbackFuture) str() string { return 'CallbackFuture { native_receiver: [owned] }' }
