# Path builder

This module translates rank 676, `crates/gpui/src/path_builder.rs`, from Zed revision `1ee5d079e0c70319134f3579db345be210b808bb`, Git blob `0e54d0bfd3d3afa9de69891eb55e3b118c4d67e0`. Its map covers all 44 production functions and retains all 61 source comment tokens across the complete 577-line source.

## Local behavior

The port preserves stroke/fill defaults, both raw-builder conversions, coordinate conversions, consuming style changes, copied dash arrays with odd-length repetition, SVG command arguments, polygon copying, transform replacement and composition order, fill rules, and the distinction between absent and empty dash arrays. Fill ignores dashes. Stroke attempts dash construction, falls back to undashed geometry for an invalid dash or failed dash expansion, expands the stroke at scale 2, and fills its contours using the non-zero rule. Missing native stroke geometry produces an empty curve owner as in the source.

Outline construction closes earlier contours at a new move, closes every fill contour regardless of the original close flag, and closes the final contour when consumed. Non-finite input poisons the outline and produces the source error. Degenerate lines and point quadratics are skipped. Cubics request the source's 0.25-pixel quadratic approximation tolerance. Monotonic quadratic pieces preserve horizontal curves, skip equal endpoints, orient points downward, clamp the native control point into the endpoint box, and compute the original coefficients and winding sign.

## Ownership

`PathBuilder`, `RawPath`, and `Outline` are owned values. The fluent style/dash methods and `build`/`outline` consume their builder. All borrowing accessors carry explicit apostrophe lifetimes. `RawPath` stores copied polygon points and scalar commands in private owning arrays, so source slices are never retained. The private buffers use V's `noslices` allocation flag to release replaced growth buffers. Their public inspection methods return scalar copies, so no slice can alias a replaced buffer. The raw-owner accessor has a named lifetime. `RawPath` explicitly releases both buffers, while the inferred outline owner transfers its curve array once.

A completed `Path` shares its `CurveSet` through `sync.arc`. Cloning retains the same curve allocation; a named borrowed curve accessor cannot outlive its path owner. The destructor is private; callers consume owners with `drop_owned` or let them leave scope. Final destruction releases the curve array and Arc allocation, and Weak handles expire after the final strong owner disappears. `PathStyle` is explicitly owning because Rust's style enum is not Copy even though its payload fields are scalar.

## External boundaries

`GeometryApi` is the synchronous borrowed interface for missing lyon SVG normalization, monotonic splitting, cubic-to-quadratic conversion, tiny-skia path finishing, dash construction/expansion, and stroke expansion. `BinApi` is the sibling `path_winding::bin` boundary. These are external library/sibling operations in the Rust source; the module implements the surrounding source-local control flow and calculations. Backend methods must not retain references into borrowed inputs and must return independently owned collections. No native backend is retained by a path or builder.

The raw builder is represented by an owned command buffer, retaining every SVG argument and polygon point. A native lyon adapter normalizes that buffer before the translated outline logic runs. Both native builder conversion entrypoints accept that owned representation. `MissingGeometry` provides typed functions that fail explicitly at the missing native operation. This module does not substitute an approximate curve tessellator or claim that native tiny-skia/lyon implementations are installed.

## Validation

Behavior groups cover command forwarding and copied input independence; defaults and fill rules; affine transform order; contour closure; permanent non-finite error state; winding direction and coefficient calculations; monotonic-control clamping and horizontal pieces; cubic tolerance/callback ordering; dash fallback and absent stroke geometry; borrowed binning; and actual Arc/Weak release. Imported negative controls reject consumed builder reuse, consumed raw builder reuse, and an escaping curve borrow. The imported positive control demonstrates legal borrowing, move, shared cloning, and final Weak expiration.

The allocation check measures two complete lifecycles: growing private builder command/polygon buffers with copied dashes and shared curve ownership, and growing/consuming an outline into a shared path. Both require actual allocations and zero remaining tracked allocations. These measured scopes are additional checks, not a claim of exhaustive native allocator coverage.

Use the current unmodified upstream V ownership compiler and run:

```sh
TMPDIR="$PWD/build/tmp" V_SKIP_VVMRC=1 \
V_COMPILER="$PWD/build/toolchain/v/v3_ownership" \
python3 scripts/validate_range600_batch1.py build/upstream \
  --module pathbuilder --sanitizers --output build/pathbuilder_range600_validation.json
```

The gate compiles all production declarations, runs behavior and positive controls normally and under ASan/UBSan, and matches each negative fixture's intended diagnostic. Native geometry is supplied by deterministic recording fakes for these tests. LeakSanitizer is disabled; the focused allocation counters cover the two documented ownership scopes.
