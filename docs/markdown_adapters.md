# Rank 19 Markdown translation: adapter and ownership contract

`markdownview` translates the production portion of Zed's `crates/markdown/src/markdown.rs` at commit `1ee5d079e0c70319134f3579db345be210b808bb`. The file contains 5,422 production lines, 210 production function entries, three test or test-support helpers, and a final inline test module. The helper bodies and inline tests are excluded from the port. Every production function and all 176 source comments have a machine-readable mapping or exact comment ledger.

The module compiles independently with V ownership checking. A native GUI, CommonMark parser, language registry, HTML renderer, Mermaid renderer, and sibling selection implementation remain explicit typed integration boundaries. Missing adapters do not manufacture successful markdown, syntax highlights, native text measurements, or completed background work.

## What executes in V

The V code implements the source's theme and preview style construction, escaping, parse scheduling and coalescing, ordered language lookup with full-info-string retry, code highlight partitioning, data-image validation/decoding, source resets and deferred parsing, heading/autoscroll priority, Mermaid zoom and cancellation, search highlights, context capture, clipboard actions, complete event dispatch, paragraph/heading/quote/list/table/metadata construction, inline code chips, images and link handling, builder stacks, source-to-rendered and UTF-16 mappings, selection modes, mouse handling, text geometry, input handling, and paint ordering.

The two generated action declarations are represented by `Copy` and `CopyAsMarkdown` action bindings and dispatched to the translated methods. Empty input-editing overrides are intentionally empty because the source exposes a read-only markdown selection surface.

The source's `Custom` fenced code-block start arm is empty. The port preserves that branch and does not invent a custom-renderer invocation. An inconsistent event/stack combination produces an explicit invariant error instead of indexing an empty container stack. The `render_callback` and `transform_callback` handles remain available in the typed renderer configuration for integration with sibling code.

## Canonical owner and references

Create one `MarkdownRuntime` for a native integration context. It implements `Owned` and stores live entity, scroll, image-bounds, visible-bounds, task, timer, and callback-binding state. `Markdown` is a stable ID plus generation, and its methods borrow this owner. `MarkdownState` snapshots use `IClone`; modifying a snapshot does not mutate the live entity until the runtime stores it.

`markdown_new*` returns one retained entity reference. Call `runtime.retain(markdown)` to create another owner and `runtime.release(markdown)` when an owner leaves scope. `MarkdownElement` and `MarkdownInputHandler` retain their entity when constructed and expose idempotent `release` methods. Painted action/input bindings retain their entity until the frame is released. Mouse listeners and timer continuations carry weak IDs and cannot keep an entity alive.

A final release removes the complete entity record and its source, parsed tree, image bytes, pending parse capture, and Mermaid state. Completed and failed parse task captures are deleted. Canceled task IDs have small tombstones so stale replies can report cancellation without retaining source data. Replaced and elapsed timers are removed immediately.

Scroll handles are canonical IDs with reference counts. A Markdown code-block or Mermaid view map owns one reference. A rendered frame retains every referenced scroll cell; removing a source map entry releases only that map's reference. The cell disappears after its final frame or explicit owner releases it. Use `retain_scroll`/`release_scroll` for owners outside Markdown. Handle getter IDs and `scroll_state` are borrowed lookups. `MarkdownElement.scroll_handle(handle, mut runtime)` explicitly retains a controlled scroll handle and releases it with the element.

A frame also owns its native layout and event registrations. `RenderedMarkdown.release` releases retained entity/scroll references, removes mouse/input/action bindings, removes image and visible-bounds cells, clears captured element/text snapshots, and emits `release_layout`. Frame identities are independent of native layout IDs, which a host may reuse across frames. Native images created by the host layout engine belong to that layout's native resources; `release_layout` is their cleanup boundary. `ImageSource` itself contains owned bytes or an immutable URI/resource descriptor, not an unmanaged owning native pointer.

Callback IDs are interpreted by the runtime-owned `NativeAdapters.callback` dispatcher. The dispatcher and immutable registry handles must stay valid for the runtime's lifetime. They do not contain pointers to temporary V stack values. Mouse, action, image, code-button and checkbox captures retain copied strings/ranges or canonical IDs as appropriate.

## Background parser protocol

`Markdown.parse` or `ensure_parsed` creates an `AdapterRequest`. The request includes the exact source snapshot and options. `take_requests` transfers pending requests to the host; it does not finish them.

1. For `parse_markdown`, invoke the actual sibling `parser::parse_markdown_with_options`; for `parse_links`, invoke `parser::parse_links_only`. Supply `ParserOutput` to `complete_parse(task_id, request_id, output)`. Events include byte ranges, complete heading/link identifiers and attributes, code-block metadata and path/line/column ranges, root starts, heading slugs, reference-definition spans, metadata blocks, and HTML trees. Typed parser/path-range boundary declarations were checked against those sibling files at the same pinned commit. UTF-8 source boundaries are validated.
2. When Mermaid is enabled, supply the real sibling Mermaid extractor's diagram map and set `mermaid_extraction_complete`. An absent extraction result is an error, including when there happen to be no diagrams.
3. The V continuation issues language requests one at a time: full language name; first word on a failed name lookup; paths; then fallback language only for an untagged block. `complete_language` resumes exactly that pending request. The registry identity accompanies each request. Failure of a language lookup omits that language as the source does; it does not end parsing.
4. The continuation decodes supported base64 data-image URLs, computes source-local highlight partitioning using the actual synchronous language highlighter, and applies the completed snapshot. Updates during parsing set `should_reparse` and create a new request only after the old snapshot is applied. Source reset cancels the old generation.
5. The last completion applies pending heading scrolling before the pending source-index fallback, then notifies the entity and, when needed, hidden/read-only consumers.

`fail_parse` records a real adapter error and removes the pending capture. Native/parser failures remain observable. A dropped entity or canceled task rejects an old result without resurrecting state.

## Synchronous native adapters

`NativeAdapters.layout` receives the complete native element tree and ordered `LineRequest` values containing actual text and style runs. It returns a real native layout ID, line layouts, image bounds and any native node bounds. The port checks the line count, original text and positive line height. A failed post-acquisition validation releases the returned layout.

Each `NativeTextLayout` includes a native identity plus exact synchronous callbacks:

- `hit_test(id, point)` returns an `IndexHit` with both the byte index and exact-versus-outside result, corresponding to GPUI's `Result<usize, usize>`.
- `caret_position(id, byte_index)` returns the native caret position or absence.
- Each `WrappedLineLayout.index_x` returns the actual unwrapped X coordinate for a byte index.

These callbacks preserve the native system's bidi, grapheme, cluster and clipping behavior. There is no monospace or average-width fallback in production. The V methods still perform the original alignment adjustment, wrap-row iteration, source mapping, source-range clipping, and range-to-quad calculations around those native calls. Missing native callbacks fail explicitly. `em_width` also requires an actual native measurement.

`NativeAdapters.prepaint` is synchronous. Its `PrepaintRequest` includes focus/view setup, hitbox bounds, current line layouts and the ancestor content mask. The host performs source-order focus setup, view setup, hitbox insertion and native subtree prepaint, then returns the actual hitbox, post-prepaint line layouts, per-line bounds/content masks, and image bounds. Only after that completion does V update canonical visible-bounds cells and calculate autoscroll. Text layout can therefore move during native prepaint without selection or scrolling reading old geometry.

The `Effect` stream records notifications, clipboard/open-URL actions, native event registrations and ordered painting commands. Per-line paint order is code chips, text-run backgrounds, search/selection highlights, then foreground glyphs. Every line-paint command carries its native text-layout identity. Host painting must apply those line commands inside the corresponding native subtree's content mask. Native prepaint effects are an observation of the synchronous callback, not a request to perform prepaint a second time. Action/input/mouse registration IDs identify the runtime bindings used by `dispatch_action`, `dispatch_mouse` and the input handler methods.

## Other sibling modules and callbacks

| Boundary | Required input/output | V logic surrounding it |
| --- | --- | --- |
| Language highlighting | `Language`, exact text → `ResolvedHighlights` | Multi-event concatenation and splitting, Mermaid exclusion, stale-cache refresh, style runs |
| Character classifier | Language scope and Unicode rune → ordered category | Word-boundary scans and exclusive source-end handling |
| Selection rebalancing | Source, parser events, roots and selection → actual balanced markdown | Context snapshots, copy priority, clipping/plain-text selection |
| HTML rendering | Actual `ParsedHtmlBlock` and markdown style → `ExternalRenderedContent` | Event suppression, source stack handling, insertion and line-index rebasing |
| Mermaid rendering | Diagram, cached raster, source range, style, zoom/tab state and callback ID → native node | Fit floor, snap tolerance, debounced raster requests, generation checks, source anchor |
| Code-span/link callbacks | Exact decoded text or URL → optional URL/style | Link nesting restrictions, code chip background removal and style stacking |
| Image resolver | Destination → optional `ImageSource` | Alt suppression, wrapping alignment, linked-image bounds, fallback label/actions |
| Source-click callback | Byte index and click count → blocked flag | Callback completes before selection changes or default prevention |
| URL/checkbox callbacks | Exact URL or range/new checked state | Press/release matching, right-click snapshot, visual-only checkbox fallback |

`ExternalRenderedContent` includes actual rendered lines and source mappings, not just a decorative HTML node. The caller-supplied HTML renderer must return those mappings when it renders text. Unavailable sibling renderers return an error rather than substituting plaintext for unsupported structures.

## Minimal headless use

```v
import markdownview

mut runtime := markdownview.new_runtime(markdownview.NativeAdapters{}, markdownview.ThemeSnapshot{})
markdown := markdownview.markdown_new_deferred('hello', none, mut runtime)
markdown.ensure_parsed(mut runtime)!
requests := runtime.take_requests()
assert requests.len == 1
assert requests[0].source == 'hello'
assert markdown.is_parsing(&runtime)
// Dispatch requests to actual external adapters and deliver their typed completions.
runtime.release(markdown)
```

Escaping and the pure source/selection geometry helpers can be used without a native GUI. A complete interactive Markdown view requires the adapter implementations above. Regression tests provide explicit parser and native callback fixtures; those test fixtures are never a production fallback.
