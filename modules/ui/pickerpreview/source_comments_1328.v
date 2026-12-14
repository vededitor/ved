module pickerpreview

// Source-comment reference for rank 1328.
// Upstream: crates/picker/src/preview.rs
// Revision: 1ee5d079e0c70319134f3579db345be210b808bb
// Original prose retained as V comments for review. Rust examples, if present,
// are references, not executable V; implementation adaptations are in the port.

// L9: The editor-agnostic interface a [`Picker`](crate::Picker) uses to drive its
// L10: preview.
// L14: Called after a resize to let the preview do resizing logic like scrolling.
// L16: Empty the preview and show a placeholder message.
// L20: The preview window of a [`Picker`](crate::Picker).
// L59: Identifies what a preview should show.
// L61: The buffer is identified by its absolute path; the preview opens it.
// L62:
// L63: Used by pickers (like the file finder) that only know the path of the
// L64: match.
// L66: The buffer is provided directly.
// L67:
// L68: Used by pickers (like the text picker) that already hold the matched
// L69: buffer.
// L71: The buffer is identified by a project symbol; the preview opens it and
// L72: highlights the symbol's range.
// L73:
// L74: Used by pickers (like the project symbols picker) that only know the
// L75: matched symbol. The highlight is derived from the symbol once its buffer
// L76: loads, so callers don't supply a [`MatchLocation`].
// L78: No buffer to show; display this message centered in the preview instead.
// L79:
// L80: Used by pickers that have a selection without a previewable buffer (like
// L81: the file finder's "create new file" entry). Built as a [`HighlightedText`]
// L82: so callers can emphasize parts of the message (e.g. a file path).
// L87: The location of the match (for highlighting)
// L89: The location of the match as an offset (for scrolling)
// L93: An update for the [`Preview`] window of a [`Picker`](crate::Picker).
// L95: Where to source the buffer to preview.
// L97: The location to highlight and scroll to, if any.
// L102: Preview the buffer at `abs_path` without highlighting anything.
// L110: Show `message` centered in the preview instead of a buffer.
// L111:
// L112: The message is a [`HighlightedText`], so parts of it (e.g. a file path)
// L113: can be emphasized.
// L121: Preview `buffer`, highlighting and scrolling to `highlight`.
// L129: Preview the buffer for `symbol`, highlighting and scrolling to its range.
// L130:
// L131: The buffer is opened and the highlight derived by the preview once the
// L132: buffer loads.
