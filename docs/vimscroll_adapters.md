# Vim scrolling translation boundaries

All three production functions and ten registered actions are translated.
`ScrollService` is the typed boundary to hover scrolling, screen scrolling and
the sibling visual-block-motion routine. Unconnected screen/block operations
return explicit errors. A host installs the action list returned by `register`.
`Editor` owns a display snapshot's line lengths, optional valid column boundaries,
selection state and viewport measurements. A native host must refresh these
measurements with its display map; optional valid columns preserve left-biased
clipping for Unicode/tab display positions.

Source-local logic covers counts, forced motions, temporary-normal exit,
full-page anchor-line adjustment, cursor visibility, vertical margins, preserved
cursor position when scrolling reaches an edge, page-up placement, horizontal
goals, visual/nonvisual selection collapse and no-scroll/history effects.
Visual block geometry remains a sibling service and receives the computed
cursor transformations. Native selection events and action registration are
represented by explicit state/effect counters.

Editor arrays are owned. The Vim and service arguments are mutable borrows;
selected results move into the editor or visual-block callback. All original
production comments are preserved in `source_comments.v`.
