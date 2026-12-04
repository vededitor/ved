# GPUI shaped line translation

Source: `crates/gpui/src/text_system/line.rs` at `1ee5d079e0c70319134f3579db345be210b808bb`.

All 19 production functions translated, with closures lowered into explicit state/handler functions. Source comments are preserved in context and inventoried in JSON.

## Ownership

Layouts and SharedString storage use real `sync.arc.Arc` owners. Cloning retains those shared allocations. Splits allocate independent layouts and text where Rust does, preserving whole-text shared ownership at endpoint splits. The cursor explicitly borrows its original shaped line with a named lifetime and owns a remainder only for visually reordered glyphs. `with_len` consumes the line. Paint functions borrow content and mutate a caller-owned backend.

## Validation

Latest unmodified upstream V `0.5.2 94e0969`, source `94e0969dbedad6922644123ceaf18ee55919e719`, built with `scripts/update_v.sh`.

- Full module: `V_COMPILER -ownership -W -gc none -no-skip-unused -shared -o build/textline.so textline` passed.
- Seven behavior tests compiled and ran with `-ownership -W -gc none`: UTF-8/glyph/decorations split, linear cursor and repeated boundaries, visual-order fallback, default/custom underline geometry and ranges, glyph-error layer cleanup, background skip, wrapped geometry, zero-advance glyph underline, alignment, shared text lifetime and consuming length override.

Native rendering and font bounding boxes are explicit injected external services. Tests use a recording backend and deterministic bounding boxes, so no graphical runtime is required. The focused line-layout split/x-position and underline-offset adapters reproduce upstream helpers rather than stubbing source-local logic.
