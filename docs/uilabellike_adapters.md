# uilabellike translation adapters

## Source and scope

`crates/ui/src/components/label/label_like.rs` at `1ee5d079e0c70319134f3579db345be210b808bb` (rank 864). All production functions and comments are mapped in the adjacent translation JSON. Inline Rust tests are replaced by focused V behavior tests.

## External integration

Consuming label builders preserve size, font, color/alpha, decoration, ordered truncation, line-clamp, margin and preview behavior. GPUI Div/AnyElement and theme access are typed StyleRefinement, LabelView and Theme adapters. A host renderer must attach the descriptor to a native UI. The margin-style macro is exposed as one four-sided margin method rather than generating synonymous convenience methods. Child elements are owned text payloads; callers can replace this leaf adapter when native AnyElement is available.

Label alpha follows the source's `fade_out(1.0 - alpha)`: subtract using `f32`, clamp the fade factor to `[0, 1]`, subtract from one, and multiply the existing theme alpha. Underline opacity likewise multiplies the muted theme color's existing alpha. This preserves out-of-range input handling, floating-point rounding, and NaN propagation.

## Ownership

A builder is an explicit Owned value. Builder methods consume self; render transfers the base style and children. Theme is borrowed and retained text is cloned. style() returns a borrow of mutable caller-owned storage.

## Validation

Unmodified V 0.5.3 `cd4d5e103842111e1f0c6f21e4f653c71c4e7b2d`: production shared build with `-ownership -gc none -no-skip-unused -W`; three behavior groups compiled directly from `behavior_test.v` with ownership and ran successfully; imported positive fixture ran successfully; moved-owner fixture was rejected as expected. These checks validate the module and adapter behavior, not a native desktop attachment.
