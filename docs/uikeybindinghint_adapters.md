# Keybinding hints (rank 936)

This module translates all ten production functions and preserves all 137
production comment tokens from `crates/ui/src/components/keybinding_hint.rs` at
revision `1ee5d079e0c70319134f3579db345be210b808bb`. The original documentation
comments and Rust examples are archived in `source_comments.v`; the constructors,
prefix/suffix/size chains and equivalent V examples are executable in the tests.

`KeybindingHint` owns its keybinding and optional strings. Constructors move the
keybinding and text; each builder consumes the previous hint. `render` consumes
the completed hint and builds an independently owned `RenderedHint`. Its
internal borrow clones the output values and temporarily shares the original
`uikeybinding.KeyBinding` keystrokes. Both the consumed hint and the resized
temporary binding are explicitly destroyed with `drop_owned` after rendering.
Existing `uikeybinding` primitives and `gpuicolor` supply keystroke resolution,
key rendering and exact Hsla blend/alpha operations.

The unmodified V compiler at `d5b0a85` checks the sibling `KeyBinding.render`
receiver as a consumed value, but omits its destruction in generated C. Calling
that method on a temporary therefore retains an extra Arc owner, and destroying
the value after the call is correctly rejected as use after move. This port uses
the local borrowed `render_binding` adapter instead. It retains every sibling
render decision: visibility and missing-binding early returns, disabled and
style-dependent colors, multi-stroke groups, debug selector, current-platform
rendering, Vim behavior and vertical padding. It delegates window resolution and
each keystroke's rendered elements to the existing sibling APIs. The temporary
remains owned by `render_hint` until its explicit destruction; the external
consuming `KeybindingHint.render` contract is unchanged. No unsafe aliasing or
compiler changes are needed.

Light and dark border/background/shadow alphas, italic buffer font, disabled
text color, the small-text fallback, the two-pixel smaller keybinding, badge
padding/margin/border and shadow offset are computed locally. `RenderContext`
supplies the external theme, buffer font, `TextSize::Small` rem value, window rem
size and `rems_from_px` conversion. The conversion has an explicit missing
adapter, so a caller cannot silently use an invented typography scale. The
preview builds all six original cases and resolves the `menu::Confirm` action
through the existing binding module.

The returned plan still needs native painting; `MissingPainter` reports that
unattached operation. Behavior tests verify both appearances, optional size
reset, constructors/builders, preview data, documentation examples and the
borrowed renderer's style, color, platform, Vim, multi-stroke and action-lookup
branches. A Weak observer proves the final shared keystroke owner is released
after both visible and hidden rendering. Ownership fixtures check the consuming
hint builder/render chain with an imported sibling keybinding. Normal and
AddressSanitizer/UndefinedBehaviorSanitizer runs cover all five behavior groups;
the sanitizer gate disables global leak detection, while the Weak regression
explicitly checks the shared owner release.
