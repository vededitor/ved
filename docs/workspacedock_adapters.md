# Workspace dock translation

`workspacedock` translates rank 210, `crates/workspace/src/dock.rs`, from Zed revision `1ee5d079e0c70319134f3579db345be210b808bb`, blob `aba52db7a237c33f96f0c0448971d81b80d195b8`. The production scope is the complete 1–1595 line file. Its source map covers all 147 function bodies and trait declarations and all 25 source comments. Comments also appear verbatim in `source_comments.v`, including the activation-focus containment contract.

## Behavior kept in V

The Panel API preserves required methods, all default method bodies, entity-handle delegation, view conversion, valid-position cycling and its Left fallback. Position conversions, labels and axes are local. Rust's abstract Panel methods become typed required callbacks; default methods retain their concrete behavior. Equal panel priorities retain the debug-build assertion; production builds use the matching insertion position.

Panel insertion remains sorted by activation priority and shifts an existing active index. It installs the four panel observers, replays pending state, honors starts-open behavior, and notifies. Removal adjusts indices, closes a removed active panel and cancels its subscriptions. Panel lookup covers type, persistent name, protocol ID and entity ID.

Restoration distinguishes waiting for an unregistered visible panel from finished restoration. Late panel registration replays pending state, including zoom; explicit user open/activation changes discard pending state. Finished restoration ignores a visible missing panel but applies a hidden state. Initial open and activation operations preserve their internal-versus-user distinction.

Local event handlers implement focus redirection, workspace focus-in and dock observation, exclusive zoom, activation and close, settings-driven movement between docks and default-size invalidation. Same-axis moves preserve the complete size state; cross-axis moves reset it. Visibility and selection transfer only when the original panel was visible. Workspace serialization follows the source operations. Native registration delivers typed events to the local dispatcher rather than replacing these algorithms.

Resizing rounds after enforcing the six-pixel minimum and selects fixed size or flexible width according to axis and panel mode. The all-panels policy updates only panels using the active panel's sizing mode. Reset, cached size toggling, default-size fallback, clamping and deferred persistence remain local. Persistence keys prefer database IDs to session IDs and retain the `dock_panel_size` scope. JSON decoding uses strict numeric conversion and preserves the legacy missing `flex` field.

Rendering returns complete typed plans for the GPUI adapter: platform-default key context and Dock marker; focus tracking; theme roles; full-size horizontal/vertical layout; the correct edge border; cached panel view; and the deferred, occluding six-pixel resize handle, cursor, negative half-width offset, drag/mouse propagation and double-click reset/serialization. Empty docks retain focus and key context without panel styling.

Panel buttons preserve icon/tooltip eligibility, invalid-tooltip logging, active/inactive actions, zoom-aware focus, menu anchors, right-dock reversal, dividers, active-state tooltip cache IDs, accessibility labels, focus-before-dispatch ordering and numeric count badges. Context menus preserve position order, valid-position filtering, checked states, flex/fixed action conditions and per-panel hide settings. Active-center-item changes remain a deliberate no-op.

## Ownership

`PanelHandle`, `DockHandle`, `WorkspaceHandle` and `Environment` use real module-qualified `sync.arc.Arc` allocations. Concrete Drop wrappers release their original Arc fields. `WeakWorkspace`, `WeakDock`, detached `DockListeners`, and queued `PersistTask` captures preserve the weak relationships. Dropping the final Dock cancels its subscriptions and releases its entries, modal reference, environment and weak workspace. A detached listener cannot retain or resurrect the dock, and a persistence job skips an expired workspace.

Each `NativeResource` is a unique native ownership token with a real release callback; a zero token is empty. Panel subscriptions retain the strong panel captures required by the settings observers. Other observer bindings use the owning dock and weak native entity route. Native callbacks must preserve GPUI subscription lifetime and cancellation semantics.

`DockView['a]` holds the initialized dock mutex, unlocks on Drop, and returns a reference tied to the view. `PanelView['a]` borrows its real panel owner. Native references and callback contexts never become independent owners through these views. PanelSizeState models the Rust Copy value; its copy helper copies optional scalar payloads. Render and callback scopes release their guards and temporary Arc owners explicitly.

Optional owning panel names and cached icon labels use empty-or-singleton arrays. This preserves absent versus present-empty text without making an unwrapped borrowed option field a second string owner. These are ownership representations in the port; the upstream compiler is unmodified.

## Required native and sibling adapters

`PanelApi` supplies behavior imported from each concrete panel, `WorkspaceApi` supplies surrounding workspace and database operations, and `HostApi` supplies GPUI entity allocation, focus, settings, subscriptions, modal state, action dispatch, error logging and deferred execution. Missing required adapters fail explicitly. No local restoration, movement, sizing, menu or event algorithm is represented by an opaque callback.

FocusHandle and entity IDs are typed native registry identifiers. Their owning GPUI references are retained by the adapter's NativeResource context and the strong Environment/Panel/Dock owners carried by render plans and callbacks. Native adapters must keep these identifiers valid for that ownership scope, apply key-context platform defaults and theme roles, and honor render-plan ordering and cache invalidation. This focused module does not implement GPUI itself.

`HostApi.bind_dock` consumes detached listeners with a weak Dock capture. Its route invokes `DockListeners.dispatch`; canceled observers must drop the capture and subscriptions. `HostApi.detach` consumes a subscription for the native observer's lifetime. `defer_persist` consumes a task, runs it once through `PersistTask.run` or drops it on cancellation. Callbacks delivered through a DockHandle run within one serialized GPUI update; notifications and deferred jobs must be queued rather than synchronously reentering that same locked update. Native entity lookups for panel moves return a cloned target DockHandle.

## Validation

The translation manifest records the actual unmodified V revision, strict production compilation, source audit, test commands and exact source hashes. Focused fixtures cover trait defaults, ordering and lookup, restoration, focus/zoom events, sizing modes, movement, persistence, render plans, menus and expired weak callbacks. Their resources allocate native memory and free it through the actual Drop callback, with exactly one release required for every allocation. The same groups run normally and under AddressSanitizer/UndefinedBehaviorSanitizer. Process-wide leak scanning is disabled for V standard-library allocations; explicit native counters and shared-owner lifecycle assertions cover the translated owners. These are adapter-backed tests, not a claim of live GPUI display or database integration.
