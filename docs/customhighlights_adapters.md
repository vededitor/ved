# Custom highlight chunks translation

Pinned source: `crates/editor/src/display_map/custom_highlights.rs` at
`1ee5d079e0c70319134f3579db345be210b808bb` (rank 741).

All six production functions are translated. The port retains the binary
search bounds, anchor endpoint collection and sorting, end-before-start tie
order, ordered active highlight map, replacement of duplicate tags, semantic
precedence suppression, chunk splitting, 128-bit bitmap masking/shifts, and seek
reset. The source production section contains no comment tokens.

## Dependency adapters

`MultiBufferSnapshot` is an owning adapter containing the host's immutable,
ordered chunk descriptors and buffer spans. The native multi-buffer service
must supply valid UTF-8 chunks of at most 128 bytes, resolved anchor byte offsets,
intersecting buffer IDs, and source metadata. Anchors are resolved against this
exact immutable snapshot before construction. The native language service must
supply chunk styles/metadata for the requested `LanguageAwareStyling`; this
adapter forwards and retains those flags, and does not claim to run a parser.
The prepared chunks cover the requested range contiguously. Buffer/style IDs
retain their source identity; values are not silently fabricated.

`HighlightStyle` is an immutable interned style handle. `StyleHost.highlight`
is the explicit typed placeholder for GPUI's style-composition operation. The
host owns the style registry and must keep IDs valid while iterators/chunks are
used. The default adapter fails explicitly if composition is requested; a
single style needs no composition callback. The focused tests supply a
composition function that records precedence order. Actual native style
blending remains an external GPUI service.

`CustomHighlightsChunks['a]` carries a direct lifetime-bound snapshot loan.
The snapshot adapter owns immutable chunk storage through `sync.arc.Arc`;
each iterator and returned `SharedTextRange` retains the same allocation.
The optional text/semantic maps are immutable snapshots cloned into iterator
ownership for later seeks. Byte/anchor ranges implement `Owned, IClone`,
preserving Rust Range's Clone-but-not-Copy behavior. Public chunks own a
retained text range; `len()` and `at()` read it without copying, while
`copy_value()` explicitly returns owned text. This matches the existing
`languagebuffer.SharedTextRange` adapter pattern.

V revision `d2e47e499b4ebf28bb09d06db79230c9e8dd38ac` correctly rejects an
escaping local snapshot and moved iterators/chunks, but does not reject
moving a snapshot that has a live returned iterator. Retaining shared storage
makes that accepted move safe: even dropping the moved original cannot free
bytes still used by an iterator or chunk. The dedicated imported positive
control executes exactly this case under sanitizers. No compiler patch or
unchecked borrowed pointer is used for byte access. Lifetime declarations
retain the source borrowing contract where the compiler currently enforces it.

Behavior coverage includes overlapping tags, ordered compositions, semantic
precedence, touching and empty ranges, seek reset, buffer scoping, Unicode byte
bitmaps, 64/128-bit boundaries, and metadata preservation. Imported fixtures
cover moved iterators/chunks, escaping a local snapshot, retained storage
after an accepted snapshot move, and chunks safely outliving source handles.
