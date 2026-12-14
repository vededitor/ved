# Helix text-object boundaries (#472)

All production boundary scans, shared nesting algorithms, immediate word,
subword and delimiter boundaries, fuzzy sentence and paragraph boundaries,
inner/outer expansion and nearest-pair selection are translated. A scalar
`BoundaryObject` tag represents the Rust immediate and fuzzy enums and shares
the original BoundedObject algorithms. Fuzzy search preserves the first
identifier in each direction and compares the resulting reachable boundaries.

`Snapshot` owns immutable UTF-8 text and its character index. Scans borrow it;
`contents` exposes a named lifetime borrow. The language classifier is resolved
once per scan through `classifier_at`. The default classifier uses Unicode
properties, with a language-specific callback available to the host.
`surrounding_pair` is the typed language-query dependency. Its default returns
none rather than claiming an enclosing pair without syntax information.
Forward and backward pair scans are implemented in this module.

The external editor's display-map adapter converts folded/excerpt display
coordinates into UTF-8 byte offsets on entry and converts returned offsets to
display points. The module performs left/right UTF-8 clipping at its boundary.
It does not substitute byte counts for characters during scans.
