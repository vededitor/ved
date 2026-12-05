# Language registry

This module translates rank 290, `crates/language/src/language_registry.rs`, at
Zed `1ee5d079e0c70319134f3579db345be210b808bb`: all 62 audited production
functions and 65 source comments in lines 1–1189. It also retains the fake-server
creation routine whose comments are part of that interval. The exact source
signature map is `languageregistry_translation.json`.

## Local behavior

The V registry implements registration and extension precedence, atomic extension
updates, loaded-language eviction, immutable native grammar precedence, reload
counts, version notifications, derived language settings, ordered LSP adapters,
download directories, syntax themes, lazy load coalescing, status subscriptions,
and test-support registrations. Updating several extensions emits one version
change and one notification. Rejected extension registrations cannot replace a
native language or language server. Language IDs and server IDs preserve their
source monotonicity.

Language loads share a single native loader while retaining each requesting
sender. Completion publishes the same shared language owner to every waiter.
An obsolete load detects that its registration disappeared, finds an equal-name
replacement, and forwards its waiters to that replacement instead of publishing
the old owner. Successful and failed current loads are marked loaded as in Rust.
Grammar loads cache successful native grammar owners or shared failure causes,
restore the native parser's WASM store even after loading fails, and resolve all
waiting channels. Completion deliberately preserves the source's replacement
behavior when the grammar registration changes during loading.

Windows file matching retains the original native paths and adds normalized
forward-slash variants only for UTF-8 paths containing backslashes. Filename,
content, override and modeline matching use the required imported
AvailableLanguages implementation. A failed `try_read` returns no language for
extension lookup. Status stream destruction unregisters its sender; failed sends
prune dead subscribers.

Grammar names retain shared `Arc[Text]` ownership even when an equal key replaces
a grammar value. The string map key is only the hash lookup projection; the
canonical shared key lives with the value and is cloned by `grammar_names`.
Case-insensitive sorting asks the imported Rust Unicode lowercase operation for
the sort key, preserving multi-rune/context-sensitive case conversions that V's
single-rune lowercase operation does not express.

## Ownership and synchronization

`LanguageRegistry` clones share a real `sync.arc.Arc` state owner, a real
`sync.RwMutex`, the executor and status sender. `Cell` owns and destroys its lock
and state; guards retain that owner while a read or write lock is held. Guard
cleanup is idempotent and uses explicit deferred drops so the lock is released at
the source scope boundary, including early returns. All state accesses are inside
a corresponding guard. Mutation through a read-only V Arc projection is confined
to the guard's internal synchronized implementation.

Native languages, adapters, matchers, loaders, themes, channels, parsers, stores,
errors and callback environments carry complete native owners through real Arcs.
The resource identifier is diagnostic/native routing metadata; it never replaces
ownership. Native paths preserve platform bytes/code units. Grammar and language
work items move by value into the executor, and their `run` methods consume the
work item. Outstanding channels and captured registry state therefore remain alive
until completion or cancellation. Registration/outcome arrays own their elements;
getters borrow with explicit apostrophe lifetimes. Rust clones become Arc clones,
`IClone`, or explicit value clones at the same retention boundaries.

## Required native adapters

`Host` contains the only imported-module placeholders, with no successful default
implementations. It supplies AvailableLanguages indexing and matching, language
construction and query validation, native LSP adapter caching, watch/mpsc/oneshot
channels, filesystem/path operations, imported defaults, Unicode lowercase,
executor scheduling, parser/WASM-store operations, and full native error
conversion. `LanguageConfig.native`, settings native owners, query/context/
toolchain owners and native language objects retain imported fields not projected
by this source. Real adapters must retain and operate on those complete values.

`spawn_language` and `spawn_grammar` take ownership and queue the concrete V work
item. They must not execute it reentrantly while a registry lock is held. Native
`await_*` calls suspend the background worker until its channel is ready;
`read_file`, loading and native construction likewise run on that worker.
Constructing or cloning a registry does not provide a GUI executor by itself.
Channel sends preserve cancellation/error ownership, and native release handlers
cancel unfinished work. `error_failure` preserves all native causes and their
lifetimes, not just the displayed message.

## Validation

The focused suite covers borrowed outcomes, native registration precedence and
batch notification, coalesced load identity, stale-load replacement forwarding,
WASM-store restoration and failure caching, native grammar immunity, LSP ordering
and precedence, status cancellation/pruning, monotonic IDs/reload settings, and
shared grammar-name identity across replacement. The negative fixtures require
move rejection for a consumed registration and lifetime rejection for a native
Arc borrow returned from a local owner. The imported positive fixture validates
repeated borrows, real Arc shared counts, final native destruction and Weak expiry.

Initial focused validation used unmodified V 0.5.3
`c3eb07b214707c70793bfcede8198059c8bb599b`, with `-ownership -gc none` and an
all-declaration `-no-skip-unused` build. The exact receipt is generated by the
batch7 validator. The behavior suite is also run under GCC AddressSanitizer with
`detect_leaks=0:abort_on_error=1` to check the concrete shared-state and guard paths.

The final batch receipt records the subsequent complete focused-gate rerun on
unmodified V `7fc5ca674a0125a474fe0ad675900eb31a481c76`. The earlier sanitizer
result retains its original compiler revision in the batch report.
