# Markdown Mermaid translation

Source: `crates/markdown/src/mermaid.rs`, rank 177, commit `1ee5d079e0c70319134f3579db345be210b808bb`. All production bodies before the inline test module are implemented. The separately gated `new_for_test` helper is excluded. The source function map and every production comment appear in `mermaid_translation.json` and `mermaid/source_comments.v`.

## Implemented behavior

The cache deduplicates diagrams by text and scale, preserves document order, chooses the first duplicate's zoom, retains fallback images only when old/new diagram counts match, releases removed images, tracks pending renders, derives natural logical dimensions from rasters, and rerasterizes from cached parsed SVG while preserving the old raster. Scale differences below 0.001 do not trigger new work. Rendering jobs execute Mermaid layout, SVG parsing and rasterization through typed native adapters; source-local error handling, completion publication and weak-entity notification run in V.

The parser recognizes closed Mermaid fences and `.mermaid`/`.mmd` source fences, clamps metadata scale to 10–500, trims one trailing newline, filters the same supported diagram prefixes case-insensitively, and returns diagrams sorted by source offset. Theme construction maps every source color, repeats player cursor colors for branch colors, computes labels through the renderer's text-color adapter, and retains accents.

UI functions return owned `Element` trees carrying the complete source-local layout and style decisions. Success, failure, pending fallback and pending source states retain their distinct tabs, image sizes, loading pulse, scrollbars and controls. Native GPUI presentation remains a missing other-module dependency. Events are executable `Action` values: modifier-gated scroll zoom, change-only zoom notifications, tab changes, reset, copy-to-clipboard, and a weak-entity two-second copied-state reset. Stable source-offset IDs and retained scroll-handle IDs preserve horizontal positions across raster swaps.

## Ownership and dependencies

Rust `Arc` data is retained with `sync.arc.Arc`; background completion and copy timers hold `arc.Weak` entity handles. Render jobs own all moved inputs. A `shared CellData` with read/write locks models the one-shot result cells and refuses subsequent completion writes. `RenderTask implements Drop` cancels queued work when the last cached owner disappears. Borrowed render state and styles use `&`; state mutations and dependency calls use `mut`.

`Host` isolates the missing GPUI executor/timer, Mermaid/SVG native renderer, GPU texture release, native clipboard, theme helpers, and methods from the other Markdown module. `MissingHost` reports explicit dependency errors/panics. An integrating host must enqueue `RenderJob` and later call its consuming `execute`, schedule `CopyReset.run` after the requested delay, and present the returned element tree. Raster images carry the renderer's smooth SVG scale factor; theme inputs carry its branch-color array size. These are explicit cross-module constants, not inferred from image dimensions. Renderer callback IDs are dispatched through the host.

Validation targets latest unmodified V 0.5.2 at `94e0969dbedad6922644123ceaf18ee55919e719`, with `-ownership`. Final results are recorded in the JSON ledger. Focused checks exercise parsing, duplicate cache entries, pending-to-success transitions, parsed-SVG reuse, fallback scroll layout, scale epsilon, task cancellation, modifier zoom rules, callback suppression on clamping, and clipboard timer state.

### Verified ownership details

All four focused cases passed under AddressSanitizer with `-ownership -gc none` and no use-after-free or double-free findings. Leak detection was disabled because these checks target lifetime correctness, including cache destruction and queued-task cancellation. During validation, a temporary string accumulated into a token array needed an explicit `.clone()` before the accumulator was reset. The rendered-state cell is locked through its actual shared field; assigning that shared field to a local owner would create an independent value under ownership inference.

Temporary strong owners acquired from cache lookups are released with `defer { cached.drop() }`. This avoids retained references generated for map value iteration on this compiler revision. Upstream `Arc.drop()` clears its pointer and returns immediately if it is already null, so an automatic cleanup epilogue remains safe. The cached payload itself uses normal recursive cleanup; the task's custom destructor cancels work and releases its atomic owner.
