# Context server store (rank 160)

This module translates `crates/project/src/context_server_store.rs` from Zed
revision `1ee5d079e0c70319134f3579db345be210b808bb`, blob
`92a24576d41367691b00331e6b9d9095fec8624b`. Its production ranges are lines 1–397
and 444–2070. The four intervening `cfg(feature = "test-support")` helpers are
excluded. The ledger maps all **55 production functions** and preserves all
**132 real Rust comment tokens**, including documentation, inline comments and
the action declaration comment. `Restart` is a zero-data copyable action value
with the source namespace name; registration with the imported GPUI action
system remains a host boundary.

## Implemented behavior

The module resolves custom, extension and HTTP configurations; keeps explicit
presence for optional environment maps, timeouts and OAuth secrets; detects
static Authorization headers without regard to ASCII case; and caps request
timeouts at 600 seconds. Each extension command races a 30-second timeout. The
maintenance continuation starts all extension resolutions before polling any,
preserving the source's concurrent `join_all` phase. Native waits can yield back
to the host executor.

Settings merge in visible-worktree order, with the first definition winning.
Without a visible worktree the module uses user settings. Runtime, configured
and registry IDs are deduplicated and sorted with `mcp-server-` entries last.
Settings remain available independently of runtime state. Queries for extension
origin and enabled state use configured settings before registry defaults.
Configuration equality includes JSON structural equality rather than raw object
key order; numeric token categories and integer precision are retained through
the existing exact JSON wrapper.

Server maintenance distinguishes disabled servers from removed ones, restarts
stopped servers, reacts to configuration changes, and restarts a live stdio
server when its resolved working directory changes. The active project directory
takes precedence over the first visible worktree with a root directory. HTTP and
remote-project processes receive no local working directory. Remote commands
retain the requested logical command separately from the local launcher and its
stdin prefix. Headless RPC command resolution rejects non-headless stores and
HTTP configurations.

Starting, running, stopped, error, authentication-required, client-secret-required
and authenticating states all retain their source-specific owners. A running
transport watch uses the recorded challenge after shutdown. It acts only when
the same Arc allocation is still the current running server. It stops the dead
client and resolves authorization without starting another `initialize` request.
Non-authentication shutdowns leave the runtime state unchanged.

Startup failure handling reads the transport challenge independently of the
reported error. A non-401 failure with a cached session clears that session before
OAuth discovery. Static authorization headers and non-HTTP transports produce
the source's distinct errors. Discovery checks CIMD/DCR availability unless a
pre-registered client ID is configured.

OAuth continuations implement the keychain precheck, secret submission and empty
secret skip, 32-byte random state encoded as hexadecimal, loopback callback,
settings-before-keychain secret precedence, browser opening, state validation,
code exchange, session persistence, token-provider creation and authenticated
server restart. Typed OAuth token errors survive added error context so
`unauthorized_client` clears the bad secret and returns to the secret prompt.
Session and client-secret keys use canonical server URIs. Invalid UTF-8 client
secrets are rejected. A detached refresh receiver persists every received
session until the channel closes. Logout clears both credentials and requests
server recreation; removing an HTTP server clears its session asynchronously.

## Ownership and asynchronous contract

`StoreCell`, server instances, native dependency handles, configurations,
discoveries, working-directory paths and errors use genuine `sync.arc.Arc`/`Weak`
owners. `OptionalPath` preserves the source's `Option<Arc<Path>>` sharing when a
restart plan and the stored directory overlap in lifetime. The store owns
ordinary fields behind a private mutex and lifetime-bound guard. The mutex is
initialized at its final Arc address. No owning field uses V `shared`.
`StoreView` holds a guard while returning borrowed settings and ID slices.

Each `Task` uniquely owns a cancellation lease. The queued `Job` holds the
control signal, a weak store reference and an immutable Arc payload containing
its captured owners. Dropping the lease cancels unfinished work and releases its
native scheduling handle. The host must remove/drop queued jobs, or interrupt
their native waits, when that handle releases. V continuations check cancellation
between waits and before subsequent state changes. The maintenance continuation
does not keep a strong store owner across asynchronous configuration/creation
waits. The explicitly detached `start_server` continuation upgrades once and
retains that strong owner, matching its Rust body.

Replacing a state first releases its previous state outside the mutex. Completed
continuations mark their signal before replacing their own task-bearing state.
This makes cancellation and native callbacks safe at those ownership boundaries.
Custom Drop implementations directly release Arc fields, and captured ordinary
payloads receive recursive destruction. The maintenance request array has an
explicit scope cleanup so cancellation also drops pending native command futures.
Indexed cloning avoids extra iteration owners. Array `pop` operations transfer
unique resources without partial moves.

## Typed imported-module adapters

`Host` is a copyable table of typed operations from modules outside this source:
GPUI subscriptions, notifications and task scheduling; project/settings/registry
reads; extension command futures; remote RPC and stdio launcher construction;
ContextServer and HTTP transport operations; native credentials; URL parsing;
OAuth discovery, registration and exchange; loopback callbacks; cryptographic
randomness; and unbounded refresh channels. Native handles are unique
`Resource` values or real Arc owners. Constructors receive owned specifications,
so transports can retain their HTTP client and token provider dependencies.

The host scheduler must queue a job until after `enqueue` returns. `run_job`
executes its complete local V continuation. Command and callback polling report
pending/completed states explicitly; a missing asynchronous adapter never
fabricates success. Native waits must resume on their actual future/event and
support cancellation by the task resource. The refresh channel returns its
owned sender and receiver in that order. The token-provider constructor consumes
the sender; its native destruction must close that endpoint.

The module reuses `contextserveroauth` data types and pure URI/PKCE/authorization
helpers. It does not instantiate that module's older shared-payload provider;
the imported provider constructor remains an explicit native adapter. Serde
session encoding/decoding and URL normalization remain imported operations.
All decisions, loops, request fields, event closures and state transitions in
this source remain implemented locally in V.

## Validation

Validation uses the unmodified upstream ownership compiler at revision
`369a19248be1d70ae9f36d0c5473496f9df6024f` (V 0.5.2), with a private temporary
directory. The production gate uses:

```text
-ownership -nocache -W -gc none -enable-globals -cc gcc
-no-parallel -no-skip-unused -shared
```

Focused tests cover configuration merge/order/timeout, concurrent resolution,
root-directory restart, AI and settings transitions, post-initialize challenges,
stale Arc identity, secret retry and OAuth success, refreshed-session persistence,
logout, CSRF rejection, UTF-8 validation, stale session recovery, remote launcher
construction, headless RPC and queued/in-flight cancellation. Fixture counters
check that every allocated native resource releases exactly once; Weak owners
check store/configuration destruction. Completed normal/sanitizer gates and file
hashes are recorded in `contextserverstore_translation.json`.


## Configuration destruction and borrowed commands

`Configuration` has a concrete `Drop` implementation. Current upstream V can
heap-promote an ordinary value receiver and accept an escaping field reference,
even when its getter has an explicit lifetime. Giving this owning Rust enum a
real destructor makes the compiler reject an escaped `command()` borrow.

The destructor releases the command, remote launchers, extension JSON, URL,
headers, and optional OAuth settings. Private exclusive payload helpers pass
mutable values directly to `drop_owned`. This matters because passing a borrowed
field directly makes the compiler clone that field and drop the clone. The
mutable helpers destroy the original storage in place. The OAuth option is taken
and its local owner consumed. Generated C was checked for actual field cleanup,
no derived clones, and no replacement map or array allocations. There are no
manualfree annotations or compiler modifications.

All eight behavior groups pass under ownership, AddressSanitizer, and UBSan after
this correction on upstream V `38400776d4062c7669a5a63dcb5d789ce25c0f0a`. The
batch's negative fixtures reject the configuration borrow escape, an owned Arc
borrow escape, and two uses after moves; a valid clone-and-borrow program compiles
and runs.
