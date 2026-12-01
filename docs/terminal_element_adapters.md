# Terminal element translation and native adapters

This module translates rank86, `crates/terminal_view/src/terminal_element.rs`, from Zed commit `1ee5d079e0c70319134f3579db345be210b808bb`. The production scope is lines1–2019:59 bodies,2 interface declarations,163 comments,8 macro invocations,42 closures and6 derive sites. Inline Rust tests2020–3127 are excluded. The source crate and this modified translation use GPL-3.0-or-later.

The local V implementation covers grid grouping, text batching, font/style selection, contrast caching, ANSI named-color selection, background merging, block/quadrant/sextant/shade geometry, viewport filtering, cursor layout, fractional device-pixel alignment, input dispatch, IME decisions and paint ordering. Missing GPUI, terminal, editor, theme/settings, workspace and telemetry operations enter through typed native leaves. Default missing adapters return explicit errors; operations that the Rust source unwraps fail at their original boundary. Source-defined `None`, `false` and ignored-range behavior remain literal defaults.

## Entry points

`terminal_element_new` consumes terminal/view/focus owners, a weak workspace, optional owning block properties and a Host. `request_layout` forwards both global and inspector IDs and computes the requested height locally. `prepaint` constructs an owning `LayoutState`. `paint` mutably borrows that state, takes its cursor/tooltip/block options once, and registers owning callback/input-handler captures.

`layout_grid` accepts a retained `Cells` snapshot. `layout_grid_from_interfaces` accepts the real `TerminalLayoutCell` interface; both `IndexedCell` and `BorrowedIndexedCell` implement it. The nested Rust `&Cell` return becomes an independent owning cell snapshot. Interface-array conversion indexes borrowed storage rather than requiring an extra Clone method on the source trait.

The source `TerminalMode::Embedded { .. }` patterns observe only the variant. The native terminal view retains its full mode/configuration, including the unused embedded maximum-line payload; its snapshot exposes the discriminator and computed content mode used by this module. Request-layout unit state is erased. All source interface and concrete method mappings are recorded separately.

## Native ownership and callback context

`Native` owns an actual `sync.arc.Arc[NativeCore]`; `WeakNative` owns an actual weak reference to the same allocation. IDs identify native objects but do not own them. Each acquisition has a final-release callback. The callback must be nonthrowing and release its native object exactly once.

When attaching Host or block service dependencies, `retain_native` adds retained parents to shared state **inside the original allocation**. It does not wrap the target in a different Arc identity. A weak view therefore stays upgradable while any original external Entity clone remains alive, including after a terminal element and its strong callbacks disappear. Native final release runs while parent service owners are alive; parents are released afterward. A temporary retained parent collection allows their final callbacks to run outside the shared-state lock.

The Host owner represents the service/context needed by its function pointers. Native factories, shaped lines, tracked focus, terminal/view captures and block render results retain the required service. `BlockProperties.render` receives both its captured owner ID and the current Host context ID, plus dimensions; these identify the source block capture and borrowed window/application context separately.

Registration transfers a complete `Callback` or `TerminalInputHandler` to the native registrar. Native registries must release those captures when bindings expire, before destroying their callback context. Keep the registrar's binding storage separate from the service owner retained by those captures, or explicitly clear it during the native window/registry teardown; do not create an owner-to-callback-to-owner cycle. All GPUI operations run on its foreground thread and may not reenter a locked terminal/view update.

Left/down, move and up callbacks retain their source terminal/focus/view/hitbox captures. Scroll retains a weak view and a strong service context. Input handlers retain a strong view and weak workspace. Failed weak updates perform no native operation.

## Host leaves

| Adapter | Required behavior |
| --- | --- |
| `snapshot` | Return owning snapshots for the requested live terminal, view, settings, theme, window or workspace. Reads must preserve the source observation point. Window queries with a hitbox ID return that actual hitbox's bounds and hover state, and queries with focus ID return its current focus state. |
| `call` | Perform exactly the named synchronous primitive. Layout, selection, viewport, guard and paint-order decisions have already been made locally. Borrowed native IDs remain valid for the duration of the call. Retain independent native owners if the external primitive internally needs longer storage. |
| `create` | Return the retained object produced by the requested GPUI leaf. `interactivity` creates default interactivity; `hitbox` obtains the hitbox supplied by the active interactivity prepaint callback, preserving its actual bounds. |
| `create(.tooltip)` | Build the source full-size div with ID `terminal-element` and `Tooltip::text` content. Its root prepaint receives the local offset and available size. |
| `create(.block_wrapper)` | Wrap the rendered child in the source occluding div. The V owner retains the child separately until wrapper destruction. |
| `shape` | Resolve the complete font and shape UTF-8 text with exactly one supplied TextRun, font size and optional fixed cell width. Return an owning shaped-line object and its actual width. |
| `contrast` | Implement the sibling `ensure_minimum_contrast`; the V cache controls whether and when it runs. |
| `palette` | Implement the sibling RGB conversion/indexed palette. All29 named-color variants are selected locally. |
| `bind` / `bind_input` | Register the transferred owning captures for native dispatch. The source mouse button/kind restrictions and foreground lifecycle apply. |
| `debug` | Provide exact dependency Rust Debug for strings, primitive floats, Hsla, Font, TextRun and AbsoluteLength. This module composes its own derived type names, field order and original field labels locally. |

`font_advance` means resolving the supplied font then requesting the width of `m` at the supplied size; failure preserves the source unwrap behavior. `adjusted_font_size` is the sibling settings helper. `paint_shaped` always means left text alignment with no clip argument; its errors are logged and painting continues. `paint_cursor` invokes the editor cursor leaf with the provided shape, bounds, color, optional retained shaped text and origin. `paint_highlight` invokes the editor highlight primitive with the computed lines, radius, original clipping bounds and `true` flag.

The interactivity begin/end operations preserve the native wrapper's complete style, IDs, focus bindings and lifecycle. `begin_mask`/`end_mask` and `begin_rem`/`end_rem` scope the corresponding window state. Source callbacks execute between those operations. These primitives do not delegate any local terminal algorithm back to the host.

Logger operations include the exact source format template, ordered counts and monotonic nanosecond durations. The native logger performs the usual debug-level check and Rust Duration formatting. For grid logs, `count_a` is processed cells, `count_b` is text runs, `count_c` is block rectangles, `count_d` is original block regions, `third` is background rectangles and `count_e` is original background regions. Paint logs carry runs/rectangles and text/total durations.

## Snapshot and event contracts

Cell flags reflect the pinned terminal facade: `underline` represents `ALL_UNDERLINES`, `undercurl` the specific curl bit, and inverse/strikeout are separate. Blank cells ignore bold/italic/dim, but visible underline/inverse/strikeout and hyperlink presence prevent skipping. The empty zero-width array represents both None and Some(empty), which have identical behavior in this source.

Font family/features/fallbacks are owning values. Fallback presence is separate from its array so Some(empty) overrides the buffer fallback list. Missing terminal font features produce the exact single ordered `calt=0` entry. Font weight is f32, with ordinary PartialEq; style includes Normal, Italic and Oblique. Cell styling intentionally chooses Normal when the cell is not italic, even if the base style is italic or oblique.

`MouseEvent` preserves every source-used event payload: position, button including navigation buttons, optional pressed button, all five modifiers, click count, first-mouse flag, capslock, delta, pixel/line discriminator, touch phase and pointer/touch source. Local adjustments change only Y for left-down/drag when scroll_top is positive. Other mouse forwarding keeps the original event. Modifier dispatch forwards the modifiers; capslock remains unused by the source terminal call.

Marked text is a zero-or-one owning string array. An empty array means None; `[""]` means Some(empty), which suppresses the normal cursor while drawing no IME text. Search matches are captured before terminal size/sync, while cells/selection/cursor are read afterward. Tooltip matching requires the same hovered-word ID; paint cursor style only checks registered hover presence.

## Numeric and ordering details

Rust usize is represented as u64 for the validated64-bit target. Float casts saturate and convert NaN to zero. Display-cursor offset narrowing wraps to i32; highlighted-range offset conversion and addition saturate. Terminal row/column counts use `next_up().floor()` before Rust-style usize conversion, including the dependency's one-ULP row tolerance.

Hsla equality is bit equality, preserving signed zero and NaN payloads. Pixels compare ordinary non-NaN floats and use Rust total ordering when NaN is involved. Bounds containment excludes right/bottom edges; intersection clamps its bottom-right corner to its top-left. Primitive f32 scale max operations remain distinct from Pixels ordering. There is no invented zero-scale guard or extra clipping of negative cursor rows.

Background regions merge in stable repeated passes; block glyphs use8 horizontal by24 vertical subcells. Visible rows are consecutive line-group indices, independent of negative/native terminal row numbers. Inclusive highlight bottom-row behavior and final-column `+1` are retained.

## Performance and validation scope

This ownership-safe port materializes retained cell/snapshot collections, uses a linear vector for Hsla-pair contrast lookup, clones batches at ownership transfer boundaries and appends to immutable V strings. These choices preserve output, ordering and lifetimes but add allocations and may have worse asymptotic text concatenation/cache costs than Rust's String and HashMap. It does not claim the original rendering throughput. The Rust capacity hints are documented in the preserved comment ledger; V allocation strategy differs.

Tests use deterministic typed native adapters and actual counted Arc/Weak releases. They validate local behavior and required native contracts, not an installed GPUI renderer or running PTY. Final evidence records full all-body native compilation, interface/native symbol coverage, exact ownership diagnostics, a real positive binary, behavior execution and GCC AddressSanitizer. ASan uses `detect_leaks=0`; native counts are exact, but no claim is made about all V/standard-library heap allocations under `-gc none`.
