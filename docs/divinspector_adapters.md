# Div inspector translation

Source: `crates/inspector_ui/src/div_inspector.rs`, rank 338, Zed commit `1ee5d079e0c70319134f3579db345be210b808bb`. All 19 production functions and their production comments are mapped in `divinspector_translation.json`; inline tests are excluded.

The translation executes initialization state changes, initial-style restoration, reflection method selection and invocation, JSON override subtraction, Rust-over-JSON precedence, diagnostics, completion generation and deferred selection, and the complete inspector render tree. The completion range algorithm intentionally retains the source's suffix-relative `rfind` offset, including its unusual cursor-in-the-middle behavior. Unicode letters and numbers remain identifiers.

## Imported service contracts

`Host` represents imported GPUI/Project operations, including project worktree creation, opening the empty relative project path, language loading, buffer snapshots, editor settings, native subscriptions, and window notifications. `begin` returns a native request owner; its release callback must cancel unfinished work. `poll_initialization` resumes the exact JSON-worktree/open-buffer then Rust-language order, including the Rust attempt after a JSON failure. The Rust buffer remains outside the project buffer store. The bridge must route subscribed `BufferEdited` events to `json_buffer_edited` and `update_json_style_from_rust`; `DeferredSelection.run` is the deferred completion callback. Native event scheduling remains the bridge's responsibility.

`StyleCodec` supplies GPUI's style schema and lenient serde behavior. `Style.values` represents present refinement leaves, keyed by their full structural paths, with canonical JSON values. The bridge must flatten and rebuild nested optional GPUI refinements consistently so equality, superset, subtraction, and replacement have the original `StyleRefinement` semantics. Every reflected method supplies its actual invocation callback, name, documentation, and computed default style; StyledExt entries precede Styled entries. The module does not assume a fixed list of methods or discard unknown JSON properties.

`Node` is an owning render description with every source layout property, editor reference, label, tooltip, and reset action. GPUI rendering/typography and native editor text editing are imported services. Editor nodes retain cloned Entity owners, so rendered editors remain alive even after the inspector is dropped. The reset action captures a WeakEntity and can dispatch only while the inspector is alive.

## Ownership

`Entity` clones retain the same `sync.arc.Arc[NativeResource]`; `WeakEntity` does not keep its allocation's payload alive. `NativeResource.drop` invokes the bridge's release hook exactly once. The inspector owns subscriptions and pending requests; its initialization task retains the captured Project. Completion providers and deferred callbacks carry weak identity references. Read-only resource borrows use named `'a` lifetimes and cannot escape the owner. Missing native integration is explicit in typed interfaces, while source-local bodies are implemented.

## Verification

Ten behavior groups cover deferred initialization, pending cancellation/Weak expiry, error ordering, reflection precedence, JSON preservation, diagnostics, reset errors, completion selection/ranges, render/state reuse, and retained editor nodes with expired callback observers. Ownership fixtures reject moved entities and escaping a native-resource borrow; an imported positive control checks Arc identity and final-owner cleanup. Validate with the current upstream compiler and `-ownership -gc none -no-skip-unused`; the batch execution receipt records the exact compiler revision.

Current upstream ownership code generation requires explicit deferred releases for some heap-promoted owning temporaries. The port uses explicit `Entity.release()` on known-owned clones while retaining compile-time ownership checking. Native regressions assert 9 resources released while the two editor owners remain in a retained render tree, then all 11 released when it is dropped. This is an implementation workaround in the translation, not a compiler patch.
