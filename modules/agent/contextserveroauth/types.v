// SPDX-License-Identifier: GPL-3.0-or-later
// Modified translation of Zed crates/context_server/src/oauth.rs at 1ee5d079.
module contextserveroauth

import sync.arc

pub const cimd_url = 'https://zed.dev/oauth/client-metadata.json'

// Explicit presence keeps None distinct from Some("") and Some([]).
pub struct Text implements IClone {
pub:
	present bool
	value string
}

pub fn some_text(value string) Text { return Text{present: true, value: value} }

pub struct StringList implements IClone {
pub:
	present bool
	values []string
}

pub struct Seconds implements Copy {
pub:
	present bool
	value u64
}

pub struct Instant implements Copy {
pub:
	seconds i64
	nanoseconds u32
}

pub struct Expiry implements Copy {
pub:
	present bool
	value Instant
}

pub enum HostKind {
	absent
	domain
	ipv4
	ipv6
}

// An owned, normalized snapshot of url::Url. The native parser must implement
// the pinned url crate's WHATWG normalization, including unusual IPv4 spelling,
// IDNA, default ports, escaped paths, opaque origins, and IPv6 formatting.
pub struct Url implements IClone {
pub mut:
	serialized string
	scheme string
	authority string
	host string
	host_kind HostKind
	ipv4 u32
	ipv6 [8]u16
	port int = -1
	path string
	query string
	query_present bool
	fragment string
	fragment_present bool
	origin string
	opaque_origin bool
	opaque_origin_id u64
}

pub struct UrlOption implements IClone {
pub:
	present bool
	value Url
}

pub struct ProtectedResourceMetadata implements IClone {
pub:
	resource Url
	authorization_servers []Url
	scopes_supported StringList
}

pub struct AuthServerMetadata implements IClone {
pub:
	issuer Url
	authorization_endpoint Url
	token_endpoint Url
	registration_endpoint UrlOption
	scopes_supported StringList
	grant_types_supported StringList
	code_challenge_methods_supported StringList
	client_id_metadata_document_supported bool
}

pub struct OAuthClientRegistration implements IClone {
pub:
	client_id string
	client_secret Text
}

pub struct OAuthTokens implements IClone {
pub mut:
	access_token string
	refresh_token Text
	expires_at Expiry
}

pub struct OAuthDiscovery implements IClone {
pub:
	resource_metadata ProtectedResourceMetadata
	auth_server_metadata AuthServerMetadata
	scopes []string
}

pub struct OAuthSession implements IClone {
pub:
	token_endpoint Url
	resource Url
	client_registration OAuthClientRegistration
pub mut:
	tokens OAuthTokens
}

pub enum BearerError {
	invalid_request
	invalid_token
	insufficient_scope
	other
}

pub struct BearerErrorOption implements Copy {
pub:
	present bool
	value BearerError
}

pub struct WwwAuthenticate implements IClone {
pub:
	resource_metadata UrlOption
	scope StringList
	error BearerErrorOption
	error_description Text
}

pub enum RegistrationKind {
	cimd
	dcr
	unavailable
}

pub struct ClientRegistrationStrategy implements IClone {
pub:
	kind RegistrationKind
	client_id string
	registration_endpoint Url
}

pub struct PkceChallenge implements IClone {
pub:
	verifier string
	challenge string
}

pub struct TokenResponse implements IClone {
pub:
	access_token string
	refresh_token Text
	expires_in Seconds
	token_type Text
}

pub struct OAuthTokenError implements IClone {
pub:
	error string
	error_description Text
}

pub struct Pair implements IClone {
pub:
	key string
	value string
}

pub struct DcrBody implements IClone {
pub:
	client_name string = 'Zed'
	redirect_uris []string
	grant_types []string
	response_types []string = ['code']
	token_endpoint_auth_method string = 'none'
	scope Text
}

pub struct HttpRequest implements IClone {
pub:
	method string
	url string
	headers []Pair
	body string
}

pub struct HttpResponse implements IClone {
pub:
	status int
	status_text string
	body string
	// Reading an HTTP body can fail separately from receiving its status.
	body_error Text
}

pub enum DecodeKind {
	protected_resource
	auth_server
	dcr
	token
	token_error
	session
}

pub struct ProtectedResourceMetadataResponse implements IClone {
pub:
	resource UrlOption
	authorization_servers []Url
	scopes_supported StringList
}

pub struct AuthServerMetadataResponse implements IClone {
pub:
	issuer UrlOption
	authorization_endpoint UrlOption
	token_endpoint UrlOption
	registration_endpoint UrlOption
	scopes_supported StringList
	grant_types_supported StringList
	code_challenge_methods_supported StringList
	client_id_metadata_document_supported bool
}

pub struct DcrResponse implements IClone {
pub:
	client_id string
	client_secret Text
}

// The decoder is the missing serde_json + url::Url integration. It must reject
// missing required fields and malformed types, and retain default/optional
// distinctions described by these records. No HTTP success is synthesized.
pub struct Decoded implements IClone {
pub:
	kind DecodeKind
	protected_resource ProtectedResourceMetadataResponse
	auth_server AuthServerMetadataResponse
	dcr DcrResponse
	token TokenResponse
	token_error OAuthTokenError
	session OAuthSession
}

pub struct OAuthCallback implements IClone {
pub:
	code string
	state string
}

pub enum CallbackStatus {
	pending
	received
	failed
	channel_closed
}

pub struct NativeCallback implements IClone {
pub:
	status CallbackStatus
	callback OAuthCallback
	error_text string
}

pub struct CallbackBinding implements IClone {
pub:
	id u64
	redirect_uri string
}

pub struct CallbackPoll implements IClone {
pub:
	ready bool
	callback OAuthCallback
}

pub struct NativeApi {
pub:
	parse_url fn (u64, &string) !Url = missing_parse_url
	decode fn (u64, DecodeKind, &string) !Decoded = missing_decode
	encode_session fn (u64, &OAuthSession) !string = missing_encode_session
	send fn (u64, &HttpRequest) !HttpResponse = missing_send
	parse_callback fn (u64, &string) !OAuthCallback = missing_parse_callback
	start_callback fn (u64) !CallbackBinding = missing_start_callback
	poll_callback fn (u64, u64) !NativeCallback = missing_poll_callback
	stop_callback fn (u64, u64) = ignore_resource
	notify_session fn (u64, u64, &OAuthSession) ! = missing_notify_session
	close_sender fn (u64, u64) = ignore_resource
	now fn (u64) Instant = system_now
	log fn (u64, bool, &string) = ignore_log
	release fn (u64) = ignore_release
}

pub struct Host implements Owned, IClone, Drop {
	core arc.Arc[HostCore]
}

struct HostCore implements Owned, Drop {
	id u64
	api NativeApi
}

pub struct CallbackFuture implements Owned, Drop {
pub mut:
	redirect_uri string
mut:
	host Host
	id u64
	finished bool
	released bool
}

struct ProviderData {
mut:
	session OAuthSession
}

struct RefreshInput {
	refresh_token Text
	token_endpoint Url
	resource Url
	client_id string
	client_secret Text
}

struct ProviderCore implements Owned, Drop {
	data shared ProviderData
	host Host
mut:
	senders []u64
}

pub struct McpOAuthTokenProvider implements Owned, IClone, Drop {
	core arc.Arc[ProviderCore]
}

pub interface OAuthTokenProvider {
	access_token() Text
	try_refresh() !bool
}
