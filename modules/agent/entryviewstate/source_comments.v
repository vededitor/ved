// SPDX-License-Identifier: GPL-3.0-or-later
module entryviewstate

// Original source line 28
/// Top padding, in rems, inside agent terminals. The tool card adds it to the

// Original source line 29
/// scrollable terminal's height so the number of visible rows doesn't change.

// Original source line 32
/// Maps an entry index through the removal of `removed` (a contiguous range of

// Original source line 33
/// entries), returning `None` if the index referred to a removed entry.

// Original source line 44
/// How much of a tool call's content to materialize while syncing an entry.

// Original source line 47
/// Live updates: materialize visible content and run terminal lifecycle.

// Original source line 49
/// Thread restore: skip content that is not visible.

// Original source line 51
/// First view after expansion: materialize without re-running terminal

// Original source line 52
/// lifecycle, which would collapse the card again.

// Original source line 68
/// Subagent cards shown for an ACP parent's outgoing session messages.

// Original source line 272
/// Like [`Self::sync_entry`], but skips the views of tool calls that are not

// Original source line 273
/// visible. Used when restoring a thread's history.

// Original source line 284
/// Materializes a tool call's diff and terminal views without running the

// Original source line 285
/// terminal lifecycle, which would collapse an expanded card again.

// Original source line 330
// Read-only messages cannot hold drafts, so focus must not

// Original source line 331
// block new content, nor should unchanged content reset their selection.

// Original source line 855
// GPUI can't clip children to rounded corners, so the terminal has to

// Original source line 856
// round its own background to avoid painting over the corners of the

// Original source line 857
// tool card it sits in.

// Original source line 858
// This matches the `rounded_md`/`rounded_b_md` on that card, which GPUI

// Original source line 859
// doesn't expose as a value, so if the card's corner radii ever change,

// Original source line 860
// this also needs to be updated.
