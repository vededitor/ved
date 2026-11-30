# Hover popovers: translation and native contracts

`hoverpopover` translates rank 49, `crates/editor/src/hover_popover.rs`, at
Zed commit `1ee5d079e0c70319134f3579db345be210b808bb`. Its production prefix
contains 43 function bodies and 35 comments through line 1837. The trailing
Rust tests are excluded under the repository's existing selection rule.
The inventory, function map and comment ledger identify the exact source.

The implementation retains hover actions and keyboard grace, inlay label
byte-range selection, sticky pointer-distance hysteresis, timer restart and
cancellation, diagnostic selection, debugger/LSP ordering, fallback ranges
and edit-version invalidation, highlighting, URL continuations, Markdown
budgeting, UTF-8 truncation, fence repair, theme styles, render decisions,
scroll handling, focus queries and debugger navigation.

## Asynchronous continuations

The source task's suspension points are explicit owned continuations. Hosts
route callbacks on the GUI thread using the exact token returned by
`show_hover` or `hover_at_inlay`.

| Suspension point | V continuation |
| --- | --- |
| Initial hover delay | `hover_timer_elapsed(..., .hover_start)` |
| Remaining display delay | `hover_timer_elapsed(..., .hover_display)` |
| LSP result; request errors become an empty result | `complete_semantic_hover` |
| Optional debugger result | `complete_debugger_hover` |
| Document-link tooltips | `complete_document_links` |
| Inlay delay | `finish_inlay_delay` |
| Sticky hiding delay | `finish_hiding_delay` |
| Workspace file open | `complete_open_file` |

LSP and debugger requests start together halfway through the hover delay.
Local diagnostics are selected after the remaining delay, before awaiting
debugger results. A debugger response suppresses ordinary tooltips and first
publishes the debugger view; late LSP documentation is appended only if the
matching debugger view still exists. Otherwise, the code waits for LSP and
document links before publishing ordinary popovers.

Replacing or cancelling a task drops its timer/request leases. Release hooks
must cancel the corresponding native job. Tokens reject stale callbacks and
weak editor captures prevent resurrection. Empty request arrays represent
absent optional requests and are immediately complete. Task token zero from
an inlay request represents the source's already-ready task.

`complete_semantic_hover`, `complete_debugger_hover` and
`complete_document_links` consume their result arrays. Accepted results move
as complete arrays into the pending task; rejected or stale results are
released on return. Callers that retain a result must pass an explicit clone.
The ownership gate checks each public boundary by requiring rejection of
indexed scalar reads after transfer, and accepts the corresponding explicit
clone calls. `complete_open_file` instead borrows its host-owned result handles.

`Host.acquire_target` resolves the multibuffer anchor before scheduling and
returns a retained buffer plus its buffer-local position. Both survive the
delay. Semantic and document-link callbacks borrow this captured target;
returned buffer ranges use `Host.to_multibuffer_range` and the current
snapshot. Global multibuffer offsets are not passed as buffer-local offsets.

## Ownership

| Rust boundary | V representation |
| --- | --- |
| Owned strings, collections and captures | Owning V values moved by value |
| Read-only/exclusive borrows | `&Type` / `mut` parameters |
| Borrowed UTF-8 prefix | Borrowed input and an independently owned bounded prefix (see compiler note below) |
| Entity/Arc resources | `NativeHandle` wrapping `sync.arc.Arc` |
| WeakEntity and debugger project | `WeakHandle` wrapping `sync.arc.Weak` |
| Captured buffer/provider | Strong handles retained until request completion/cancellation |
| Captured inlay project | Strong handle retained until the inlay delay completes |
| Shared grace, bounds and scroll state | Reference-counted atomic cells |
| Optional owners | Zero-or-one arrays with explicit ownership-preserving extraction |

Native clones share real allocations, with one final native release callback.
Weak handles do not retain values. Deferred debugger documentation shares only
keyboard grace; its bounds and scroll cells are independent. Render plans
retain their content and callback cells. Production logic uses ordinary
functions with explicit borrowed/mutable receivers, following the pinned
compiler's supported imported-module cleanup patterns. No `unsafe` blocks
bypass ownership checking.

### Pinned compiler lowering for text prefixes

A direct imported addressed-slice return compiled code that escaped local
storage and moved its source while the returned reference was live. A named
lifetime view rejected the escape, but still failed to reject the source move.
The public API therefore returns an independently owned bounded prefix from
an explicitly borrowed source. This avoids exposing an unchecked loan.
The caller can safely move the original after copying the prefix. Negative
checks still require rejection of direct live borrows and moved native owners.
This is a deliberate ownership representation change, not disabled checking.

## Remaining native contracts

Unavailable operations are typed fields of `Host`. Required operations return
a missing-adapter error rather than claiming native work succeeded. Optional
buffer-range conversion returns absence and invokes the source fallback.

| Adapter | Responsibility |
| --- | --- |
| `acquire_target` | Resolve a multibuffer anchor and retain its buffer entity |
| `semantics`, `document_links` | Start optional native requests |
| `schedule` | Schedule the requested timer and route its exact token |
| `project_languages` | Read the registry from the retained inlay project after its delay |
| `markdown`, `observe` | Construct Markdown entities and retain subscriptions |
| `diagnostic` | Render the selected diagnostic group |
| `build_debugger`, `debugger_facts`, `debugger_action` | Construct/query debugger views and route navigation |
| `is_invisible` | Supply display-map Unicode classification |
| `to_multibuffer_range` | Convert buffer anchors through the current snapshot |
| `to_display_point`, `move_display_rows` | Project and clamp visible positions |
| `apply_effect` | Apply highlights, URL opening, selections, notify and refresh |
| `open_file` | Open without changing visibility and return its task handle |

`BufferSnapshot` is a native snapshot contract: text is UTF-8, and buffer
identities, anchor positions, syntax-ancestor spans, language-specific
word/punctuation spans and diagnostics describe that same snapshot. Hosts
refresh snapshots when native buffers change. The port chooses the most
specific syntax span. The supplied word/punctuation spans preserve the
external language classifier rather than substituting an ASCII word matcher.

`RenderPopover` contains the source's construction choices, retained content,
themes, dimensions, overflow and scrollbar policy, copy controls, bounds
callbacks and mouse/link callbacks. A GPUI adapter materializes the plan.
The module does not itself open a native editor window.

Markdown combination uses the original 100,000-byte limit, Unicode trimming,
code-language sanitization, enclosing fences longer than any body backtick
run, and balanced truncated fences. File links decode percent escapes once
and retain raw fragments. Ruby-style fragments select the first nonzero line.

## Validation commands

`V_COMPILER=/absolute/path/to/v_ownership scripts/test_hoverpopover.sh` runs
focused behavior and lifetime checks.
`V_COMPILER=/absolute/path/to/v_ownership python3 scripts/check_hoverpopover_ownership.py`
checks rejected moves, active borrows and reused completion arrays, with a
positive clone/borrow control.
Full-module builds use `-ownership -enable-globals -nocache -no-parallel
-no-skip-unused -shared`. The batch validation record contains final results.
