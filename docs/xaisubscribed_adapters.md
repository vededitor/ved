# SuperGrok subscription ownership translation

`xaisubscribed` translates rank 275, `crates/x_ai_subscribed/src/x_ai_subscribed.rs`,
at Zed revision `1ee5d079e0c70319134f3579db345be210b808bb`. The source map records
all 39 production functions and all 7 comment tokens. The inline Rust tests are
excluded. Production continues through `now_ms` before that test module.

## Implemented behavior

The V code implements credential serialization and restoration, authentication
state, OAuth authorization-code flow, PKCE SHA-256 challenge construction, strict
unpadded URL-safe JWT payload decoding for the display email, URL/form encoding,
token exchange and refresh, expiry checks, shared refresh deduplication, and the
source authentication-generation rules. Randomness, clocks, keychain operations,
HTTP transport, callback-server binding, browser opening, and executor scheduling
are required imported primitives. They do not implement the local OAuth or state
algorithms.

Credential loading clears the shared load task and notifies before considering
its result. A load from an earlier generation cannot overwrite a subsequent
session. Sign-in prevents duplicate in-flight attempts, persists credentials
before installing them, and preserves the source's two user-facing failure
messages. Sign-out immediately clears the session and owned sign-in/refresh
tasks, increments its generation, then returns an exclusive deletion task.

Refresh uses one shared task for concurrent callers. HTTP 400/401/403 failures are
fatal; other status, transport, read, and parse failures are transient. A fatal
failure clears credentials and deletes persistence only for its captured current
generation. Transient errors preserve credentials. A successful refresh checks
the generation before persistence, preserves omitted refresh tokens, and chooses
email from the ID-token claim, response email, then previous email. An explicitly
present empty refresh token is preserved on refresh; initial sign-in requires a
nonempty refresh token. The source does not repeat its generation check after the
asynchronous persistence write; the translation preserves that ordering.

The four SuperGrok catalog entries, fallback capabilities of Grok Build 0.1,
advertised effort levels, selected/default thinking effort, model metadata, and
permission-error explanation are local V logic. Missing BYOK xAI catalog
capabilities and the native `LanguageModel::new` defaults are supplied through
`ModelServices`. The API URL is checked against the same pinned xAI sibling.

Completion conversion supplies the exact arguments to the imported OpenAI
converter: model ID, parallel-tool capability, `supports_prompt_cache_key=false`,
model output limit, `MaxCompletionTokens`, selected reasoning effort, and
`interleaved_reasoning=false`. The local completion worker obtains fresh
credentials, waits for a limiter permit, opens the OpenAI stream, and maps only
the source's permission error. The outer completion future applies the imported
chat event mapper and background-stream wrapper. Its stream retains the limiter
permit until completion or cancellation.

## Required Host contracts

`Host` has no successful default implementation. Native implementations must
satisfy these contracts:

| Boundary | Required behavior |
| --- | --- |
| `spawn_auth` / `spawn_completion` | Own the supplied work record, schedule its local `poll` method, register wakes for pending imported operations, and drop work on cancellation or completion. Never poll inline before the spawning function returns. |
| Native task resource | The final release cancels its task. The scheduler retains a temporary task lease while invoking `poll`, including when a worker clears its own state-held handle. |
| State notification | Match the UI actor's deferred notification behavior. Native callbacks must not reenter a borrowed state operation. |
| Keychain | Read/write/delete exactly the supplied key and `Bearer` username, retain owned write bytes, and propagate native failures. |
| Callback server | Bind 127.0.0.1:56121, path `/callback`, with no fallback port; retain the server and receiver until their resource drops. Distinguish a cancelled receiver from callback-processing failure. |
| HTTP | Build/send the supplied POST request and read its entire body as valid UTF-8. Return the native status display string and preserve send/read failures. The worker handles status classification and JSON parsing. |
| Entropy and clock | Return cryptographic random bytes of the requested length and milliseconds since the Unix epoch, or the native before-epoch error. |
| OpenAI conversion and streaming | Implement the sibling `open_ai::completion::into_open_ai` and `open_ai::stream_completion` contracts; the existing `openaiclient` types are reused. |
| Model defaults and event mapping | Preserve the native model constructor's unspecified defaults, chat event mapper state, and background execution behavior. |

Every borrowed Host argument is valid only for that call. An asynchronous native
operation must retain an explicit owner or copy the data it needs. Native
`Resource` factories require a final-release callback and cannot be initialized
without it.

## Ownership and validation

The state uses real Arc ownership, Weak captures for asynchronous work, and an
atomic exclusive borrow guard. `StateReadGuard.get` and `State.email` expose
apostrophe lifetime-bound references. Shared load/refresh tasks retain actual
shared result/error owners and native task leases; sign-out, OAuth, and completion
futures remain exclusive move-only values. Optional owning state values use
zero-or-one containers; optional email strings use an explicit presence projection
so an email borrow remains tied to its guard.

Scoped destructors release native operations, callback receivers, captured
clients/providers, shared receipts, streams, and limiter permits. The fixture
scheduler models task cancellation through real Arc/Weak leases and executes the
local workers. Behavioral coverage includes OAuth/form vectors, strict token
payload parsing, source model/effort decisions, credential restoration and stale
loads, shared refresh races, fatal/transient and persistence failures, sign-in
errors, sign-out invalidation, stream conversion/mapping, and native-owner expiry.
The imported positive fixture checks exact native release and Arc counts;
negative fixtures reject a moved OAuth flow and an escaping native-resource borrow.

Run `python3 scripts/validate_top400_batch6.py --module xaisubscribed` after
refreshing the unmodified upstream compiler with `scripts/update_v.sh`. The
receipt records the compiler revision, source coverage and file hashes. These
checks validate the local implementation and required native contracts; they do
not perform a live OAuth sign-in or a paid inference request.
