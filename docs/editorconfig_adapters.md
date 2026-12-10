# Rank 823: editor configuration adapters

Source: `crates/editor/src/config.rs` at `1ee5d079e0c70319134f3579db345be210b808bb`.

All 44 production functions are mapped in `editorconfig_translation.json`. Source comments remain alongside behavior and in the exact comment ledger. Rust inline tests are outside the production ranking scope.

The `Ui2Host` interface supplies style creation, global/language settings, display-map calls, inlay invalidation, native minimap creation, ui2 notifications and settings-file updates. These belong to other Rust modules. The provided `MissingUi2Host` returns explicit adapter errors, or panics for required non-fallible callbacks, until connected.

Styles and callback captures move into `Editor`. Optional owned values use zero-or-one arrays; `style` returns an editor-backed borrow. Minimap, pending-task and callback handles use real `sync.arc.Arc[NativeResource]` owners with release callbacks. Clearing pending refreshes and replacing callbacks releases native resources when the final owner drops. The host may not retain references passed to it; retained work must clone its resource owners.

`MinimapVisibility` retains configuration and toggle bits, and `BreadcrumbsVisibility` preserves configuration versus override. Font updates choose the placeholder only when present and empty; wrap-width updates return false when an empty editor has no placeholder, matching the source. Mutations that were non-fallible in Rust return V results where a disconnected external dependency can fail.

Validation includes focused semantic tests and imported positive/move-rejection ownership fixtures. Passing module checks do not establish a connected desktop editor.
