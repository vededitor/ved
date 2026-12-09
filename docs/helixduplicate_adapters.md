# Helix selection duplication

Rank 960's directional methods, repeated duplication, candidate search and offset conversion are implemented. The candidate search preserves UTF-16 start/end columns, display-row stepping, short-line skipping, clipping tests and left/right biases. Above duplication reverses original selection order; tail/head ordering is retained for reversed selections.

`DisplaySnapshot` is an explicit `Owned` wrapper over the `DisplayMapHost` typed boundary for existing display/buffer functions, including soft wraps, folds, inlays, UTF-16 conversions, clipping and stable offsets. `SelectionEditor` supplies a snapshot, owned original selection vector and the UI2 editor transaction that consumes the resulting offset ranges. `MissingEditor` explicitly reports unavailable services. The local algorithm does not replace display mapping with byte-column heuristics.

Numeric point/range values are copyable, snapshot owners are borrowed during searching, and generated vectors transfer to the editor. Tests provide an immutable Unicode-aware fixture and exercise short-line skips, UTF-16 mapping, clipping, limits, counts and reversed/above addition order. Native display-map integration and editor selection coalescing remain external operations.

The current unmodified V compiler accepted by-value reuse of a bare interface in an initial ownership probe. The exported API therefore uses an explicit `Owned` snapshot wrapper; the negative fixture checks the wrapper consumed by transfer, and the positive fixture checks borrowed searching. This is a representation choice, not a compiler modification.
