# GPUI Taffy layout translation

Primary source: `crates/gpui/src/taffy.rs`, rank 242, pinned Zed revision
`1ee5d079e0c70319134f3579db345be210b808bb`. The primary map covers all 51
production functions/declarations and all 169 production comment tokens.

`TaffyLayoutEngine` owns its topology, per-frame node scopes, detached-node
pool, cached styles, measurement contexts and absolute bounds. Borrowed style
and child inputs remain borrowed. `to_taffy_slice` exposes an explicit
`'a`-bound borrowed view. Measurement keys are owning interfaces, including
native `Drop` values or shared owners supplied by integrations; specialization
numbers identify concrete `(K, F)` types and never stand in for resources.
Owned callback/key contexts move into nodes, release replaced keys immediately,
and release evicted callbacks when they become unrequested.

The imported third-party Taffy solver is represented by `LayoutSolver.solve`.
Its default placeholder returns an explicit integration error. A real adapter
must compute flex/grid/block layouts, update `Tree.nodes[id].layout`, and invoke
the translated `measure_node` bridge for each probe/final layout request.
The bridge preserves logical/device-unit conversions and the final-layout bit.
Tests install a deterministic leaf solver only for this imported dependency.
No fallback pretends to be a complete Taffy implementation.

GPUI geometry/style enums are typed local boundary values. They include every
field read by `layout_style!`; scalar geometry conversions are materialized for
the layout instantiations. Generic Rust measure keys are type-erased behind the
`MeasureKey` marker interface. Native adapters assign one stable specialization
ID per concrete key/callback combination and provide the Rust-equivalent reuse
function. Stack-safe recursion is supplied by the host runtime when required.

Source-local cache and frame behavior, style restoration after root stretching,
tree reparenting, stale-root detachment, inherited absolute origins, pixel-edge
closure, border snapping, grid repeats, measurement rounding and cache
invalidation execute in V. The source comments remain verbatim in
`source_comments.v`, indexed by their original line numbers in the map.

Current unmodified V lowers extraction of an interface field from a
heap-promoted mutable aggregate with a second cleanup of that field. Measure
replacement therefore transfers the entire new context after calling reuse,
which preserves the source operation while making ownership unambiguous.
Exact destructor counters cover replacement, specialization changes and
eviction. Tests and negative fixtures run with ownership checking enabled.
