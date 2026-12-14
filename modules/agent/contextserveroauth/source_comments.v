// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright Zed Industries, Inc. Original production comments retained verbatim.
module contextserveroauth

// oauth.rs:L1:C001
// //! OAuth 2.0 authentication for MCP servers using the Authorization Code +

// oauth.rs:L2:C002
// //! PKCE flow, per the MCP spec's OAuth profile.

// oauth.rs:L3:C003
// //!

// oauth.rs:L4:C004
// //! The flow is split into two phases:

// oauth.rs:L5:C005
// //!

// oauth.rs:L6:C006
// //! 1. **Discovery** ([`discover`]) fetches Protected Resource Metadata and

// oauth.rs:L7:C007
// //!    Authorization Server Metadata. This can happen early (e.g. on a 401

// oauth.rs:L8:C008
// //!    during server startup) because it doesn't need the redirect URI yet.

// oauth.rs:L9:C009
// //!

// oauth.rs:L10:C010
// //! 2. **Client registration** ([`resolve_client_registration`]) is separate

// oauth.rs:L11:C011
// //!    because DCR requires the actual loopback redirect URI, which includes an

// oauth.rs:L12:C012
// //!    ephemeral port that only exists once the callback server has started.

// oauth.rs:L13:C013
// //!

// oauth.rs:L14:C014
// //! After authentication, the full state is captured in [`OAuthSession`] which

// oauth.rs:L15:C015
// //! is persisted to the keychain. On next startup, the stored session feeds

// oauth.rs:L16:C016
// //! directly into [`McpOAuthTokenProvider`], giving a refresh-capable provider

// oauth.rs:L17:C017
// //! without requiring another browser flow.

// oauth.rs:L36:C018
// /// The CIMD URL where Zed's OAuth client metadata document is hosted.

// oauth.rs:L39:C019
// /// Validate that a URL is safe to use as an OAuth endpoint.

// oauth.rs:L40:C020
// ///

// oauth.rs:L41:C021
// /// OAuth endpoints carry sensitive material (authorization codes, PKCE

// oauth.rs:L42:C022
// /// verifiers, tokens) and must use TLS. Plain HTTP is only permitted for

// oauth.rs:L43:C023
// /// loopback addresses, per RFC 8252 Section 8.3.

// oauth.rs:L65:C024
// /// Validate that a URL is safe to use as an OAuth endpoint, including SSRF

// oauth.rs:L66:C025
// /// protections against private/reserved IP ranges.

// oauth.rs:L67:C026
// ///

// oauth.rs:L68:C027
// /// This wraps [`require_https_or_loopback`] and adds IP-range checks to prevent

// oauth.rs:L69:C028
// /// an attacker-controlled MCP server from directing Zed to fetch internal

// oauth.rs:L70:C029
// /// network resources via metadata URLs.

// oauth.rs:L71:C030
// ///

// oauth.rs:L72:C031
// /// **Known limitation:** Domain-name URLs that resolve to private IPs are *not*

// oauth.rs:L73:C032
// /// blocked here — full mitigation requires resolver-level validation (e.g. a

// oauth.rs:L74:C033
// /// custom `Resolve` implementation). This function only blocks IP-literal URLs.

// oauth.rs:L81:C034
// // Loopback is already allowed by require_https_or_loopback.

// oauth.rs:L91:C035
// // Check for IPv4-mapped IPv6 addresses (::ffff:a.b.c.d) which

// oauth.rs:L92:C036
// // could bypass the IPv4 checks above.

// oauth.rs:L112:C037
// // IPv6 Unique Local Addresses (fc00::/7). is_unique_local() is

// oauth.rs:L113:C038
// // nightly-only, so check the prefix manually.

// oauth.rs:L122:C039
// // Domain-based SSRF prevention requires resolver-level checks.

// oauth.rs:L123:C040
// // See known limitation in the doc comment above.

// oauth.rs:L131:C041
// /// Parsed from the MCP server's WWW-Authenticate header or well-known endpoint

// oauth.rs:L132:C042
// /// per RFC 9728 (OAuth 2.0 Protected Resource Metadata).

// oauth.rs:L140:C043
// /// Parsed from the authorization server's .well-known endpoint

// oauth.rs:L141:C044
// /// per RFC 8414 (OAuth 2.0 Authorization Server Metadata).

// oauth.rs:L154:C045
// /// The result of client registration — either CIMD or DCR.

// oauth.rs:L158:C046
// /// Only present for DCR-minted registrations.

// oauth.rs:L174:C047
// /// Access and refresh tokens obtained from the token endpoint.

// oauth.rs:L195:C048
// /// Everything discovered before the browser flow starts. Client registration is

// oauth.rs:L196:C049
// /// resolved separately, once the real redirect URI is known.

// oauth.rs:L204:C050
// /// The persisted OAuth session for a context server.

// oauth.rs:L205:C051
// ///

// oauth.rs:L206:C052
// /// Stored in the keychain so startup can restore a refresh-capable provider

// oauth.rs:L207:C053
// /// without another browser flow. Deliberately excludes the full discovery

// oauth.rs:L208:C054
// /// metadata to keep the serialized size well within keychain item limits.

// oauth.rs:L228:C055
// /// Error codes defined by RFC 6750 Section 3.1 for Bearer token authentication.

// oauth.rs:L231:C056
// /// The request is missing a required parameter, includes an unsupported

// oauth.rs:L232:C057
// /// parameter or parameter value, or is otherwise malformed.

// oauth.rs:L234:C058
// /// The access token provided is expired, revoked, malformed, or invalid.

// oauth.rs:L236:C059
// /// The request requires higher privileges than provided by the access token.

// oauth.rs:L238:C060
// /// An unrecognized error code (extension or future spec addition).

// oauth.rs:L253:C061
// /// Fields extracted from a `WWW-Authenticate: Bearer` header.

// oauth.rs:L254:C062
// ///

// oauth.rs:L255:C063
// /// Per RFC 9728 Section 5.1, MCP servers include `resource_metadata` to point

// oauth.rs:L256:C064
// /// at the Protected Resource Metadata document. The optional `scope` parameter

// oauth.rs:L257:C065
// /// (RFC 6750 Section 3) indicates scopes required for the request.

// oauth.rs:L262:C066
// /// The parsed `error` parameter per RFC 6750 Section 3.1.

// oauth.rs:L267:C067
// /// Parse a `WWW-Authenticate` header value.

// oauth.rs:L268:C068
// ///

// oauth.rs:L269:C069
// /// Expects the `Bearer` scheme followed by comma-separated `key="value"` pairs.

// oauth.rs:L270:C070
// /// Per RFC 6750 and RFC 9728, the relevant parameters are:

// oauth.rs:L271:C071
// /// - `resource_metadata` — URL of the Protected Resource Metadata document

// oauth.rs:L272:C072
// /// - `scope` — space-separated list of required scopes

// oauth.rs:L273:C073
// /// - `error` — error code (e.g. "insufficient_scope")

// oauth.rs:L274:C074
// /// - `error_description` — human-readable error description

// oauth.rs:L316:C075
// /// Parse comma-separated `key="value"` or `key=token` parameters from an

// oauth.rs:L317:C076
// /// auth-param list (RFC 7235 Section 2.1).

// oauth.rs:L323:C077
// // Skip leading whitespace and commas.

// oauth.rs:L329:C078
// // Find the key (everything before '=').

// oauth.rs:L339:C079
// // Parse the value: either quoted or unquoted (token).

// oauth.rs:L342:C080
// // Quoted string: find the closing quote, handling escaped chars.

// oauth.rs:L343:C081
// // skip opening quote

// oauth.rs:L349:C082
// // Escaped character — take the next char literally.

// oauth.rs:L367:C083
// // Unquoted token: read until comma or whitespace.

// oauth.rs:L383:C084
// /// Construct the well-known Protected Resource Metadata URIs for a given MCP

// oauth.rs:L384:C085
// /// server URL, per RFC 9728 Section 3.

// oauth.rs:L385:C086
// ///

// oauth.rs:L386:C087
// /// Returns URIs in priority order:

// oauth.rs:L387:C088
// /// 1. Path-specific: `https://<host>/.well-known/oauth-protected-resource/<path>`

// oauth.rs:L388:C089
// /// 2. Root: `https://<host>/.well-known/oauth-protected-resource`

// oauth.rs:L410:C090
// /// Construct the well-known Authorization Server Metadata URIs for a given

// oauth.rs:L411:C091
// /// issuer URL, per RFC 8414 Section 3.1 and Section 5 (OIDC compat).

// oauth.rs:L412:C092
// ///

// oauth.rs:L413:C093
// /// Returns URIs in priority order, which differs depending on whether the

// oauth.rs:L414:C094
// /// issuer URL has a path component.

// oauth.rs:L421:C095
// // Issuer with path: try path-inserted variants first.

// oauth.rs:L441:C096
// // No path: standard well-known locations.

// oauth.rs:L453:C097
// // -- Canonical server URI (RFC 8707) -----------------------------------------

// oauth.rs:L455:C098
// /// Derive the canonical resource URI for an MCP server URL, suitable for the

// oauth.rs:L456:C099
// /// `resource` parameter in authorization and token requests per RFC 8707.

// oauth.rs:L457:C100
// ///

// oauth.rs:L458:C101
// /// Lowercases the scheme and host, preserves the path (without trailing slash),

// oauth.rs:L459:C102
// /// strips fragments and query strings.

// oauth.rs:L476:C103
// // -- Scope selection ---------------------------------------------------------

// oauth.rs:L478:C104
// /// Select scopes following the MCP spec's Scope Selection Strategy:

// oauth.rs:L479:C105
// /// 1. Use `scope` from the `WWW-Authenticate` challenge if present.

// oauth.rs:L480:C106
// /// 2. Fall back to `scopes_supported` from Protected Resource Metadata.

// oauth.rs:L481:C107
// /// 3. Return empty if neither is available.

// oauth.rs:L497:C108
// // -- Client registration strategy --------------------------------------------

// oauth.rs:L499:C109
// /// The registration approach to use, determined from auth server metadata.

// oauth.rs:L502:C110
// /// The auth server supports CIMD. Use the CIMD URL as client_id directly.

// oauth.rs:L504:C111
// /// The auth server has a registration endpoint. Caller must POST to it.

// oauth.rs:L506:C112
// /// No supported registration mechanism.

// oauth.rs:L510:C113
// /// Determine how to register with the authorization server, following the

// oauth.rs:L511:C114
// /// spec's recommended priority: CIMD first, DCR fallback.

// oauth.rs:L528:C115
// // -- PKCE (RFC 7636) ---------------------------------------------------------

// oauth.rs:L530:C116
// /// A PKCE code verifier and its S256 challenge.

// oauth.rs:L546:C117
// /// Generate a PKCE code verifier and S256 challenge per RFC 7636.

// oauth.rs:L547:C118
// ///

// oauth.rs:L548:C119
// /// The verifier is 43 base64url characters derived from 32 random bytes.

// oauth.rs:L549:C120
// /// The challenge is `BASE64URL(SHA256(verifier))`.

// oauth.rs:L565:C121
// // -- Authorization URL construction ------------------------------------------

// oauth.rs:L567:C122
// /// Build the authorization URL for the OAuth Authorization Code + PKCE flow.

// oauth.rs:L594:C123
// // -- Token endpoint request bodies -------------------------------------------

// oauth.rs:L596:C124
// /// The JSON body returned by the token endpoint on success.

// oauth.rs:L623:C125
// /// Convert into `OAuthTokens`, computing `expires_at` from `expires_in`.

// oauth.rs:L636:C126
// /// An OAuth token error response (RFC 6749 Section 5.2).

// oauth.rs:L656:C127
// /// Build the form-encoded body for an authorization code token exchange.

// oauth.rs:L679:C128
// /// Build the form-encoded body for a token refresh request.

// oauth.rs:L698:C129
// // -- DCR request body (RFC 7591) ---------------------------------------------

// oauth.rs:L700:C130
// /// Build the JSON body for a Dynamic Client Registration request.

// oauth.rs:L701:C131
// ///

// oauth.rs:L702:C132
// /// The `redirect_uri` should be the actual loopback URI with the ephemeral

// oauth.rs:L703:C133
// /// port (e.g. `http://127.0.0.1:12345/callback`). Some auth servers do strict

// oauth.rs:L704:C134
// /// redirect URI matching even for loopback addresses, so we register the

// oauth.rs:L705:C135
// /// exact URI we intend to use.

// oauth.rs:L706:C136
// /// The grant types Zed can use. Intersected with the server's

// oauth.rs:L707:C137
// /// `grant_types_supported` to build the DCR request.

// oauth.rs:L715:C138
// // Use the intersection of what we support and what the server advertises.

// oauth.rs:L716:C139
// // When the server doesn't advertise grant_types_supported, send all of

// oauth.rs:L717:C140
// // ours — the server will reject what it doesn't like.

// oauth.rs:L735:C141
// // Use the scopes the server requests or advertises for this registration.

// oauth.rs:L736:C142
// // When the server doesn't request/advertise any scopes on the initial challenge,

// oauth.rs:L737:C143
// // leave the field out so the server selects a default set of scopes to include.

// oauth.rs:L745:C144
// // -- Discovery (async, hits real endpoints) ----------------------------------

// oauth.rs:L747:C145
// /// Fetch Protected Resource Metadata from the MCP server.

// oauth.rs:L748:C146
// ///

// oauth.rs:L749:C147
// /// Tries the `resource_metadata` URL from the `WWW-Authenticate` header first,

// oauth.rs:L750:C148
// /// then falls back to well-known URIs constructed from `server_url`.

// oauth.rs:L758:C149
// // Try the header-provided URL first (per MCP spec: "use the resource

// oauth.rs:L759:C150
// // metadata URL from the parsed WWW-Authenticate headers when present"),

// oauth.rs:L760:C151
// // then fall back to RFC 9728 well-known URIs in case the header URL is

// oauth.rs:L761:C152
// // wrong (e.g. a buggy server that doubles the path component).

// oauth.rs:L813:C153
// /// Fetch Authorization Server Metadata, trying RFC 8414 and OIDC Discovery

// oauth.rs:L814:C154
// /// endpoints in the priority order specified by the MCP spec.

// oauth.rs:L863:C155
// /// Run the full discovery flow: fetch resource metadata, then auth server

// oauth.rs:L864:C156
// /// metadata, then select scopes. Client registration is resolved separately,

// oauth.rs:L865:C157
// /// once the real redirect URI is known.

// oauth.rs:L881:C158
// // Verify PKCE S256 support (spec requirement).

// oauth.rs:L897:C159
// /// Resolve the OAuth client registration for an authorization flow.

// oauth.rs:L898:C160
// ///

// oauth.rs:L899:C161
// /// CIMD uses the static client metadata document directly. For DCR, a fresh

// oauth.rs:L900:C162
// /// registration is performed each time because the loopback redirect URI

// oauth.rs:L901:C163
// /// includes an ephemeral port that changes every flow.

// oauth.rs:L933:C164
// // -- Dynamic Client Registration (RFC 7591) ----------------------------------

// oauth.rs:L935:C165
// /// Perform Dynamic Client Registration with the authorization server.

// oauth.rs:L982:C166
// // -- Token exchange and refresh (async) --------------------------------------

// oauth.rs:L984:C167
// /// Exchange an authorization code for tokens at the token endpoint.

// oauth.rs:L1006:C168
// /// Refresh tokens using a refresh token.

// oauth.rs:L1019:C169
// /// POST form-encoded parameters to a token endpoint and parse the response.

// oauth.rs:L1044:C170
// // Try to parse as an OAuth error response (RFC 6749 Section 5.2).

// oauth.rs:L1063:C171
// // -- Loopback HTTP callback server -------------------------------------------

// oauth.rs:L1065:C172
// /// An OAuth authorization callback received via the loopback HTTP server.

// oauth.rs:L1081:C173
// /// Parse the query string from a callback URL like

// oauth.rs:L1082:C174
// /// `http://127.0.0.1:<port>/callback?code=...&state=...`.

// oauth.rs:L1092:C175
// /// Start a loopback HTTP server to receive the OAuth authorization callback.

// oauth.rs:L1093:C176
// ///

// oauth.rs:L1094:C177
// /// Binds to an ephemeral loopback port for each flow.

// oauth.rs:L1095:C178
// ///

// oauth.rs:L1096:C179
// /// Returns `(redirect_uri, callback_future)`. The caller should use the

// oauth.rs:L1097:C180
// /// redirect URI in the authorization request, open the browser, then await

// oauth.rs:L1098:C181
// /// the future to receive the callback.

// oauth.rs:L1099:C182
// ///

// oauth.rs:L1100:C183
// /// The server accepts exactly one request on `/callback`, validates that it

// oauth.rs:L1101:C184
// /// contains `code` and `state` query parameters, responds with a minimal

// oauth.rs:L1102:C185
// /// HTML page telling the user they can close the tab, and shuts down.

// oauth.rs:L1103:C186
// ///

// oauth.rs:L1104:C187
// /// The callback server shuts down when the returned future is dropped (e.g.

// oauth.rs:L1105:C188
// /// because the authentication task was cancelled), or after a timeout.

// oauth.rs:L1124:C189
// // -- JSON fetch helper -------------------------------------------------------

// oauth.rs:L1149:C190
// // -- Serde response types for discovery --------------------------------------

// oauth.rs:L1188:C191
// /// Provides OAuth tokens to the HTTP transport layer.

// oauth.rs:L1189:C192
// ///

// oauth.rs:L1190:C193
// /// The transport calls `access_token()` before each request. On a 401 response

// oauth.rs:L1191:C194
// /// it calls `try_refresh()` and retries once if the refresh succeeds.

// oauth.rs:L1194:C195
// /// Returns the current access token, if one is available.

// oauth.rs:L1197:C196
// /// Attempts to refresh the access token. Returns `true` if a new token was

// oauth.rs:L1198:C197
// /// obtained and the request should be retried.

// oauth.rs:L1202:C198
// /// Concrete `OAuthTokenProvider` backed by a full persisted OAuth session and

// oauth.rs:L1203:C199
// /// an HTTP client for token refresh. The same provider type is used both after

// oauth.rs:L1204:C200
// /// an interactive authentication flow and when restoring a saved session from

// oauth.rs:L1205:C201
// /// the keychain on startup.

