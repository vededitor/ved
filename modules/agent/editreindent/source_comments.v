// SPDX-License-Identifier: GPL-3.0-or-later
// Original production comments retained from crates/agent/src/tools/edit_session/reindent.rs.
module editreindent

/// Computes the indent delta for the lines after the first, given per-line

/// `(buffer, query)` indents for those lines.

///

/// When the remaining lines agree on a consistent delta, that delta is

/// returned even if it differs from `first_line_delta`. This handles queries

/// where only the first line's indentation was stripped. When the remaining

/// lines are inconsistent (or all blank), falls back to `first_line_delta`,

/// preserving the uniform re-indentation behavior.

/// Synchronous re-indentation adapter. Buffers incomplete lines and applies

/// an `IndentDelta` to each line's leading whitespace before emitting it.

///

/// Models sometimes omit the leading indentation only on the first line of

/// `old_text`/`new_text` (e.g. when copying from mid-line context), so the

/// first line and the remaining lines can require different deltas.

/// Feed a chunk of text and return the re-indented portion that is

/// ready to emit. Incomplete trailing lines are buffered internally.

/// Flush any remaining buffered content (call when the stream is done).

// We found a non-whitespace character, adjust indentation

// based on the delta.

// We're still in leading whitespace and this line is incomplete.

// Stop processing until we receive more input.

// This line is entirely whitespace. Push it without indentation.
