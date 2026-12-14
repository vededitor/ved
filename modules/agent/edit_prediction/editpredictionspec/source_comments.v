module editpredictionspec

// Production comments from the pinned Rust source, preserved verbatim.

/// Metadata for examples sourced from production telemetry (rejected predictions).

/// Generate a sanitized filename for this example.

/// Format this example spec as markdown.

/// Parse an example spec from markdown.

/// Returns the excerpt of text around the cursor, and the offset of the cursor within that

/// excerpt.

///

/// The cursor's position is marked with a special comment that appears

/// below the cursor line, which contains the string `[CURSOR_POSITION]`,

/// preceded by an arrow marking the cursor's column. The arrow can be

/// either:

/// - `^` - The cursor column is at the position of the `^` character (pointing up to the cursor)

/// - `<` - The cursor column is at the first non-whitespace character on that line.

// Check for inline cursor marker first

// The cursor is on the line above the marker line.

/// Sets the cursor position excerpt from a plain excerpt and cursor byte offset.

///

/// The `line_comment_prefix` is used to format the marker line as a comment.

/// If the cursor column is less than the comment prefix length, the `<` format is used.

/// Otherwise, the `^` format is used.

/// Returns all of the possible expected patches for this example, each with an optional

/// cursor offset.

///

/// The cursor offset is an offset within the new text (after applying the patch), relative

/// to the start of the hunk.

///

/// In the serialized representation of this example, the cursor position is represented

/// using an inline `<|user_cursor|>` marker in an added diff line.
