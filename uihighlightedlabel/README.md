# HighlightedLabel ownership port

All 30 production functions and 11 production comments from rank 857 are
translated. Constructors consume owned text and byte-offset arrays; builders
consume the label; `text()` and `highlight_indices()` use explicit apostrophe
lifetimes to borrow its `sync.arc`-owned text/indices storage. The actual Arc
destructor makes escaping these views a compile-time error on the current V
compiler. Rendering consumes the label and creates owned text/base-style data
and a copy of the window's complete text style, so the result outlives inputs.

UTF-8 indices are checked at construction. Invalid indices panic in debug
builds, and are reported and cleared in ordinary builds. Range construction
enforces the Rust API's valid-range precondition. Highlight grouping keeps
input order and duplicates, merging only adjacent byte offsets. Single-line
formatting replaces C0 controls and DEL and remaps offsets, including duplicate,
unsorted, multibyte, and end-of-string offsets.

The existing `uilabel` module supplies the typed LabelLike base-style boundary.
`gpuistyle.TextStyle` and `gpuistyle.HighlightStyle` preserve their complete
records, including font features/fallbacks, background, decorations, whitespace,
overflow, alignment and line clamp. Only the source-requested color is changed.
Native text rendering consumes `RenderedLabel`, which retains ordered style
operations, inherited text style, exact highlight byte ranges, and accent color.
The complete nine-example component preview is represented as typed groups.

Tests cover Unicode ranges, invalid boundaries, lifetime-preserving reads,
control-character offset changes, builder ordering, flex overrides, inherited
style retention, and rendering after input scopes exit. Imported negative
fixtures cover reuse after a builder consumes the label and escaping a borrowed
text reference; the positive fixture exercises remapping and ownership transfer.
