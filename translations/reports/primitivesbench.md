# GPUI primitives benchmarks

This port translates rank 737, `crates/gpui_platform/benches/primitives.rs`, from Zed revision `1ee5d079e0c70319134f3579db345be210b808bb`. It preserves the fixture construction, paint commands, scene insertion, and benchmark orchestration in the source file. The translation map inventories all 14 functions and 19 source comments.

## Fixture and paint behavior

Cases retain the three primitive counts, their seed order, six fixed patterns, and display names. Random fixtures use the same sequence of draws: log-uniform width and height, x and y position, hue, primitive kind, and a text length only for text. The kind thresholds and fallback to a quad when triangle construction fails are preserved. Paths are prepared and binned before timing. Window painting receives a cloned path; scene insertion receives a cloned prepared path.

The fixed patterns preserve their grid spacing, stripes, full overlap, progressively inset rectangles, two clusters, and a full overlay every 64 items. Paint commands retain shadow offsets/radii, underline styling, text-run defaults, and text font-size clamping from 8 through 32 pixels. Scene construction keeps the independent text glyph size rule, which has a maximum of 32 without the paint path's minimum of 8. It emits one sprite per text byte, matching the source's string length loop. The placeholder atlas tile rotates across three textures. Painting and scene generation retain the source order.

## Ownership and native boundary

Rust `Rc<[Rectangle]>` is translated to `sync.arc.Arc[RectangleSet]`. Rendering clones the owner into a `CanvasPlan`, so dropping the original view does not invalidate later paint callbacks. Text also shares its owning string through an Arc. Paths and prepared paths use deep value clones. Each shaped line is an owned return value with an explicit scoped release after painting, including an error return. Native error logging preserves the source message.

The external random generator, path builder/binning, painting, scene sorting/batching, criterion measurement, metrics reporter, and GPUI window/renderer remain typed native interfaces. Their factories require `unsafe` admission because the compiler cannot prove that erased interface captures own every referenced value. The adapter contract requires fully owned captures and returned payloads; a caller's local references must never be retained. The tests use owning Arc captures and explicit destructor counters. They do not claim to run a live GPU renderer, the upstream RNG algorithm, or the native scene batching algorithm.

Harness state stays inside its Arc allocation. An owned atomic borrow gate protects each scoped mutable access to the native service, scene, or report; clones continue to use the same state. Custom destructors drain their native owner containers and release the gate. Concrete benchmark callbacks are borrowed only for the native call. Opaque window/root handles retain their native IDs until the last owner releases them; native release and notification functions must be named or noncapturing and may access only retained native state.

Collected seeds have an explicit owning wrapper and scoped destructor. The returned case array reserves its exact final capacity, preserving seed and pattern order while avoiding retained buffers from repeated growth. Random text moves its already owned substring directly into an Arc. Failed painting releases the owned error after logging, as well as the shaped line. Environment and scene-stat formatting helpers explicitly release their owned strings. These releases are checked against generated C and measured allocations, rather than relying only on inferred field cleanup.

## Benchmark timing and lifecycle

The harness retains lazy per-case fixture initialization so listing or filtering benchmarks does not build unused scenes. The finish benchmark keeps insertion in setup and scene finishing inside measurement, using the large-input batch size. The scene benchmark reuses its scene and fixture, measures insertion plus finishing, black-boxes the completed scene, and prints the metric report. Scene-stat logging remains conditional on the exact string `1` and on an initialized scene where required.

The paint benchmark computes the extent from the window viewport, installs a root owning the fixture, drains pending work, refreshes, drains again, and runs renderer notifications. It logs optional scene statistics, removes the window, and drains work once more. Registration preserves the 120 FPS paint target, 500 ms warmup, one-second measurement, 20 samples, and target order.

## Validation

The 12 behavior groups check concrete geometry, random draw bounds and ordering, kind thresholds, triangle failure, every paint and scene field, byte-length text behavior, repeated text shaping, paint-error logging, Arc identity, callback capture survival, and actual native capture destruction. Harness tests exercise skipped cases, repeated callbacks, setup outside measured finishing, scene reuse, metric-report destruction order, exact environment flags, viewport-derived extents, update scopes, notification counts, and final window/root release. The native handle fake allocates an owned ID cell and releases both its Arc capture and allocation through the admitted native destructor. Separate ownership fixtures require rejection of moved owners, escaped borrows, and native admission without `unsafe`, while a positive imported fixture exercises shared owners and native capture release.

Five additional cleanup groups measure the seed collection and case names, random text fixtures, failed text painting, shared harness state and environment reads, and scene-stat formatting. With `-d track_heap`, each measured helper scope must allocate storage and return to zero live tracked allocations after its owners are destroyed. The supplemental gate runs those checks normally and under ASan/UBSan. LeakSanitizer is disabled; these checks establish release for the measured source-local paths and do not claim exhaustive native allocator coverage. The full module gate executes all 17 behavior and cleanup groups.

Run the focused ownership and sanitizer gate from the repository root:

```sh
python3 scripts/validate_after700_batch2_cleanup.py primitivesbench

TMPDIR="$PWD/build/tmp" V_SKIP_VVMRC=1 V_COMPILER="$PWD/build/toolchain/v/v3_ownership" \
  python3 scripts/validate_after700_batch2.py build/upstream \
  --module primitivesbench --sanitizers --output build/primitivesbench_validation.json
```
