# GPUI geometry translation

This module translates rank **83**, `crates/gpui/src/geometry.rs`, from Zed
commit `1ee5d079e0c70319134f3579db345be210b808bb`. The source has 4,165 lines;
production lines 1–4,081 contain **263 function bodies, four trait declarations,
1,555 comments, 30 macro sites, 17 closures, and 18 derive sites**. The original
inline test module is excluded. The production documentation's **56 examples**
are translated to V and compiled as tests.

The port retains the source's Apache-2.0 license. Exact source identity and
line-by-line mappings are recorded in `geometry_upstream.json`,
`geometry_source_inventory.json`, and `geometry_translation_map.json`. The
comment-preservation file links each original comment both to the exact ledger
in `geometry/source_comments.v` and to adapted V documentation beside its
implementation. Rust examples remain only in the audit ledger; implementation
documentation uses V syntax.

## Module organization

| File | Responsibility |
| --- | --- |
| `types.v` | Generic aggregates, units, tagged lengths, refinements, generic trait adapters |
| `point_size.v` | Point and size construction, mapping, arithmetic, comparisons and conversions |
| `bounds.v` | Rectangle arithmetic, intersection, union, containment, anchors and scaling |
| `edges_corners.v` | Edge and corner operations, callback order, unit conversion and radius clamping |
| `units.v` | Numeric operators, casts, ordering, hashing bits, formatting and parsing grammar |
| `float_parse.c.v` | Native exact single-precision parser and uniquely owned locale resource |
| `lengths.v` | Absolute, definite and automatic CSS lengths; visitors and schemas |
| `derives.v` | Explicit implementations of generated clone/refinement/hash/serialization behavior |
| `serde.v` | Strict JSON shape and scalar decoding, and refinement serialization/schema adapters |
| `adapters.v` | Typed contracts for GPUI display/window and native layout dependencies |

## Ownership and V API spelling

The module is checked by the **unmodified V `-ownership` compiler**. No marker
forces owning coordinates to copy, and there is no ownership-check suppression.
`Point[T]`, `Size[T]`, `Bounds[T]`, `Edges[T]`, and `Corners[T]` keep their unit
type parameters. Scalar coordinates remain copyable; a coordinate containing a
string, array or other owner makes its aggregate owning.

Rust shared receivers and shared inputs become `&Type` in V. Mutable receivers
use `mut`; consuming methods take values. `clone()` creates independent
coordinate storage. The named `Point.add_assign` and `Point.sub_assign` methods
call the coordinate’s mutable assignment operation, including for custom
coordinates where that operation differs from addition/subtraction. Point/size mapping clones each borrowed coordinate into its
consuming callback; edges/corners mapping instead passes `&T`, as upstream does.
`refine` borrows a refinement and clones its specified fields, while `refined`
consumes both operands and moves the specified fields into the result. The
optional-field merge, superset and subtraction operations use explicit option
matching so owning coordinates do not depend on a C-generation edge case in
generic option equality.

V cannot express Rust's associated `Unit` type on a generic interface, so
`along[T, U]`, `apply_along[T, U]`, `half[T]` and `is_zero[T]` are generic
entrypoints delegating to concrete methods. Operators with unlike operand or
result types use named methods/functions: for example `Point.mul(f32(2))`,
`Pixels.ratio(other)`, `Pixels.mul_scalar(f32(2))`, `size_from_point`,
`size_to_absolute`, and `device_pixels_from_scaled`. This retains distinct unit
types instead of reducing geometry to untyped floating-point values.

V's current native unsigned word type is `uint`; methods named `to_usize` and
`*_from_usize` use that type. Device pixel storage is explicitly `i32`.
Tagged scalar length/grid structures keep Rust's allocation-free `Copy`
behavior; equality inspects the active tag and payload only. Debug entrypoints
preserve structural fields and unit labels, with V formatting for generic
coordinate values. Exact Rust formatter infrastructure is external.

## Numeric and geometric behavior

The translation preserves the individual branch choices in point and size
minimum/maximum operations, including their different tie behavior. Bounds
containment excludes the right and bottom edges, matching the implementation
despite the upstream prose's inclusive-edge claim. Touching rectangles do not
intersect. `join` skips empty rectangles; `union` includes their coordinates.
An intersection clamps each negative dimension to zero. Size zero checks use
**either** zero dimension; point zero checks require **both** coordinates.

Pixel ordering uses ordinary partial comparison when both operands are numbers
and Rust's bitwise total ordering when either is NaN. Therefore `Pixels(-0)`
and `Pixels(+0)` compare equal. Scaled pixels always use total ordering, which
distinguishes their signed zeros. Floating-point equality itself retains IEEE
semantics. Hash bits match the verified pinned `gpui_util::canonical_float_bits`:
both zeros hash as positive zero; NaN payload bits are retained.

Float-to-integer casts truncate toward zero, saturate at the destination bounds,
and map NaN to zero. Rounding uses ties away from zero. Converting scaled pixels
directly to device pixels truncates; converting point/size/bounds through their
display-scale methods performs the source's explicit rounding first. The code
does not add validation to operations for which the source provides none. Device-pixel addition, subtraction and byte-count
multiplication trap on overflow in ordinary builds and wrap in `-prod` builds,
matching Rust debug/release behavior without C signed-overflow undefined
behavior. Integer division rejects zero and the `i32::MIN / -1` overflow in both
build modes. Generic coordinate arithmetic delegates to the chosen coordinate
type.

### Exact `f32` parsing

Parsing first validates the Rust decimal grammar, requiring a whole input and
rejecting whitespace, underscores, hexadecimal notation and embedded NUL. It
then calls `strtof_l` on POSIX or `_strtof_l` on Windows with an explicit C
numeric locale. Parsing directly to single precision avoids the double rounding
introduced by `atof64` followed by `f32`; the regression
`1.0000000596046448px` must produce bits `0x3f800001`.

`FloatLocale implements Drop` owns the locale allocation and releases it exactly
once. The synchronous C call borrows a live V string; its pointer does not
escape. The parser saves the thread's rounding mode, selects nearest rounding,
and restores the previous mode. Tests cover a caller using downward rounding
and the sign bit of `-NaN`.

The verified target is Linux x86-64 with GCC/glibc. Windows declarations and
macOS/FreeBSD `xlocale.h` includes are present, but those targets have not been
executed here. The native parser requires a libc that supplies the corresponding
locale-specific single-precision conversion and floating-environment functions;
there is no approximate fallback.

## Dependencies represented by explicit contracts

| Contract | Behavior retained here | Missing implementation behavior |
| --- | --- | --- |
| `DisplaySource` | Requested display, then primary display; centering/clamping; source fallback bounds | `MissingDisplays` raises an explicit missing-adapter panic |
| `RemSizeSource` | Pixels-to-rems conversion using the borrowed window's rem size | `MissingWindow` raises an explicit missing-adapter panic |
| `GridPlacementFactory` | Auto, line and span dispatch with their original integer widths | `MissingGridPlacementFactory` returns an explicit error for native line/span construction |
| `HashSink` | Hash field order and canonical pixel bits | Caller supplies the hasher implementation |
| `SchemaProvider` | Geometry property names, required/optional fields and primitive unit schemas | `MissingSchemaProvider` returns an explicit missing-schema error for external coordinate types |

These contracts cover dependencies outside `geometry.rs`. The rectangle,
coordinate, length and unit operations themselves are implemented locally.
The default display geometry is preserved only when an implemented display
source returns no display; the missing adapter does not silently simulate an
application.

Named geometry `*_deserialize` entrypoints enforce the Rust wire shapes. The
`*_deserialize_with` variants accept a borrowed JSON-text callback for a sibling
coordinate type and return an owning coordinate. Direct calls to the external
`json2.decode[Pixels]` struct-reflection fallback are outside that boundary;
use `pixels_deserialize` or a typed coordinate callback when reading wire data.

The pinned Refineable derive source was inspected: unannotated fields become
`Option<T>`, so `BoundsRefinement` holds optional entire `Point` and `Size`
values. Its generated `is_some` method means **any** field is specified, despite
the derive's prose saying all. This port follows its implementation.

## Reproducing verification

Set `V_COMPILER` to the unmodified, already-built `v_ownership` compiler. Tests call the
compiler directly on each `_test.v` file rather than compiling V's test-runner
program itself in ownership mode.

```sh
export V_COMPILER=/path/to/v_ownership
scripts/test_geometry.sh
python3 scripts/check_geometry_ownership.py
python3 scripts/check_geometry_numeric.py
GEOMETRY_SANITIZERS=1 scripts/test_geometry.sh
python3 scripts/audit_ranks_81_83_85.py /path/to/pinned/source --module geometry
```

`test_geometry.sh` compiles and executes behavioral tests, all 56 translated
documentation examples, and strict serialization regressions with `-ownership
-W -gc none -cc gcc -enable-globals -nocache -no-parallel`. It rejects runtime
cleanup diagnostics as well as failing assertions and sanitizer reports. The
batch build separately compiles the complete module with `-no-skip-unused
-shared` to retain otherwise unused concrete functions.

The behavior tests instantiate primitive coordinates, the distinct unit wrappers,
owning `string` coordinates and a custom owning coordinate with its own clone
method. The ownership script verifies the exact diagnostic line for three
negative cases: reuse after consuming an owning point, moving its storage while
borrowed, and requesting a mutable borrow while an immutable borrow remains
live. A positive control clones/maps the owning point, keeps its source usable,
and demonstrates scalar geometry copies. Evidence is recorded in
`geometry_ownership_validation.json`.

The numeric fixture checks both ordinary and `-prod` builds. Ordinary builds
reject overflow in addition, subtraction and byte-count multiplication. Both
build modes reject division by zero and `i32::MIN / -1`. The production control
asserts the precise wrapped addition, subtraction and byte-count results.
Evidence is recorded in `geometry_numeric_validation.json`.

The V ownership guide states that non-builtin standard-library internals retain
their normal GC behavior. With `-gc none`, those library allocations are not
automatically reclaimed. Sanitizer runs therefore disable leak detection while
retaining invalid-access and undefined-behavior checks. This is a compiler/library
boundary, not a hidden ownership exemption in this module.
