# External agent settings page translation

Source: `crates/settings_ui/src/pages/external_agents_page.rs`, Zed
`1ee5d079e0c70319134f3579db345be210b808bb`, top400 rank 357. The production
prefix (lines 1–1031) contains 30 functions. The original inline Rust tests are
replaced by focused V behavior tests. The exact source comment inventory and
function mappings are in `externalagents_translation.json`.

## Imported boundaries

`Host` is the typed placeholder for the unavailable GPUI, project, editor,
settings, filesystem and workspace APIs. Every method describes one imported
operation; it has no generic command interpreter or source-function substitute.
`unicode_lowercase` is the required imported Rust `str::to_lowercase` primitive,
including multi-codepoint expansion, contextual final sigma and supplementary
Unicode letters. Sorting remains local: `collect_agents` computes each full
lowercase key once and compares keys while preserving the displayed name.
The fixture supplies exact expected mappings for those non-ASCII cases. V
`utf8.to_lower` is not used because its simple rune mapping differs from Rust.
The project lookup, agent sorting, fallback name/source, raw settings lookup,
all form construction/validation, collision checks, guarded removal, rename
mutation, callback branches and async continuation are implemented locally.

`Entity` wraps a real `sync.arc.Arc[NativeLease]`; its last owner calls the
supplied native release callback. `WeakEntity` is a real weak allocation
reference. `AgentId` shares its string through a separate Arc, matching the
upstream shared identifier. Borrowed resource/string access uses explicit
apostrophe lifetimes. The window handle is a copyable native window ID, as in
GPUI. A native host must preserve its own UI-thread/context constraints.

`CustomAgentServerSettings` has the upstream Custom/Registry discriminant,
command path, argument vector, environment, optional mode, typed string-or-bool
config values and favorite value vectors. The Registry variant ignores
command/arguments. The form preserves all advanced fields from either variant.
The native settings parser owns fallible-field recovery; raw user content is
read rather than resolved process settings. `SettingsEdit.apply` executes the
source closure against the latest file, including the stale-source guard.

## UI and callbacks

`Element` is a complete typed tree consumed by a future GPUI renderer. It
preserves layout, spacing, color/opacity, icons, button styles/sizes, focus,
scroll tracking, tooltips, source/neutral status, optional controls, divider
placement and labels. Native editor/focus/scroll handles are retained by the
tree. The imported settings-item layout receives the source's absent optional
arguments and false final flag. Environment remove IDs preserve their string
prefix and row index as `custom-agent-env-remove:<index>`.

Callbacks carry real owned Arc captures; callbacks requiring the settings
window use Weak references. Global removal, registry and documentation
callbacks can execute through `fire_global` without a live settings window.
The popover captures its original window and weak settings entity at render,
then builds its menu through `open_add_agent_menu` when opened. Configure reads
the latest raw settings at click time. Focus handles remain stable across
renders. A form's zero-or-one-element owned array is storage for Rust's
`Option<CustomAgentForm>`; replacing it retires the old editors and handles.

## Async settings-file entry

`AddSettingsEntryTask` owns the native open-file task and weak workspace.
`poll` begins the imported file operation, suspends while pending, and runs the
complete source continuation when ready. After opening starts, workspace
closure does not block completion. Task drop cancels/releases its native task.
The native settings parse/edit APIs are separated around the local
`insert_scaffold` mutation: unique-name search uses exactly `0..255`, including
the exhaustion case. Editor edits retain original byte ranges, and selection
uses the first edit's start and the source's exact restart/counting algorithm
in `find_text_in_buffer` (including its character-count offsets). The source
has no wiring for this future affordance; the translated entry points remain
callable. Open-task failures propagate; weak editor/settings edit failures
are logged, matching the corresponding Rust result handling.

## Validation

Compiler used: latest unmodified upstream V 0.5.2, revision
`6d98ebd4b2500a8a3916552cb74eeda432aeecff`. Production is checked with
`-ownership -nocache -cc gcc -gc none -no-parallel -W -no-skip-unused -shared`.
The batch 6 focused gate passed 12 behavior groups, AddressSanitizer and
UndefinedBehaviorSanitizer, exact source/comment coverage, two imported
ownership rejection fixtures and an imported positive control. Native weak
expiry assertions cover editors, focus, rendered trees and cancellation.
These adapters compile independently; native GPUI/settings integrations remain
explicit imported dependencies rather than a running editor application.

### Compiler lifetime details

Readonly optional-owner accessors make shared identifier and optional string
clones explicit before aggregate destruction. The completed open-file result
uses an owning release/defer around a separate borrowed continuation, so native
editor expiry is checked even where upstream escape analysis omits a temporary
cleanup. Imported settings writers own their filesystem and edit captures;
`SettingsEdit.release` provides idempotent retirement after the write callback.
The fixture exercises that contract, including identifier Weak expiry after save.
No compiler source, ownership checks or flags are altered.
