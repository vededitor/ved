# Button-like component translation

Rank 382, `crates/ui/src/components/button/button_like.rs`, pinned to Zed
`1ee5d079e0c70319134f3579db345be210b808bb`. All 999 source lines are production:
the component preview is included. The translation map records every function
and required trait method, and `source_comments.v` retains every source comment.

The port implements the complete style tables, conversions, size and elevation
rules, consuming builders, accessibility attributes, focus and cursor rules,
child order, pointer event synthesis and propagation, tooltips, and preview.
`SelectableButton` and `ButtonCommon` provide typed V contracts; their concrete
consuming implementations are mapped alongside each Rust declaration.

## Native boundary

`Node` is an owned GPUI render plan. A native renderer realizes its typed tree,
styles, accessibility and listeners in the recorded order. It must interpret
label/icon/example-group nodes using the corresponding missing UI components;
no native drawing or measurement is simulated by this module. `Runtime` requires
actual event propagation, native callback invocation and tooltip construction.
The callback identifiers name live closures owned by a `Callback` lease. Its
required release thunk releases the closure and captures; no copied handle ID
stands in for ownership. `NativeLease` similarly retains focus or native view
resources. `no_op_callback` is only the explicit source-level empty closure used
by component previews and tests.

`ElementId` retains an Arc owner. String and derived IDs use distinct canonical
keys; imported native variants use `native_element_id` with their exact key and
Rust debug spelling. `id()` borrows that actual owner with an explicit lifetime.
The native bridge must preserve original ID equality, not compare display text.

The theme snapshot contains the source colors and color-role resolutions,
appearance, density and UI font size. The small imported Hsla helpers preserve
f32 conversion, clamped alpha multiplication, blending and theme darkening.
Density spacing follows the pinned UI macro, including UI-font scaling of pixel
spacing. These imported implementations were checked against gpui/color.rs,
theme/theme.rs, ui/styles/elevation.rs and ui_macros/dynamic_spacing.rs at the
same source revision. All primary-source style and branching logic stays here.

## Ownership and behavior

Builders move their input button. Callback and element arrays are drained when
rendering; the resulting tree owns them until it is released. Unique callbacks
remain unique. Focus handles clone real Arc owners. Mutable accessibility
callbacks retain one native closure instance, and the native runtime applies
invocations to that instance. Result trees are constructed once from their owned
parts to avoid an upstream ownership-analysis false move on incrementally
assembled recursive aggregates. No compiler patch or ownership exception is used.

The source deliberately selects outline geometry from the original style even
when `selected_style` supplies the colors. Disabled rendering still uses enabled
colors, preserves registered focus with `tab_stop = false`, retains tooltips and
accessibility handlers, and removes pointer-click handlers. Tests cover these
source behaviors rather than changing them.

The seven behavior groups exercise all style families and states, density and
elevation choices, selected/disabled branches, geometry and preview composition,
callback ordering and synthetic right clicks, accessibility/tooltips, and exact
once release of native captures. Ownership fixtures reject reuse after a
consuming builder and escape through the actual `id()` API; a positive fixture
retains a cloned ID owner after the button drops.

Validated with unmodified V 0.5.2 revision
`03b6396996becea6f8a2d9fbce698aa978dcd54c`, using `-ownership -nocache -W
-no-skip-unused -gc none -cc gcc`. The focused batch-four validator passed all
production declarations, seven behavior groups, both intended ownership
rejections, and the positive ownership fixture (`build/buttonlike_validation.json`).
The same seven behavior groups also passed AddressSanitizer with
`-fsanitize=address -fno-omit-frame-pointer` and `ASAN_OPTIONS=detect_leaks=0`.
