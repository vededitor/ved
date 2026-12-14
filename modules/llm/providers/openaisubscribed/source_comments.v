// SPDX-License-Identifier: GPL-3.0-or-later
// Complete production comment ledger from crates/openai_subscribed/src/openai_subscribed.rs.
// Pinned source: 1ee5d079e0c70319134f3579db345be210b808bb.
// V entry points and async continuation frames are recorded in the translation map.
module openaisubscribed

// Source line 42
// Client compatibility version sent to the ChatGPT model catalog.
// Source line 43
//
// Source line 44
// The backend compares this value with each model's `minimal_client_version`.
// Source line 46
// How long credential loading and sign-in wait for model discovery before
// Source line 47
// continuing with the models known so far.
// Source line 48
//
// Source line 49
// Model discovery is startup-critical, so this matches the 5s bound Codex uses.
// Source line 51
// The authenticated catalog can take tens of seconds to respond, so the request
// Source line 52
// keeps running in the background well past [`MODEL_CATALOG_WAIT_TIMEOUT`].
// Source line 108
// Creates state and starts loading persisted credentials.
// Source line 109
//
// Source line 110
// Model discovery requests the ungated account catalog because host
// Source line 111
// application versions are unrelated to Codex CLI compatibility versions.
// Source line 112
//
// Source line 113
// [`State::load_task`] resolves once the load finishes.
// Source line 237
// The in-flight task loading persisted credentials, or `None` once the
// Source line 238
// initial load has finished.
// Source line 303
// Starts the browser-based OAuth sign-in flow. No-op while a sign-in is
// Source line 304
// already in progress; observe the entity to react to the outcome.
// Source line 382
// Clears credentials and in-flight work immediately (so observers see the
// Source line 383
// sign-out right away); the returned task deletes the persisted
// Source line 384
// credentials.
// Source line 473
// Codex model metadata does not expose a max output token cap for these
// Source line 474
// models. Source: openai/codex models-manager/models.json.
// Source line 739
// Describes a ChatGPT subscription model as a [`LanguageModel`].
// Source line 789
// Compacts `request`'s conversation with the ChatGPT model `model`, using
// Source line 790
// `state`'s credentials, which are refreshed as needed.
// Source line 866
// Streams a completion of `request` from the ChatGPT model `model`, using
// Source line 867
// `state`'s credentials, which are refreshed as needed.
// Source line 933
// If another caller is already refreshing, await their result.
// Source line 940
// We are the first caller to notice expiry — spawn the refresh task.
// Source line 945
// Capture the generation so we can detect sign-outs that happened during refresh.
// Source line 957
// Check if auth_generation changed (sign-out during refresh).
// Source line 990
// Clear refresh_task on failure too.
// Source line 1013
// Also clear the keychain so stale credentials aren't loaded next time.
// Source line 1037
// Store the shared task so concurrent callers can join on it.
// Source line 1060
// The OAuth client registered for `CLIENT_ID` (the Codex CLI's client) only allows
// Source line 1061
// `http://localhost:1455/auth/callback` and `http://localhost:1457/auth/callback`
// Source line 1062
// as redirect URIs; using anything else (different host, port, or path) causes
// Source line 1063
// auth.openai.com to reject the authorize request with a generic `unknown_error`
// Source line 1064
// before redirecting back. Keep these in sync with the Codex CLI's redirect URI
// Source line 1065
// allow-list (see codex-rs/login/src/server.rs in openai/codex).
// Source line 1075
// Start the callback server FIRST so the redirect URI is ready
// Source line 1087
// PKCE verifier: 32 random bytes → base64url (no padding)
// Source line 1092
// PKCE challenge: SHA-256(verifier) → base64url
// Source line 1097
// CSRF state: 16 random bytes → hex string
// Source line 1107
// Deliberately excludes `api.connectors.read api.connectors.invoke`
// Source line 1108
// (which Codex CLI requests): extra scopes inflate the
// Source line 1109
// access-token JWT, and the serialized credentials must fit within
// Source line 1110
// Windows Credential Manager's 2560-byte blob limit
// Source line 1111
// (CRED_MAX_CREDENTIAL_BLOB_SIZE). See #58541.
// Source line 1121
// Open browser AFTER the listener is ready
// Source line 1124
// Await the callback
// Source line 1130
// Validate CSRF state
// Source line 1188
// Waits up to [`MODEL_CATALOG_WAIT_TIMEOUT`] for a model catalog refresh.
// Source line 1189
//
// Source line 1190
// A slower refresh is left running and replaces the available models once it
// Source line 1191
// completes, so a slow catalog never holds up authentication or sign-in.
// Source line 1242
// 400/401/403 indicate a revoked or invalid refresh token.
// Source line 1243
// 5xx and other errors are treated as transient.
// Source line 1275
// Extract claims from a JWT payload (base64url middle segment).
// Source line 1276
// Extracts `chatgpt_account_id` from three possible locations (matching Roo Code's
// Source line 1277
// implementation) and the `email` claim.
