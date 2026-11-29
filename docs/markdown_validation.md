# Rank 19 validation

## Exact source and coverage

The translated source is `crates/markdown/src/markdown.rs` at Zed commit `1ee5d079e0c70319134f3579db345be210b808bb`.

- Full source: **379,368 bytes; 9,844 lines**.
- Production section: **lines 1–5,422; 207,737 bytes**.
- Function inventory: **210 production entries mapped**, **3 test/test-support helpers excluded**.
- Final inline test module: **lines 5,423–9,844**, excluded.
- Source comments: **176**, exactly preserved in the ledger with source line markers.
- SHA-256: `3ca628075c44450160c9528d5936948f63bab28bd3d9e42bb0530bfa42f2fc54`.
- License: **GPL-3.0-or-later**, as declared by the pinned markdown crate's `Cargo.toml`.

`record_markdown_translation.py` verifies the byte-exact SHA before regenerating the source inventory, complete symbol map, exact comment ledger, upstream record and eight constructor-field audits. The map includes trait implementations, the local escaping helper, native element/input implementations and the action macro callbacks. It does not rely on the number of V functions as a coverage proxy.

## Toolchain

The module is checked and compiled using the repository's pinned V ownership compiler (`7fc0a72b4dedc8855ccb539f41831ba0ecb49a76`) with:

```text
-ownership -enable-globals -nocache -no-parallel
```

No `unsafe` ownership bypass is used. The existing repository allocator patch and toolchain setup remain unchanged.

## Behavioral regression areas

The standalone `markdownview/markdown_test.v` executable contains **25 passing tests**. It checks:

1. Unicode and ASCII escaping, leading spaces/tabs, newlines and exact output-length accounting.
2. Deferred parsing, coalesced updates, stale cancellation, heading priority, and repeated non-consuming state lookups.
3. Sequential full-name/first-word/path/fallback language resolution and original lookup keys.
4. Code-block highlight splitting across parser events and Mermaid exclusion.
5. Non-rendered link/image/reference ranges and disjoint range merging.
6. Expanded substitution mappings, hidden delimiters and exclusive word selection ends.
7. UTF-16 surrogate clipping, rendered text extraction, and canonical visible-bounds cells shared with input snapshots.
8. Search/active/selection paint order and inline code-chip dimensions.
9. Table header alignment, loose-list task marker discovery, split source mappings and checkbox actions.
10. Native layout callbacks, code-span links/chips, retained action ownership and weak mouse callbacks.
11. Source-click suppression, character dragging and primary clipboard text.
12. Mermaid fit-to-width tracking, snapping, debounce replacement, stale raster rejection and weak timers.
13. Deep snapshot preservation and strict base64 data-image decoding.
14. Missing parser/native adapters remaining pending or failing explicitly.
15. Completed/canceled/failed parse capture cleanup, state deletion and native scroll/frame cleanup.
16. Copy-timer expiry, zoom-timer cancellation, context menu snapshot/copy semantics and preview theme construction.
17. Native prepaint completion before autoscroll, exact wrapped-row/alignment callback arguments, and native layout release after failed validation.
18. Metadata rendering, hidden HTML comments, invisible Mermaid anchors, Unicode whitespace and invalid data-image logging.

The tests provide typed parser events and exact native callback fixtures. They verify the translated source logic and the integration contracts; they are not a substitute for live integration with the external parser, native font shaper, HTML renderer, Mermaid renderer or a running Zed window.

## Commands

From the repository root, with the configured compiler and V modules environment:

```bash
python3 scripts/record_markdown_translation.py /path/to/exact/markdown.rs
V_COMPILER=/path/to/v_ownership_gitstore scripts/test_markdownview.sh
/path/to/v_ownership_gitstore -ownership -enable-globals -nocache -no-parallel -check -shared markdownview
/path/to/v_ownership_gitstore -ownership -enable-globals -nocache -no-parallel -shared -o build/libmarkdownview.so markdownview
```

The test script compiles each real test file directly and executes it. It avoids the bundled `v test` driver, whose own sources do not pass this pinned compiler's ownership checks. The final machine-readable result is recorded in `markdown_validation.json`.

## Final result

All module gates passed: native shared library compilation with ownership checking, all 25 direct native regression tests, the 210-function coverage check, and all 176 exact source comments. The final command logs were empty for both compilation and tests (exit status 0). No unsafe ownership bypass was introduced.
