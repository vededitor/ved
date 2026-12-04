# Code lens translation (rank 151)

Source: [code_lens.rs](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/editor/src/code_lens.rs), production lines 1–739. All 17 production function bodies and all 15 comment lines are translated. The inline tests beginning at line 740 are excluded consistently with the ranked list. See code_lens_upstream.json for the exact function map.

The module implements command classification and fallback, task contexts and source selection, runnable status continuations, LSP reference decoding/navigation, debounced fetch completions, deterministic action ordering, row grouping, placeholder and old-renderer retention, block reconciliation, capability queries, toggling, visible-only resolving, unordered completion application, excerpt invalidation, cleanup, retained render descriptions and click actions.

## Ownership and integration

Use the latest unmodified upstream V with `-ownership`. An Editor owns its optional state and a real `sync.arc.Arc[NativeResource]` identity. Render blocks share one immutable renderer allocation. Their captured editor handle is a real Weak; a retained renderer never extends the editor's lifetime. Fetch tasks own their buffer handle and weak project/editor handles. Resolve tasks own their native futures and are canceled/released when the task owner drops. Native resources invoke their release callback exactly once. Owned arguments consume their values; shared borrowers use references; independently retained titles, action snapshots and render descriptions explicitly clone.

The enabled flag plus empty state represents Rust's Option<CodeLensState>. Native anchor identities are scalar tokens resolved through Host; they are never reinterpreted as offsets. Host callbacks implement missing sibling APIs for buffer snapshots/anchor projection, task scheduling, LSP I/O, workspace/navigation and GPUI blocks. Defaults name the unavailable operation and panic or return an error. These are dependency placeholders; source-local reconciliation and command decisions are implemented here.

The executor receives consuming FetchTask/ResolveBatch values. It invokes run_fetch after registration with the existing LSP task cancellation mechanism, and run_resolves with a host next_resolve callback that awaits the next completed request in any order. `none` from next_resolve means all requests ended. The host is responsible for single-editor mutable access and latest-snapshot retrieval around completions, as GPUI's entity update does. The debounce callback must implement the existing editor LSP debounce timeout.

RenderedLine is an owned rendering description. The native GPUI adapter uses the editor text font, supplied font size/color, full-height flex-row/end alignment, padding, separator children, clickability, hover color and left/right mouse-down propagation flags. click runs the source closure including selection first, client-command handling and server-action fallback.

Focused tests cover grouping/order, same-range IDs, old-block retention during resolution, empty resolved-title fallback, invalidation and retained renderer/weak-editor lifetimes. Their execution result belongs in the batch validation report; this guide does not claim they passed before execution.

The pinned lsp-types Uri wraps url::Url and deserializes through url::Url::parse. Host.parse_lsp_uri is its explicit missing dependency and must return validated canonical URL text. The local decoder enforces required Location/Range/Position fields, raw JSON unsigned integer syntax and u32 bounds; json2's numeric coercions are not used for LSP positions. A focused sixth test covers omitted fields, fractions, exponents, negatives, quoted numbers, overflow and a rejected URI.
