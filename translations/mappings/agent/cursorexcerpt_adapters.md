# Cursor excerpt translation boundaries

`cursorexcerpt` translates all ten production functions in the pinned source.
The owned `Snapshot` stores UTF-8 bytes, exact line byte offsets and syntax nodes.
The `language::BufferSnapshot`/tree-sitter boundary is represented by
`new_snapshot(text, nodes)`: the caller supplies byte spans and parent indexes
from its parser, ordered with the desired innermost equal-span node first.
The translation performs ancestry traversal, deduplication, clipping, budgeting,
and linewise/syntactic expansion itself. An empty node array means no syntax
information and activates the source's linewise fallback.

This adapter models one continuous immutable buffer. It does not launch a parser
or query a live editor. Valid UTF-8 offsets, row indexes, tree containment and
acyclic parent indexes are the same preconditions supplied by the Rust snapshot.
Text and node arrays move into the snapshot. Algorithms borrow `&Snapshot`;
`text_copy()` returns an independent owned string; no raw string view escapes the snapshot. Direct snapshot borrows reject moving the owner while the borrow remains in use. Returned excerpts/ranges own their result storage. Original production comments are retained in
`source_comments.v`, with phase comments alongside the translated logic.
