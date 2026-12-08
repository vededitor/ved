# GPUI text-input example (#469)

The port preserves cursor/selection movement, grapheme navigation, reversed selections, boundary bells, mouse drag/shift selection, clipboard operations, line-break normalization, UTF-8/UTF-16 conversion, IME marking and replacement, stale layout detection, hit testing, selection geometry, prepaint/paint transfer, recent keystrokes, reset, application bindings, and native/web startup decisions.

`InputHost` is the explicit GPUI window/clipboard/notification boundary. A native host forwards counters/actions to its window and updates clipboard content. Rendering returns owned specifications. `ShapeLine` is an injectable native text-shaper contract; the bundled monospace implementation is a placeholder for GPUI's font shaping and preserves byte-index/x-position geometry. Extended grapheme segmentation delegates to the upstream V builtin (`string.graphemes`); text input itself remains UTF-8 with UTF-16 protocol offsets.

The host owns editor entities and routes callbacks through short-lived mutable borrows. Input strings, composition state, layouts, and prepaint resources have one owner. Paint consumes the prepaint value and transfers its shaped line to the input, so painting the same resource twice is rejected by ownership checking. All original source production comments are retained in `source_comments.v`.
