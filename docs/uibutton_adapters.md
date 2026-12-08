# Labelled button translation

`uibutton` preserves the complete rank-549 button builder, selected and disabled
label/icon precedence, loading animation, keyboard shortcut placement and wrapping,
accessibility defaults and overrides, width/size behavior, and all preview groups.
The original production commentary is retained in `source_comments.v`.

Consuming builders move `Button`; `id` is a named lifetime borrow. The existing
`buttonlike` module owns native callback registrations and focus leases. Focus
handles retain actual `sync.arc` owners until the rendered node is dropped.

`RenderedButton` carries the native base node and all content/layout metadata to a
typed GPUI renderer boundary. `KeyBinding` supplies the upstream keybinding
service's displayed text and optional accessibility shortcut. A native host must
render the content, honor the keybinding visibility flag, use the supplied gaps, clipping/wrapping flags and minimum
row heights, and apply the spinner's two-second rotation. `MissingRenderer`
reports unavailability rather than silently claiming a native draw occurred.
