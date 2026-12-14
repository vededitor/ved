# Choice cards (rank 838)

Translates all production constructors, consuming builders, rendering, radio canvas painting, component metadata and twelve preview examples from `crates/ui/src/components/choice_card.rs` at the pinned Zed revision. Original production comments remain beside their translated logic.

The output preserves radio/checkbox roles, aria label/description/toggle values, conditional tab focus and pointer cursor, compound checkbox IDs, selected/hover/error/focus colors, text styles and layout order. The indicator renderer uses a fixed flex-none centered checkbox-sized slot, a flex-none `size_3` circle and a full-size canvas, with the translated `Indicator.paint` callback. The minimum height is 28/16 rem, following the pinned UI unit helper; it is not divided by the current window font size. Native theme colors cross this boundary as RGBA, using the same opacity and blend equations that GPUI Hsla delegates to.

`ChoiceCard` and `CardView` are owned values. Builders and render consume the card. A click callback owns its captured allocation through `sync.arc`; borrowed dispatch can call it repeatedly, and the last owner releases its native capture. A concrete lifetime-checked borrow API is provided on `ClickHandler`. The render helper clones through a borrow before the consuming input drops, avoiding partial-field cleanup hazards without weakening ownership.

GPUI layout, theme conversion, canvas/window operations and native rendering are typed boundaries. `MissingRenderer` and `MissingCanvas.paint_quad` return explicit unavailable errors. The local UI decisions and radio geometry run without GPUI; native integration remains an adapter task.

Behavior tests cover accessibility/styles, compound IDs, exact color decisions, concentric integer-device-pixel inset rounding at four scale factors, repeated callback dispatch and final release, all preview cases, and unavailable rendering. Public fixtures verify a consuming builder and reject a borrow escaping its owned callback. Validation is recorded separately by the batch gate.
