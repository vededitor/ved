# Model selector components (rank 995)

Source: `crates/language_model_selector/src/model_selector_components.rs` at
`1ee5d079e0c70319134f3579db345be210b808bb` (GPL-3.0-or-later).
The adjacent translation map covers all 18 production functions. The source
contains no production comments.

`ModelSelectorHeader`, `ModelSelectorListItem`, `ModelSelectorFooter`, and
`ModelSelectorTooltip` preserve all builder options and render decisions. The
rendered records retain spacing, borders, label/icon colors, cost tooltip
classification, selected/disabled indicators, hover-only favorite buttons,
configuration actions, focus, and both tooltip keyboard shortcuts.

## UI2 host

`Ui2Runtime` is the external UI2 boundary. `show_*` consumes a rendered record so
the UI2 host can retain callbacks and actions for its native element lifetime.
`key_binding` returns either an actual shortcut or a successful absent value;
adapter failure is a separate error. `show_list_item` must show its favorite
button only when the hover slot is enabled and `favorite_handler` is present.
The host delivers clicks through `click_favorite` and footer `click`.
`MissingUi2Runtime` returns explicit missing-adapter errors.

The dynamic Rust action is represented by an owned action name and serialized
payload. The host must reconstruct and dispatch that exact action. A native
focus handle is retained through `FocusHandle`, which owns an `arc.Arc` resource;
the caller supplies its release callback, run when the final owner drops.

All Rust consuming builders and `RenderOnce` methods consume owning V values.
Retained favorite handlers are owning interfaces. Read-only event methods
borrow the rendered record, and repeated action dispatch explicitly clones its
action payload. No Rust UI import or ownership suppression is used.

## Validation scope

Compile and test with the current production-built upstream compiler using
`python3 scripts/validate_top1000_tail20.py --module modelselectorcomponents`.
The validator compiles test files directly in ownership mode, avoiding the
upstream `vtest` helper's own ownership errors. UI2 rendering and native shortcut
lookup require a connected host; compilation does not establish graphical
integration.
