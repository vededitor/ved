# OAuth translation, rank 98

This module translates the production prefix (lines 1–1294) of
`crates/context_server/src/oauth.rs` at Zed commit
`1ee5d079e0c70319134f3579db345be210b808bb`. It contains 38 function bodies,
two `OAuthTokenProvider` interface declarations, 201 production comment entries,
43 macro invocations, 22 closures, 15 derives and one separately captured async
block. The inline Rust test module is excluded. Independent V regressions cover
the translated behavior and resource lifetimes.

## Executable local logic

`logic.v` implements the HTTPS/loopback and literal-IP rules, Bearer challenge
and quoted parameter parsing, metadata candidate order, canonical resource URI,
scope priority, registration strategy, PKCE generation, authorization URL query
construction, token parameter ordering and form encoding, and DCR JSON body.
The parser preserves Rust's Unicode whitespace classes, quoted escapes, and full
Unicode lowercase behavior, including expansions and contextual final sigma.
Its lowercase-only tables reuse this repository's Rust 1.100.0 / Unicode 18.0.0
translation and provenance in `docs/devcontainer_unicode.json`; the Rust MIT
notice remains in `docs/licenses/rust_unicode_MIT.txt`.

`requests.v` implements discovery fallback, same-origin filtering, terminal
document-validation failures, issuer matching, mandatory S256 advertisement,
CIMD-before-DCR selection, fresh loopback registration, HTTP status/body/decode
errors, typed OAuth token errors, and token expiry construction. An otherwise
valid metadata document with no authorization server, mismatched issuer, or
missing endpoint is a terminal error; these cases do not silently advance to
another discovery candidate.

`provider.v` implements the persisted session provider, the exact 30-second
expiry buffer, overflow behavior of the checked expiry predicate, refresh token
retention when the server omits a replacement, session updates, persistence
notification, and refresh-failure handling. The session lock is released during
the HTTP request and reacquired before replacement and notification. The source
does not serialize concurrent refresh requests: the last completion wins here
too. A closed notification receiver does not turn a successful refresh into a
failure.

`callback.v` implements the returned callback future's ownership, ready/error/
channel-shutdown mapping, and cancellation. `redaction.v` preserves every custom
source Debug/Display implementation; access tokens, refresh tokens, client
secrets, PKCE verifiers, authorization codes and state remain redacted in those
debug representations. `equality.v` preserves active-payload equality for the
source enums and optional-value records.

## Missing dependency contracts

All missing services are explicitly represented by `NativeApi`. The default
configuration returns errors for substantive operations; it does not synthesize
metadata, network responses, credentials, or callback results. Resource release
and logging defaults are no-ops for the default host, which owns no external
resource. Installing real services requires their real release hooks too.

| Contract | Required behavior |
| --- | --- |
| `parse_url(id, text)` | Implement the pinned `url::Url::parse` contract and return an owned normalized `Url`. Populate serialized text, scheme, complete authority, bracketed IPv6 `host_str`, encoded path/query/fragment, normalized explicit port (`-1` when absent), host kind and network-order IP bytes. Default ports, IDNA, dot segments, nondecimal/short IPv4 spellings, percent escapes and opaque origins must follow the native URL crate. `origin` is the HTTP origin serialization. This avoids substituting a different URL grammar at a security boundary. |
| `decode(id, kind, body)` | Implement the corresponding pinned serde response type. Required access tokens, client IDs and error codes must be present with the proper types. Optional/null fields remain absent; explicitly empty strings/lists remain present. URL fields pass through the same native URL parser. Reject malformed JSON, malformed URLs, wrong field types and out-of-range unsigned expiry values. The returned discriminator must equal the requested kind. |
| `encode_session(id, session)` | Serialize the complete `OAuthSession` with the original serde schema, including `SystemTime` and optional fields. `serialize_session` and `deserialize_session` expose this contract for the existing keychain caller. This file does not itself access the keychain in Rust or V. |
| `send(id, request)` | Execute the HTTP request and **block until its await resolves**. Return actual status, its display text, and buffered body. Transport/request-construction failures are errors. Body-read failures are retained in `body_error`, so a metadata non-success status can be reported before reading the body, exactly as in Rust. Follow the existing HttpClient's redirect/proxy/TLS policy. Request strings and collections are borrowed only for the call. |
| `parse_callback(id, query)` | Delegate to the sibling `oauth_callback_server::OAuthCallbackParams::parse_query` semantics, including code/state presence and OAuth callback errors. Source-local code copies its returned code/state into the owned callback result. |
| `start_callback(id)` | Bind the real ephemeral loopback listener, register `/callback`, and return its real redirect URI and unique receiver ID. Accept exactly one callback, return the sibling module's HTML response, and apply its timeout/shutdown policy. |
| `poll_callback(id, receiver)` | Return `pending`, `received`, an inner `failed` result, or `channel_closed`. Never mark a pending receiver complete. |
| `stop_callback(id, receiver)` | Drop that receiver and stop its listener. The V future invokes this exactly once on terminal completion or cancellation. |
| `notify_session(id, sender, session)` | Perform the source unbounded channel send without blocking or calling back into the locked provider. The session is borrowed for the call; retain an independent copy if enqueuing it. A closed receiver may return an error, which the translated caller ignores. |
| `close_sender(id, sender)` | Release the provider's owned sender handle on final provider drop. |
| `now(id)` | Return the real system clock or an injected clock using signed Unix seconds and nanoseconds. The default uses V's system clock. |
| `release(id)` | Release the service context on the final `Host` Arc drop, after its callback receivers and provider senders have been released. |

The HTTP functions use a blocking host scheduling boundary in place of Rust
`await`. They preserve the source sequence and release the provider mutex across
network work, but they are not a native asynchronous executor. A caller that
needs GUI responsiveness should run these functions on its worker executor. The
callback wait is an explicit polling future and can remain pending across event
loop turns. This adaptation is part of the API contract, not an assertion that
the native runtime has already been integrated.

The source's URL validator only blocks the specified IP-literal ranges.
Domain-name DNS resolution to private addresses remains a documented upstream
limitation. IPv6 link-local addresses are not added to the rejection list. The
local callback parser wrapper does not compare state with an expected value;
that check belongs to its higher-level caller in the original source as well.

## Ownership

Compile with the real `-ownership` flag. Read-only inputs explicitly borrow with
`&`, replacements use `mut`, and returned records own their strings and
collections. `IClone` creates independent snapshots where Rust used Clone or
where a native decoded temporary must relinquish data to its returned result.
No `unsafe` block or compiler ownership-disable switch is used.

`Host` owns a `sync.arc.Arc[HostCore]`; clones retain the same native service
identity. `McpOAuthTokenProvider` owns an Arc of locked session state, service
lease and optional sender. Its custom destructor clears the session, releases
the sender, and then releases the parent service. `CallbackFuture` is a unique,
non-cloneable owner of the receiver plus a strong service lease. Dropping the
future cancels the receiver before releasing that parent lease.

Optional strings/lists/URLs use explicit presence plus owning payloads. Thus
`None`, `Some("")` and `Some([])` stay distinct. Scalar time/expiry/enum records
remain copyable. `into_tokens` consumes the response, while session snapshots
and refresh notifications are explicit clones.

## Reproduce validation

```sh
python3 scripts/record_oauth_translation.py /path/to/pinned/oauth.rs
V_COMPILER=/path/to/v bash scripts/test_oauth.sh
V_COMPILER=/path/to/v python3 scripts/check_oauth_ownership.py
/path/to/v -ownership -gc none -cc gcc -cflags '-pipe' \
  -enable-globals -nocache -no-parallel \
  -path "$PWD|@vlib|@vmodules" -shared -check contextserveroauth
```

The inventory check verifies every source entry and mapped V declaration; it
does not itself prove runtime equivalence. The test scripts must actually run
against the ownership-enabled compiler before claiming build or runtime success.

## Verified result

The unmodified V compiler at `79cad14ce7e4a03655a83452f41f3b1eb48254f6`
accepted the whole module with `-ownership -shared -check`. The compiled
ownership-mode behavior binary passed all 11 tests with no runtime output.
Those tests include exact final provider/callback service-release counts,
callback cancellation, sender release, expiry boundaries, lazy clock reads,
refresh-token retention, discovery ordering and terminal failures, typed/raw
HTTP errors, quoted/Unicode parsing, PKCE, URL/form construction and redaction.
All five ownership-negative fixtures were rejected at their marked misuse;
the positive clone/borrow/Arc control compiled and executed successfully.
`docs/oauth_validation.json` and `docs/oauth_ownership_validation.json` record
the commands, counts and source/output hashes. These checks use fixtures for
native services; they do not claim live HTTP, keychain or callback-listener
integration.
