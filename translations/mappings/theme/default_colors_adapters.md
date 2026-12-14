# Default theme colors (rank 185)

`defaultcolors` translates all 39 production functions and all 10 source comment
lines in `crates/theme/src/default_colors.rs` at Zed revision
`1ee5d079e0c70319134f3579db345be210b808bb`. The port preserves all 33 named
palettes, their 1,584 RGBA literals, the five diff colors, and all 144 light and
144 dark theme field assignments. The source has no inline test module.

## Ownership

`ColorScale` owns a V dynamic array, corresponding to Rust's `Vec<Hsla>`.
`ColorScaleSet` owns its name and four scales, and `ColorScales` owns all 33 sets.
Construction and `color_scale_set_from_static` consume their inputs. The nested
Rust conversion function becomes the module-level `to_color_scale`; errors are
propagated with V results. Palette construction panics for invalid built-in
literals, matching Rust's `unwrap`.

Scale and name accessors use explicitly named lifetime borrows and return references
tied to those receivers. `ColorScaleSet implements Drop` supplies a real destructor
that releases its name and four unique vectors. This explicit destructor also makes
the current V checker reject a returned reference to a local palette owner; inferred
aggregate ownership alone did not reject that negative fixture. Individual HSLA
values contain only numbers and remain copyable.
Default theme construction retains its palette owners until every field is
copied into the result.

The neutral palette is one immutable process-lifetime owner. V initializes that
constant eagerly instead of using Rust's `LazyLock`; its initializer only parses
fixed built-in literals and has no observable external dependency. `neutral()`
always returns a borrow of the same owner. The lifetime and shared identity of
the Rust `&'static ColorScaleSet` are retained.

## External module boundary

`types.v` and `adapters.v` supply the color types, RGBA parser, f32 HSL conversion,
alpha replacement and opacity multiplication. The rank 1047 port in `scale.v`
uses the same palette types. `ColorScale.at` accepts a typed one-based step,
while `ColorScale.step` keeps integer indexing for existing callers.
`ColorScaleSet.step` reads the active theme from `themecore.App`.
`ColorScales.into_iter` transfers the 33 sets into an array in source order.
The full theme refinement/serialization and live GPUI application integrations
remain responsibilities of their other modules.

## Reproducing validation

```sh
bash scripts/update_v.sh
V_COMPILER="$PWD/build/toolchain/v/v" bash scripts/test_default_colors.sh /path/to/zed
```

The script compiles all declarations using `-ownership -W -gc none
-no-skip-unused`, runs focused behavior tests, compares every palette and theme
field with an independently evaluated pinned Rust source, and checks that moved
owners and escaping borrows are rejected. The source comparison requires a
checkout containing the pinned Rust file and checks its exact Git blob first.

All of these gates passed on unmodified V `94e0969dbedad6922644123ceaf18ee55919e719`.
The five behavior groups also passed AddressSanitizer with leak detection disabled.
The independent reference uses f64 arithmetic; the port retains GPUI's f32
arithmetic. Its largest observed channel difference was `5.066e-6`, below the
`2e-5` comparison tolerance and far below one RGBA byte step. The detailed
executed results are in `default_colors_validation.json`.
