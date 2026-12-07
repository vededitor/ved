// SPDX-License-Identifier: GPL-3.0-or-later
module multibufferanchor

/// A multibuffer anchor derived from an anchor into a specific excerpted buffer.

/// A stable reference to a position within a [`MultiBuffer`](super::MultiBuffer).

///

/// Unlike simple offsets, anchors remain valid as the text is edited, automatically

/// adjusting to reflect insertions and deletions around them.

/// An anchor that always resolves to the start of the multibuffer.

/// An anchor that's attached to a specific excerpted buffer.

/// An anchor that always resolves to the end of the multibuffer.

// buffer no longer exists at its original path key in the multibuffer

// we have excerpts for the buffer at the expected path key

// no excerpts and it's a min or max anchor

// in the case that you removed the buffer containing self,

// and added the buffer containing other with the same path key

// (ordering is arbitrary but consistent)

// two anchors into the same buffer at the same path

// buffer no longer exists at the original path (which may have been reused for a different buffer),

// so no way to compare the anchors

// two anchors into the same buffer at the same path that still exists at that path in the multibuffer

// Early check to avoid invalid comparisons when seeking

/// The buffer this anchor is attached to, unless it's `Min` or `Max`.

/// Note: anchor_to_buffer_anchor is probably what you want

/// Returns the text anchor for this anchor.

/// Panics if the anchor is from a different buffer.
