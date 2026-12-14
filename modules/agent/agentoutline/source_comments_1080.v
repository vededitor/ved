module agentoutline

// Source comments: crates/agent/src/outline.rs @ 1ee5d079e0c70319134f3579db345be210b808bb
// L8: For files over this size, instead of reading them (or including them in context),
// L9: we automatically provide the file's symbol outline instead, with line numbers.
// L12: Result of getting buffer content, which can be either full content or an outline.
// L14: The actual content (either full text, a symbol outline, or a
// L15: truncated fallback — see `is_synthetic`).
// L17: `true` when `text` is not the file's full content — either a symbol
// L18: outline or the truncated first-1KB fallback used when no outline is
// L19: available. Callers that prefix line numbers to file content must
// L20: skip prefixing in this case, because line numbers in `text` would
// L21: not correspond to the file's real line numbers.
// L25: Returns either the full content of a buffer or its outline, depending on size.
// L26: For files larger than AUTO_OUTLINE_SIZE, returns an outline with a header.
// L27: For smaller files, returns the full content.
// L36: For large files, use outline instead of full content
// L37: Wait until the buffer has been fully parsed, so we can read its outline
// L52: If no outline exists, fall back to first 1KB so the agent has some context.
// L53: This is reported as `is_synthetic: true` because the returned text is not
// L54: the file's full content — it has a synthetic header and is truncated — so
// L55: callers must not attach real-file line numbers to it.
// L86: File is small enough, return full content
// L117: Calculate pagination information
// L126: Add pagination information
// L148: Indent based on depth ("" for level 0, "  " for level 1, etc.)
// L154: Add position information - convert to 1-based line numbers for display
// L201: Should contain some of the actual file content
// L207: Should be marked synthetic: the returned text is not the file's full
// L208: content (it's a truncated first-1KB fallback with a synthetic header), so
// L209: callers must treat it the same as the symbol-outline case and not attach
// L210: real-file line numbers to it.
// L216: Should be reasonably sized (much smaller than original)
// L223: Should be significantly smaller than the original content
