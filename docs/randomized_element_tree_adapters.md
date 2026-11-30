# Randomized element tree: adapters and ownership

This Apache-2.0 module translates the production prefix of Zed `crates/gpui/src/randomized_element_tree.rs` at `1ee5d079e0c70319134f3579db345be210b808bb`. The source inventory records 113 production bodies, 9 explicitly test-only helper bodies, 206 comments, 7 macro invocations, 88 closure sites and 20 derive sites. All production benchmark-support behavior is included. The trailing inline Rust tests are excluded; independent V regressions cover the translated behavior.

## Exact seeded randomness

`RngFactory` owns a native callback context. Its `seed(context, seed)` callback must create **`rand::rngs::StdRng::seed_from_u64(seed)`** from the pinned dependency family. `draw(state, request)` must apply the exact requested Rust operation to that same mutable RNG state. The workspace requests rand 0.9 with std/std_rng/os_rng; the pinned Cargo.lock resolves rand **0.9.4**, rand_chacha **0.9.0**, and rand_core **0.9.3**. The rand 0.9.4 checksum is `44c5af06bb1b7d3216d91932aed5265164bf384dc89cd6ba05cf59a35f5f76ea`.

The pinned workspace Cargo.toml Git blob is `5d572c7055493f72e486b48b00ec6aaa4c75cefb`, SHA256 `f43494b8e9cb0e28402b0b641b13913184274ff96845d42ef674a4d2b7f1a484`. Cargo.lock Git blob is `1028f786e2082630b00c0dbc0f3baccb7ef7ec16`, SHA256 `cc92f0f922f30b1f0754f6e66d605f0e4d41f8deb1634c2c5e05b4094894f059`.

| DrawKind | Required Rust operation |
|---|---|
| random_u64 | `rng.random::<u64>()` |
| bool | `rng.random_bool(probability)` |
| usize_exclusive / usize_inclusive | `rng.random_range(low..high)` / `low..=high`, typed `usize` |
| i32_exclusive | Exclusive range with an `i32` sample type |
| u16_inclusive | Inclusive range with a `u16` sample type |
| f32_exclusive | Exclusive `f32` range; convert request endpoints back to their original f32 bits |
| f64_inclusive | Inclusive `f64` range |

The target ABI for Rust usize must match the source workload's 64-bit platform. Array sizes are checked nonnegative V `int` indices, so this port supports workloads representable by V's arrays. Do not generate one random integer and approximate all these distributions: distribution algorithms and RNG word consumption are part of reproducibility. Zero/one probabilities are still submitted to the exact Bernoulli leaf; the adapter decides the source's underlying word consumption.

There is no production replacement PRNG. Missing RNG leaves return explicit errors; the source's infallible entry points panic on missing leaves. The synthetic deterministic stream in `behavior_test.v` is a test adapter only. It proves request order, endpoint types, conditional calls and local decisions; it does not establish cross-language StdRng output parity without a real pinned Rust adapter.

Initial generation preserves node-before-root draws, topology choice order, the label's lack of an initial random draw, and animation draws only for an entity with positive animation density. Bounds sampling preserves topology, count, seed, entity density and handler density order. Empty/reversed density ranges return the start without drawing. `tree_from_snapshot` resets the config/RNG seed to 0 while retaining snapshot render options and future element IDs.

## GPUI leaves

`Host` owns its callback context and provides typed native resource construction and operations. `create` constructs entity, ScrollHandle, ListState or UniformListScrollHandle resources; it must return an owning `Native` lease with one final release callback. ListState creation uses the source's top alignment and 500 px overdraw. Each list/scroll cache update, reset, scroll target, notification and condition is selected locally in V.

`call` performs the specified native leaf: root/entity notification, list reset, list/scroll movement, native layout requests, quad painting or path tessellation/painting. A missing callback returns an explicit error. A path that cannot tessellate must fail rather than report successful paint, matching the source's `expect` boundary.

`child_phase` invokes a borrowed child `RenderPlan`'s native AnyElement layout/prepaint/paint phase under the supplied temporary rem size, restoring the previous rem size afterwards. `RemSizeScope` owns the child plan; all three phases forward the same rem override. The measured-layout leaf must retain a copied `MeasuredLeaf` intrinsic Size and call `measured_leaf_measure` with known dimensions and available-space values. Keyed leaves include their intrinsic size in the native layout-cache key; unkeyed leaves use the ordinary measured-layout route. ID and source-location functions return None, as in Rust.

The native host must execute on the foreground/UI thread and must not reenter a mutable cache operation. This matches the source's RefCell borrowing requirement. The V shared locks are a safe ownership lowering, not permission to call UI services concurrently.

## Concrete rendering and callbacks

`tree_render` and `entity_render` return an owning `RenderPlan`. Every element has a parent index and a concrete `RenderSpec`; the entire source's local styling, layout and wrapper choices are resolved before native construction. The host lowers these specifications to the missing sibling GPUI Div/text/list/entity/canvas primitives. This is a representation of the selected elements and their captured values, not a callback that delegates the source algorithm to another language.

The backend must preserve element order and parent relationships, optional versus explicit layout properties, named IDs, root scope/group, overflow-scroll overriding earlier clipping, keyed-only click registration, action/key contexts, hover/group-hover refinements, shadows, text highlighting, measured-content type, inferred list sizing, 32 px list constraints, deferred popup priority/anchoring and rem scopes. A cached entity specification fixes width/height and flex-shrink 0. Entity captures are retained in `RenderPlan.entities`; native handles are retained in `RenderPlan.natives`. The backend must retain the owning plan for as long as a native element or callback uses a specification.

`uniform_list_rows` generates the supplied range of rows; `list_row` generates one row. Both read copied dimensions/color from the specification. `spinner_opacity` preserves the 800 ms repeating animation's `0.25 + 0.75 * delta`. `styled_highlights` highlights exactly the first UTF-8 character's byte range, including Ω, with the source underline and strikethrough. The source action, click and interactive-hover callbacks are deliberately empty and remain so. `canvas_paths` builds the six fill/stroke path descriptions, including origins, control/end points and closure; the canvas remains present when paths are disabled.

Ordinary element, interactive-text and uniform-list IDs use `node_id | (generation << 32)`. The spinner ID remains the unchanged node ID. Removing a subtree purges only ordinary scroll handles; list and uniform-list caches remain, exactly as upstream. List version mutations differ between ordinary and uniform lists, and color-only mutations do not reset either list.

## Ownership contracts

`Native` clones share a real Arc owner; numeric IDs do not own resources. `seed_rng` and `host_create` always wrap returned native leases with the corresponding factory/Host parent owner. Final destruction releases the resource while that callback context remains alive, then releases the parent. This holds even when callers drop a factory/tree before its RNG or rendered plan.

The tree owns shared snapshot/cache state and an entity registry. The registry strongly owns entities. Each entity owns snapshot/cache state and Host, with only a Weak link back to the registry. Retained entity rendering after tree destruction upgrades the weak registry if possible and otherwise expands descendants as ordinary elements. There is no strong reference cycle. Custom destructors explicitly clear owning shared maps and descendants. Borrowed getters return owned snapshots/retained entity aggregates; mutable node helpers return checked arena indices rather than unenforced escaping references.

`TreeBounds` builders consume their input. Snapshot, plan, RNG, native and entity values participate in actual V ownership inference. The checker fixtures verify consumed values and live whole-owner borrows at exact source spans. No compiler patch, unsafe lifetime bypass or disabled diagnostic is used.

## Derived behavior

Debug functions compose source type/variant names, field ordering, options, tuples, enum payloads and recursive child structure locally. `DebugFormat` is an owning primitive numeric-format adapter: its two leaves must use Rust `std::fmt::Debug` for f32/f64, including signed zero, infinities, NaN and exponent formatting. Test numeric callbacks cover the explicit fixture values; production never substitutes V's formatting. HashMap debug entry order is unspecified by Rust; this port uses sorted stable IDs while preserving the entry contents. The empty production work-counter struct formats as its type name, as the zero-field Rust debug builder does.

Hsla uses source `total_cmp` equality. `color_equal` compares f32 bit patterns, including signed zero and NaN payloads, and every enclosing derived equality calls this comparison. Flattened measured-content/mutation variants compare only their active fields. Snapshot equality and debug output follow logical children and ignore arena storage order. Action metadata retains `randomized_element_tree`, no_json and no_register; it does not register a namespace.

## Performance and integration scope

The live-node arena, cloned snapshots and explicit getter copies replace Rust borrowed recursive vectors. Lookup is linear in live nodes, snapshot mutations copy owned state, and Arc/shared-lock operations add synchronization work. These changes preserve source decisions and seeded request order but materially change benchmark overhead; this port is not a performance-equivalent benchmark implementation. Explicit traversal stacks avoid depth-proportional V call stacks in rendering and topology/debug walking.

Native GPUI font/layout/rasterization, window integration and a real pinned StdRng bridge remain adapter integrations. The headless regression fixture does not claim a running Zed UI or a full rendered-scene differential against Rust. Native resource lifetimes and local render/mutation decisions are tested independently.
