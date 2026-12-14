# Avatar components

Translates rank 900, `crates/ui/src/components/avatar.rs`, at Zed revision `1ee5d079e0c70319134f3579db345be210b808bb`. All 16 production functions and 41 comment tokens are mapped, with original comments preserved in `source_comments.v`.

## Behavior and integration

The avatar preserves default/custom pixel-or-rem sizing, border-expanded container size, grayscale, rounded image, disabled-color background, the centered person fallback, indicator wrapping, both audio states, both availability states, integer indicator rounding, border offsets, repeated tooltip building, all seven preview examples, and their descriptions. Local indicator builders remain deferred until the containing avatar is rendered, so they read that render's theme. Audio indicator offsets retain the fixed `rems_from_px` base of 16, while icon width uses the current window rem size; the source's asymmetric width/padding choices are unchanged.

`Node` and `ImageSource` are owned GPUI/image descriptors. URI sources carry the complete owned source text; opaque native image/element sources retain actual `Arc[NativeLease]` owners with mandatory release callbacks. A native `Renderer` must load/draw the image, use the supplied fallback on image failure, and apply style and icon fields. `MissingRenderer` fails explicitly. Image decoding and native drawing remain external modules. Existing `uiicon` supplies exact icon rem sizes and `gpuicolor` supplies the shared scalar color type.

Tooltip builders own captured payloads and move into the rendered indicator. Each invocation borrows that payload and receives a fresh mutable `TooltipContext`; returned views own their text/native leases. The context is an explicit native-window/application adapter and is never retained by the callback descriptor. Native integration can supply an opaque retained resource through the provided lease type.

## Ownership and validation

Builders consume their owners; render transfers images, indicators, and callback payloads. Behavior tests cover size and border arithmetic, fallback appearance, repeated tooltip calls, exact offsets, late theme lookup, positive-half rounding, native-owner retention/release, and all preview cases. Imported fixtures exercise valid consumption and reject reuse of a moved image source. The batch validator records the exact unmodified compiler and normal/sanitized gate evidence.
