# ACP connection ownership translation

This package translates `crates/acp_thread/src/connection.rs` from Zed revision
`1ee5d079e0c70319134f3579db345be210b808bb`, blob
`bfab1975a72562575d299008c60e26ce3d5ff5d6`. Production ranges are lines 1–971 and
1751–1754. The latter range contains the conditional test-support re-export,
which adds no production function body. The inline support/test modules at
972–1750 and 1755–1934 are excluded. The ledger maps all 106 production functions,
including 23 required trait declarations, and retains 109 actual Rust comment
tokens in `source_comments.v`. URL/string contents are not counted as comments.

## Local behavior

The connection and capability methods implement every default from the selected
source: false/true feature flags, optional absence, no-op notifications, exact
unsupported-operation messages, completion versus receipt paths, and the two
composed defaults. Session history calls load support first and only queries
resume support when needed. Automatic close policy delegates to explicit close
support unless the backend overrides that policy. Choosing a receipt capability
does not check registration or start transport work; prompt preflight is a
separate operation.

Session updates preserve v1/v2 wire provenance and all three `MaybeUndefined`
states. Omitted titles/timestamps remain untouched; null clears them; equal
values still replace the title owner. Timestamp parse errors retain the prior
timestamp and emit the source warning. Metadata application always runs,
including when a title change already made the return value true. Session ID,
working directories, and creation time are not changed by this method.

Protocol error inspection borrows the original message/data within an owned
context chain. It searches for legacy, v1, then v2 SDK error types in that order.
A direct `AuthRequired` takes precedence; otherwise only the SDK authentication
code qualifies, and the canonical SDK display text is omitted from the optional
description. Arbitrary JSON is retained as supplied bytes, including integer
lexemes above 2^53. It is never passed through a floating-point JSON decoder.

Permission lookup searches in source order and checks each choice's allow entry
before its deny entry. Choice outcomes clone the selected ID and attach terminal
patterns only when nonempty. Checked-pattern outcomes ignore duplicate and
out-of-range indices, retain pattern order, and use the first choice. Empty
selections or missing choices return absence. The wrong-variant debug assertion
is preserved in non-production builds; production builds return absence.
Grouped model-list emptiness is determined by the number of groups, including
when an existing group has zero models.

`build_terminal_auth_task` moves the ID, command, argument vector and environment;
it clones the label for its two display fields and moves it into the command
label. Both launch flags and `HideStrategy.always` are set locally. The
`TerminalDefaults.use_imported_defaults` marker instructs the task adapter to
apply the imported `SpawnInTerminal::default()` values for fields not assigned by
this source. No values for those external fields are guessed.

## Ownership representations

* `SharedText` owns a real `sync.arc.Arc[acpconnection.TextCell]`, with a concrete
  idempotent destructor. IDs retain or borrow it according to the Rust operation.
  Client IDs use 16 operating-system random bytes with UUIDv4 version/variant bits.
* `AgentConnection` and the ten capability wrappers own `SharedHandle`, which
  contains a real Arc. This is the portable shared-owner representation of
  Rust `Rc`; it does not make the underlying GUI/backend callback thread safe.
  No owning payload is stored in a V `shared` field.
* Native payload construction fixes the concrete V type, an owned one-element
  payload slot, and its monomorphized destructor together. `into_any` retains the
  same allocation; checked downcast compares the recorded concrete type before
  any cast. A failed consuming downcast releases the incoming owner.
* `SharedText.as_str`, `AgentModelId.as_str/as_ref`, `NativeContext.borrow`,
  `TypedAgent.get`, `auth_methods`, permission lookup, and protocol-error views
  carry explicit apostrophe lifetimes. Borrowed values cannot outlive their owner.
* Owning optional payloads use zero-or-one arrays; copy-only optional timestamps
  use a presence bit. This avoids owning-option extraction aliases observed in
  the upstream compiler. Native adapters must enforce the zero-or-one invariant.
* `NativeRequest`, `NativeReply`, `NativeResource`, and `Task` have concrete,
  idempotent destruction. Unsupported consuming methods explicitly destroy their
  inputs before returning. Capability-array fixture cleanup pops each actual
  owner rather than cloning an iterator value. Release assertions remain enabled.

## Required imported adapters

`AgentHooks` supplies the implementation of required external trait operations
and any explicitly overridden defaults. Its `overrides` table selects only
actual overrides; local defaults never dispatch an unimplemented operation.
Queries borrow a `SharedHandle`, immutable request and app context. Task calls
consume a handle and request, so an asynchronous implementation can move those
owners into its task captures. Notifications borrow their inputs. No local
permission, model-list, session-update, error-selection or capability-default
algorithm is delegated through this table. Missing required operations produce
named dependency errors (infallible Rust query boundaries surface an adapter
contract violation as a panic). `auth_methods_installed` distinguishes a valid
empty authentication list from an absent required adapter.

The GPUI task bridge owns a native cancellation/release token, captured handles,
and a single completion. Its `TaskKind` and `TaskValue` describe the imported
result contract. An override must return the requested kind and the corresponding
result variant. Native polling can return pending or one owned completion.
Dropping a pending task requests cancellation once and releases captures; a
completed task releases its owners without requesting cancellation. Receipt
submission still means acceptance, not completed execution. Transport loss is
represented by an `AgentError` frame of kind `submission_disconnected`; context
frames are retained independently.

The source's `chrono::DateTime::parse_from_rfc3339` and sibling
`MetadataUpdate::apply` are typed `SessionUpdateAdapters` operations. The parser
must normalize to UTC seconds/nanoseconds with Chrono behavior. The metadata
adapter receives the original wire version and omitted/null/value state; v1
replacement and v2 patch/equality behavior belong to that imported sibling.
Missing adapters report explicit dependency errors. SDK error-code numeric and
display constants are supplied by `ProtocolErrorCodes`, rather than guessed.
Protocol/JSON serialization, GPUI entities and watch channels, icon and disabled
reason integration, and native executor scheduling are likewise external typed
contracts. Tests inject these boundaries and do not contact agents or services.

## Validation

Validation uses the unmodified upstream V compiler recorded in
`acpconnection_translation.json`, with `-ownership -nocache -W -gc none
-enable-globals -cc gcc -no-parallel`. The production shared-library gate adds
`-no-skip-unused -shared` so every local production body is compiled. The focused
suite has 19 groups covering defaults, overrides, copied/shared IDs, terminal
auth construction, consumption of unsupported requests, task completion and
cancellation, weak expiration, all optional capability owners, typed downcasts,
session-update branches, protocol/auth errors, model lists, and permissions.
The same suite runs under AddressSanitizer and UndefinedBehaviorSanitizer.
Native payload, project/entity, watcher, callback/task-token and shared-owner
release counts are asserted exactly. Leak detection is disabled for the compiler
and standard-library allocations in the `-gc none` executable; this does not
disable address/undefined checks or the exact native-owner assertions.

A small public smoke expression is `AgentModelList{}.is_empty()`.
`NativeResource{}` is an independently movable owner for compile-negative checks;
`shared_text('model'.to_owned()).as_str()` demonstrates the lifetime-bearing ID
borrow when its owner is bound to a local variable first.
