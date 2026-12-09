# Semantic UI colors (rank 945)

All 25 Rust color variants retain their exact theme-field mapping. The V `Color`
contains only scalar payloads and remains copyable. Palette access borrows the
owned theme data; previews return an owned hierarchy with all twelve original
examples, their labels, ordering, gap, descriptions and semantic colors.

`Palette` is the typed `ActiveTheme` boundary. Native integration supplies the
actual color values and the `player_color` callback implementing the sibling
`PlayerColors.color_for_participant` policy. The default callback cycles the
provided color list and yields an empty HSLA for an empty list; callers requiring
the application's exact player fallback must provide that sibling operation.

`Preview` and its nested groups are the GPUI/component rendering boundary. A
renderer may consume the data; this source's semantic choice and preview tree
construction execute locally. `variant_docs` contains the source's exact
per-variant documentation generated from its comments. No external UI is opened.
