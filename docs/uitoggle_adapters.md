# Toggle components translation

Rank 353, `crates/ui/src/components/toggle.rs`, pinned to Zed
`1ee5d079e0c70319134f3579db345be210b808bb`. All 1,100 source lines are production,
including the Checkbox, Switch and SwitchField component previews. All functions
are mapped, and every production comment is preserved in `source_comments.v`.

The module implements every constructor and consuming builder, checkbox colors
and icons, switch colors and f32 blending, labels, accessibility, focus styles,
density spacing, full-width layout, descriptions, tooltips, event gates, and all
three complete previews. Source distinctions are retained: an unset switch
label position hides the visible label while still providing the accessibility
label; an indeterminate toggle inverts to selected; checkbox visualization mode
suppresses hover/pointer styling but does not remove an explicitly supplied
click handler. Disabled switches retain the source pointer cursor while losing
click handlers and keyboard tab registration.

## Native boundary and ownership

The new `buttonlike` module supplies the typed `Node`, f32 color/theme types,
real native resource leases, callback dispatcher and element IDs. A renderer
must realize these plans using native GPUI/UI primitives; no window, drawing,
layout engine or native widget is fabricated. Icon-button and keybinding nodes
carry the exact requested native component properties. The renderer must keep
listener and tooltip owners alive with their nodes, apply propagation flags,
and preserve parent/child order and native event dispatch behavior.

`Callback` owns native closure captures through its release thunk. Checkbox
handlers and tooltips move uniquely. The source Switch's Rc handlers and
SwitchField's Arc/Rc handlers use real `sync.arc.Arc` sharing; they are still
invoked on the UI thread. Keyboard and pointer handlers retain the same closure
allocation, and the last owner releases it once. SwitchField's info-icon click
listener intentionally does nothing after stopping propagation, preserving the
source behavior that prevents an info click from toggling the field.

`KeyBinding` is an owned snapshot of the missing native keybinding component,
with retained native handles, keystrokes, and its resolved accessibility shortcut.
If `shortcut_text` has not been resolved (as in the platform-neutral preview),
the switch node retains those keystrokes explicitly: the native renderer must
call the native `keyboard_shortcut_text` before installing its accessibility
metadata. Static preview tooltips carry their source text in `tooltip_text`;
the renderer builds the corresponding native Tooltip. These are explicit native
service boundaries, not replacement toggle logic.

The source ToggleState inverse behavior was verified in the pinned
`ui/src/traits/toggleable.rs`; spacing and Hsla helpers are shared with the
verified button-like adapter. Component scope, description and preview entry
points are available for the native component registry.

Nine behavior groups cover style/color branches, icons and placeholders, extended
click payloads, light-theme blending and scaled geometry, label and accessibility
rules, shared keyboard/pointer captures, every field layout branch and tooltip
click propagation, all preview groups, and exact once release of shared captures.
Ownership fixtures reject reuse after a consuming checkbox builder and after
the actual Switch RenderOnce API; a positive fixture returns an owned render
plan retaining its handlers. This source exposes no borrowed-return API. The
upstream compiler still accepts some raw local-field address escapes, so the
fixtures test these source consuming APIs rather than claiming general Rust
borrow-checking completeness.

## Validation

The complete production module, nine behavior groups, two marked actual-API
ownership rejection fixtures and one positive ownership fixture pass with the
unmodified V ownership compiler at
`03b6396996becea6f8a2d9fbce698aa978dcd54c`. The focused batch validator also passes
AddressSanitizer and UBSan (`detect_leaks=0`); explicit counted-release assertions
check the shared native handler lifetime. The source audit verifies 51 mapped
functions and 63 production comments against the pinned blob.
