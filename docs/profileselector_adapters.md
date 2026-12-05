# Profile selector translation

Rank 372, `crates/agent_ui/src/profile_selector.rs`, pinned to Zed
`1ee5d079e0c70319134f3579db345be210b808bb`, blob
`7c3f6ff2b63980220f39954f0c70c72f309447c4`. The complete production prefix is
lines 1–844; the following inline Rust test module is excluded by the ranking
rule. The map covers all 33 function bodies and the five required trait methods.
All 26 production comments are retained in `source_comments.v`.

## Implemented behavior

The module retains provider defaults, fresh ordered profile cycling, lazy picker
creation, settings refresh, closed-menu selection reveal, candidate/header
construction, restricted-tool filtering, built-in documentation, synchronous
and asynchronous fuzzy requests, cancellation, stale-query and failed-weak-update
checks, selection clamping, confirmation, deferred dismissal, and every selector,
row, tooltip, documentation-aside and footer rendering branch.

Source edge behavior is explicit: an unknown cycle ID starts from the second
profile; the custom header is inserted only once and only after a preceding row;
empty-query updates do not set the previous cancellation flag; async completions
check the query string without introducing an extra generation guard; malformed
match IDs are omitted; a selected profile entry dismisses even if its candidate
no longer exists; a deferred dismissal emits immediately and clears the query
later. A row warning and its documentation share one hover popup.

## Required native adapters

`Host` is a required typed boundary for GPUI/App, settings, profile providers,
fuzzy execution, telemetry and imported native UI components. There are no
successful fallback stubs. A native instance is scoped to the calling selector
or picker context, just like the Rust `Context<T>` argument. `observe_settings`
registers a callback to `settings_changed`; its returned lease unregisters the
subscription when dropped. `create_picker` creates a native list picker with the
specified scrollbar and width and routes callbacks to the selector's one owned
`PickerState.delegate`. Its returned focus handle is the picker's own focus,
while the delegate retains the caller's original focus for ManageProfiles.

`Provider` implements the translated `ProfileProvider` interface. The required
provider calls borrow its real resource lease. Two override flags select whether
`is_restricted` and `profile_downgraded` invoke native overrides or execute their
source `false` defaults. The host must return settings and AvailableProfiles in
the native IndexMap order, with unique profile IDs, and implement the imported
restricted-tool policy. The local V function retains the enabled/tool-policy
short circuit and original order.

`block_on_search` implements foreground blocking on the missing fuzzy future.
The native async scheduler owns each `SearchTask` passed to `spawn_search`, and
its returned task lease must cancel/drop that pending task and its captures when
dropped. It executes `SearchTask.run` using `SearchHost.match_strings`, awaiting
the native fuzzy operation before returning the completion to the UI thread.
`StringCandidate` carries the original id and string; the adapter constructs the
native preprocessed `StringMatchCandidate` before calling the service. Both
request paths preserve `case_sensitive=false`, `smart_case=true`, `limit=100`,
background executor and cancellation owner. `try_update_picker` validates and
routes the captured native weak target and returns an owned native update guard
that keeps the upgraded entity/context alive until the local update ends. A
failed update is ignored as the Rust
`.ok()` call does. `defer_clear_query` must schedule the native picker query setter
for a later UI turn; that setter then invokes the normal empty-query update.

`profile_switched` emits the exact event name **Agent Profile Switched**, with
`profile_id` from its argument and `source` equal to `cycle` or `picker`.
`Node` is a typed recipe for native Button, ListItem, HighlightedLabel, KeyBinding,
container and PickerPopoverMenu components. The renderer must apply native
component behavior and keep all captured handle owners alive with the nodes.
`Layout.direction` invokes the native h_flex/v_flex helper before the other
properties. Native Buttons provide their normal click/propagation behavior;
`dispatch_click` adds the source's corresponding action handler. Hover handlers
retain the native weak picker target and call the local hover branch. The
profile tooltip is built lazily by `render_profile_tooltip` with current theme
and keybindings. Documentation asides retain an immutable shared capture and
build a fresh render tree each time. No drawing, focus manager or fuzzy scorer
is substituted with local dummy behavior.

## Ownership

Profile IDs use actual `Arc<string>` storage, matching the imported
`AgentProfileId(Arc<str>)`. Providers, candidate snapshots, executors, native entity
handles and the documentation renderer's Rc capture use real shared owners.
`NativeRef` retains an Arc of a native release lease; plain integer IDs are never
used as a substitute for owning captures. Source moves into selector/delegate
constructors and async jobs are consuming V APIs. Source shared borrows are
short-lived V references; mutable state updates require `mut`. Snapshot accessors
return independent owned data rather than references into mutable arrays.

The cancellation flag uses the current unmodified V `sync.arc.Atomic[bool]`,
which owns an actual shared atomic allocation. Its ordering is stronger than the
source Relaxed ordering and preserves the cancellation semantics. Async tasks
retain their provider and candidate owners until completion or cancellation.
Task/completion consumption explicitly drops transferred source owners after
retaining the owners needed by the next phase, avoiding an upstream inferred
borrow that would otherwise extend capture lifetime. No `unsafe` blocks are used
in this module.

Imported dependency details were checked at the same Zed pin:
`agent_settings/src/agent_profile.rs` blob
`1283dbf1ea1508d3f91a8aa5da04a8f6505b6d50` confirms ordered profiles and the exact
built-in IDs `write`, `ask`, `minimal`; `agent_settings.rs` blob
`48325b15739dc71c8988826bbf279ae931a9ebe4` confirms Arc-backed profile IDs;
`agent_ui/src/ui.rs` blob `48bf444709f1eff455630ffabdbbbc676871fa33` supplies the
missing dock-dependent documentation-side service. Scalar theme/style types and
native resource leases are reused from the completed `buttonlike` module.

## Validation

The full-production audit passes all 38 source function/declaration mappings and
26 comments. Fourteen behavior groups pass with the unmodified V ownership
compiler at `03b6396996becea6f8a2d9fbce698aa978dcd54c`, `-ownership -nocache
-gc none -no-skip-unused -W`, including AddressSanitizer and UBSan. Leak detection
is disabled in the shared sanitizer gate; explicit shared-owner counts and a
native release thunk verify provider captures release once after the async job
and its completion are consumed.

Two marked negative fixtures reject reuse after the source consuming
`candidates_from` API and the source async move body's `SearchTask.run` API. The
positive fixture returns owned candidates whose shared profile ID remains alive
after the input scope ends. This source exposes owned/shared returns rather than
a borrowed-return API; these tests do not claim that the current V compiler
rejects every raw local-field address escape.
