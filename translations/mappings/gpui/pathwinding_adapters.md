# Path winding (#462)

The full production CPU binner is translated from the pinned GPUI source: scaling,
cell-size cost model, span counting, sorted curve lists, winding backdrops,
horizontal/vertical tile merging, trimming, quadratic roots and clipping.
Scalar geometry records mirror the sibling GPUI data contract. Uploading tiles
to a native renderer remains the renderer adapter's responsibility.

Rust `Vec` storage becomes uniquely owned V arrays. Read-only tile/curve views
carry explicit `'a` lifetimes. The listed-curve iterator borrows both input arrays;
it returns borrowed scalar geometry records. Mutation uses exclusive `mut`
parameters. `Binner` provides reusable caller-owned scratch storage; the free
`bin` function uses a local workspace instead of a thread-local global cache.
This changes cache reuse, not binning results or thread safety.

Behavior checks cover nine-tile rectangles, huge-path clipping, overflow,
quadratic roots, half-open endpoints, parity, deterministic ordering, invalid
iterator ranges and workspace reuse. Ownership fixtures reject use after moving
a PathTiles owner, with an imported borrowing/consumption positive control.
