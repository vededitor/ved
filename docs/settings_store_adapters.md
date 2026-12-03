# Settings store translation and ownership

The `settingsstore` module translates rank 87, `crates/settings/src/settings_store.rs`,
from Zed commit `1ee5d079e0c70319134f3579db345be210b808bb`. Production scope is Rust
lines 1–1707: 81 function bodies, nine trait declarations and 114 comment entries.
The trailing inline test module, two test-support helpers and the nested `trail`
function inside one of those helpers are excluded. The comment ledger retains even
the documentation of those excluded helpers, with an explicit scope explanation
beside the production implementation.

`scripts/record_settings_store_translation.py` verifies the source SHA-256 and
license, regenerates the inventories and maps every production body to real V
symbols. It also maps 29 macros, 65 closure sites, nine derives and two separate
async blocks. `scripts/audit_ranks_77_87_99.py` independently checks these records.
Inventory coverage is traceability evidence; the behavior and ownership checks
exercise the implementation separately.

## Values, references and destruction

Build with unmodified V `-ownership`. `SettingsStore` and `Update` are unique
owners. The store owns its registry, sorted local data, cached typed values,
file-error records, pending updates and watcher resource. An `Update` moves into
one pending queue entry, and that entry consumes it once when executing the
callback. A callback receives a mutable borrow of the content being edited.
Stateful updates use `new_owned_update` with a concrete `SettingsUpdate` struct
that owns its captured fields. The interface box has normal V field destruction,
so cancellation also releases captures without invoking the callback. The
`new_update` convenience constructor accepts only capture-free functions.

Rust `Rc<SettingsContent>` becomes `ContentRef`, backed by a real `sync.arc.Arc`.
The default and initially merged settings share their allocation. Updating
defaults clones their content before replacing the allocation, preserving the
copy-on-write behavior of `Rc::make_mut`. Public `ContentRef.get`,
`SettingsStore.merged_settings` and `raw_default_settings` spell out their
intended receiver lifetimes. On the pinned compiler these annotations are erased
during parsing; enforcement comes from inferred ownership and return provenance.
The negative fixtures therefore verify the actual local-owner escape rejection
instead of treating the lifetime annotation as sufficient evidence.

The negative fixtures verify these lifetimes against the unmodified compiler:
returning content or payload references from a local owner is rejected at the
return, including both store content getters. Separate fixtures reject reading a
moved Value and submitting the same unique Update twice. The positive control
retains actual Value/ContentRef Arc owners and reads them after the original
owners are dropped. `docs/settings_store_ownership_validation.json` records the
compiler revision, fixture hashes and exact diagnostic locations.

`Value` stores an actual V `SettingPayload` interface inside an Arc allocation.
It does not serialize an arbitrary settings value or simulate its lifetime with
an integer. `RegisteredSetting.from_settings` creates a concrete payload;
`setting_type_id` supplies the downcast/registration key; registrations must use
distinct identifiers for distinct concrete settings types. Assigning a global or
local value checks that key. Implementations of the interface should borrow
their receiver when reporting the type identifier. Reading a payload through
`Value.payload` creates a borrow tied to that Value.

The public typed getters return retained `Value` owners, an intentional V API
adaptation of the Rust borrowed `&T` results. A returned value therefore remains
valid after a store update or destruction. Immutable `Arc<RelPath>` values are
represented by independent owned path strings; path identity is never observed
by this source file. Optional owning data uses zero-or-one arrays, keeping
absence distinct from an empty settings object.

`try_read_global` also gives its capture-free callback a retained Value owner.
The original `fn (&Value) R` shape let a caller choose a reference result and
escape a temporary payload through the generic callback; the compiler accepted
that measured probe despite correctly rejecting the direct getters. The probe
and compiler revision are recorded in `settings_store_callback_escape_probe.json`.
Consuming a Value in the callback makes the payload borrow local to that callback.
`try_read_global_with_context` supports stateful FnOnce readers by moving a
separate concrete context into the callback. When no store exists, it drops the
context without invoking the reader. Neither API requires cloning the concrete
settings payload.

The generic `update[R]` helper transfers the unique SettingsStore into its
capture-free callback and returns `(SettingsStore, R)`. The callback mutates its
local owner and returns that owner with an independent result; the caller or host
must rebind the returned store. This preserves mutation and arbitrary owning
results. The source-shaped `fn (mut SettingsStore) R` rejected a direct reference
result, but the pinned compiler accepted the same reference wrapped in a struct.
`settings_store_update_escape_probe.json` records both separate measurements.
Transferring the owner makes a forbidden borrowed result fail inside the callback;
negative fixtures cover direct and wrapped results for both the update and reader
callbacks. The behavior fixture exercises an owning result with a string and an
array while retaining the returned mutated store.

`Host`, native `Resource`, `Completion` and typed `Value` clones retain their
actual Arc allocations. A resource keeps its host alive until its final owner
releases it. Resource destruction calls the native release callback exactly once
for a watcher, profile observer, editorconfig entity or schema generator. The
host's own release callback runs after its final owner is dropped. Custom Drop
methods release native fields and replace collections with empty values so their
previous allocated storage is also destroyed. No unsafe
ownership escapes, compiler patches or disabled ownership checks are used.

## Preserved settings behavior

Full recomputation merges defaults, extension settings and global settings. It
then merges user, selected release-channel and selected OS settings if there is
no active profile or the profile base is `user`; it merges the selected profile
next, and server settings last. `disable_ai` is then ORed across every local
settings object, including other worktrees, so global UI can observe project
policy without a path context.

The source has a distinct local-only path. That path retains the previously
merged content but resets `disable_ai` from defaults, global settings, plain user
settings, server settings and all projects. It omits extension, profile, release
and OS contributions in that reset. This translation preserves that asymmetry.

Local records stay sorted by worktree and relative path. Recomputing builds a
stack of merged ancestor content across the complete traversal, and only then
skips typed cache updates outside the changed subtree. Prefix checks use path
components, so `foo` is an ancestor of `foo/bar` but not `foobar`. The original
source does not erase a removed directory's per-type cached entry inside
`set_local_settings`; this translation preserves that behavior. Whole-worktree
`clear_local_settings` explicitly clears those entries and editorconfig state.

`SettingsFile.compare` implements project-first precedence, ascending project
worktree IDs and descending project paths, followed by server, user, global and
default. The UI's `get_all_files` separately reverses the complete sorted local
map and intentionally omits global, extension and profile layers, as the source
does. Field queries preserve the target-file inclusion rules and exclude
unrelated project paths. Field pickers operate on the complete `Json` projection;
their returned values are independent owners.

Parsing and migration keep separate statuses. Failed migration falls back to the
original text. Partial parse results can update stored content while retaining a
parse error. Repeated identical user/global text returns `unchanged` without
discarding the previously recorded error. A lossy `SettingsParseResult.result`
gives parse errors precedence over migration errors. Successful in-memory
migration still requires user action because the original file needs updating.

Task/debug content submitted as local settings is rejected. The Debug error
path intentionally uses `task_file_name`, matching the pinned Rust source.
Outside-worktree paths route only to editorconfig; other kinds are logged and
ignored. Language semantic-token rules remain a separate per-language map.

## Executor and file-update contracts

The host drives `process_next_update` and `poll_settings_files` on one serialized
foreground executor. Native callbacks that correspond to an await must resolve
the actual operation and return its real result. They must not report a pending
operation as successful, or reenter the same mutably borrowed store. These are
explicit integration boundaries for the missing GPUI/Fs executors, not a claim
that a synchronous adapter can transparently replace every GPUI event loop.

The queue preserves FIFO ordering. Each update loads the latest disk text,
consumes its edit callback once, obtains JSON edits, checks whether the configured
file exists, canonicalizes an existing file (including symlinks), atomically
writes the edited text, then updates the user settings in memory. The completion
gets the actual success or error. Errors are also logged, and the next queued
update can still run. Only a typed `FsError` with `not_found` selects initial user
settings; unrelated filesystem errors propagate.

A `Completion` retains a native futures oneshot allocation through a real Arc
resource. Native create/read/resolve/release callbacks implement only that missing
primitive; V decides when to complete, propagate an error or cancel and refuses
to overwrite an already completed result. This avoids storing mutable state in
an uncollected V `shared` wrapper under `-gc none`. Dropping the caller's completion does
not cancel a queued update. Clearing/closing the queue or dropping the store
closes unexecuted completions without calling their callbacks. Native filesystem
hosts remain owned by the queue until execution or cancellation. A host should
drive the queue after submissions; it may keep processing while completions have
no external observers.

The watcher first awaits global content, then user content, applies user first
and global second, and emits each initial callback. Later stream-selected events
update the matching file, emit its result and refresh windows. One native watcher
resource must retain both underlying streams and watcher guards until release.
Dropping or replacing it cancels both subscriptions. A profile observer resource
delivers `active_profile_changed` through the same serialized executor.

## Missing sibling primitives

Every `NativeApi` field has an explicit error or panic default. An unconfigured
dependency cannot silently claim to have parsed, written, watched or generated
anything successfully. The host provides these operations:

Function-valued API arguments, `NativeApi`, schema field pickers and registration function pointers must be
capture-free function declarations. Their state belongs to the explicit host
context and its release callback, or to a concrete owned `SettingsUpdate`
implementation. The current compiler does not destroy implicit captures stored
in ordinary function fields; resetting such a field would not fix that lifetime.

| Boundary | Required behavior |
| --- | --- |
| `parse` | Implement the relevant `RootUserSettings` parser; return full content and selected release/OS projections, ordered profile names, partial results and exact parse status. `project` must return only the project-content projection wrapped in otherwise default content. |
| `migrate` | Return changed text, no change, or the real migration error. |
| `merge` | Implement the concrete `SettingsContent.MergeFrom`, including field-specific replacement/extension behavior and saturating booleans. |
| `serialize_user`, `infer_indent`, `json_edits` | Preserve the complete user document, profiles and unknown represented fields; implement serde/settings_json semantics and return edits in the native primitive's order. |
| `vscode_content` | Convert the external VS Code settings object into complete settings content. |
| `Content.data`, `Content.disable_ai` | Retain all concrete settings fields in the Json projection and expose `project.disable_ai` separately; parsers, mergers and concrete `from_settings` callbacks must honor that projection. |
| Path and filesystem callbacks | Preserve the native paths, relative-path validation, typed not-found errors, canonicalization and atomic-write completion. `debug_path` implements the native Path Debug representation, including quotes and escaping in diagnostics. |
| Registration/context callbacks | Supply the concrete settings inventory, default semantic-token-rule initialization and current active-profile name. |
| Editorconfig callbacks | Own the native entity, route configuration changes, remove worktree state and report whether state exists. |
| Watcher/context callbacks | Start/retain both streams, deliver ordered initial and selected later results, cancel on release and refresh/notify at the requested points. |
| Completion callbacks | Own native oneshot state, return independently owned snapshots and atomically resolve at most once; resource release destroys the allocation after the final V owner drops. |
| Schema callbacks | Implement schemars draft 2019-09 with unknown-field and trailing-comma transforms, register the root type, provide references/definitions, replace individual subschemas and return the final root. |

Schema customization itself stays in V. It inserts installed language names,
file-type fallbacks, per-LSP initialization/settings references, sorted unique
fonts plus GPUI aliases, themes, icon themes and action metadata. It preserves
unrelated LSP properties. Project schemas apply only the shared language/LSP
customizations. Schema resources are released on successful and failing paths.

The behavior fixtures use small explicit fake dependency implementations to
exercise these boundaries. They are not production replacements for the missing
crates or a claim that the complete editor is ready to run.

## Reproduction

```sh
python3 scripts/record_settings_store_translation.py /path/to/zed/crates/settings/src/settings_store.rs
python3 scripts/audit_ranks_77_87_99.py /path/to/zed --module settingsstore
V_COMPILER=/path/to/v/v bash scripts/test_settings_store.sh
V_COMPILER=/path/to/v/v bash scripts/check_settings_store_ownership.sh
```
