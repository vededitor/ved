# Semantic-token translation and native adapter contracts

This module translates rank 92, `crates/editor/src/semantic_tokens.rs`, from Zed commit `1ee5d079e0c70319134f3579db345be210b808bb`. Production lines 1–507 contain 13 bodies, three comments, eight macro sites, 43 closure sites and one separate async block. The `#[cfg(test)]` task accessor and trailing Rust test module are explicitly excluded. The nested borrowed closure at line 85 is included in the closure ledger. The editor crate license is GPL-3.0-or-later; source and Cargo Git blob/SHA256 identities are recorded in `semantic_tokens_upstream.json`.

The port compiles all selected production bodies with the real V ownership compiler. It provides an independently testable editor semantic-token component. Its host must connect the missing GPUI, project, LSP, text, theme and standard-library leaves to real implementations. The default host callbacks return explicit missing-adapter errors; the port never converts an absent integration into a successful request.

## Owned values and callback context

`Native` is an actual `sync.arc.Arc[NativeCore]`, with a native resource kind, diagnostic ID and exactly-once final-release callback. `WeakNative` is the corresponding real weak reference. IDs and function pointers do not retain resources by themselves. `new_native` creates a control block; `clone_native`, `downgrade_native` and `upgrade_native` implement strong and weak ownership. `retain_native` consumes its child input and attaches a parent owner to shared storage inside the **original** control block, preserving existing weak identity. The returned independently retained handle replaces the consumed input.

`Host.owner` must own a service context that keeps `Host.request`, `Host.color` and all resulting resource release callbacks valid. `call` attaches that service to every returned handle, buffer owner, stylizer owner and theme owner. `new_editor` attaches it to the editor, project and provider captures. Native final release executes before the service parent is released. Parent owners are drained while retained clones keep them live, and final parent cleanup runs outside the parent-state lock. Producers must attach any further dependencies their resources need, such as a query receiver that retains its provider; the generic dispatch layer deliberately does not turn weak editor/project targets into strong dependencies.

`Editor` owns configuration, cache, a COW highlight map, its entity lease, provider/project leases and its Host. Each unique `RefreshTask` owns provider/Host captures, buffer captures, timer/query receivers and invalidation IDs, while editor and project targets are weak. Cancellation drops pending receivers and captures before its Host. An escaped highlight snapshot owns independent highlight values and an interner lease; it keeps the service context alive after its editor dies. The behavior and positive ownership controls verify this with real Arc/Weak expiration and final-release counts.

The source `Arc<HashMap<...>>` becomes `HighlightMap`, backed by a real Arc and shared map storage. A unique map can clear in place; a shared map is replaced. Insert/remove clone the map only when shared. Values retain Arc-backed highlight sets and native interner ownership. Immutable `editor_highlights` snapshots therefore remain valid across later clear/insert/remove operations.

## Host operations

The typed `Request.op` tag selects the following contracts. Borrowed requests are valid only for the callback invocation; a native operation that stores a capture must retain an owned clone. Replies own their returned values. A single-handle operation returns exactly one native owner, and optional lookups use zero-or-one owner arrays. `Reply.state == pending` is meaningful only for timer and query polling.

| Operation | Required arguments and reply | Native or sibling boundary |
| --- | --- | --- |
| `global_rules` | Return an independently owned `Rules` snapshot. | Global project settings, preserving ordered rules. |
| `all_buffers`, `visible_buffers` | Editor owner → owned buffer sequence in source iterator order. | MultiBuffer enumeration and editor visibility. |
| `lookup_buffer` | Editor owner and nonzero remote `buffer_id` → zero or one owned `Buffer`. | MultiBuffer lookup. |
| `buffer_info` | Buffer owner/id → enabled language setting, registered state and LSP relevance. | Editor registration, file relevance and language settings. The snapshot's version/language fields are descriptive; delayed version/language reads use separate operations. |
| `buffer_version` | Buffer owner/id → complete `Version.values` vector. | The current `clock::Global` snapshot; never a scalar revision. |
| `buffer_language` | Buffer owner/id → optional owned language name in `Reply.text`. | Current buffer language, queried after receiving tokens. |
| `supports_tokens` | Provider and buffer owners → `bool_value`. | Provider capability query. Every buffer is queried even after an earlier true result. |
| `collection_order` | Collection kind, mutation IDs/operations and exact-size hint → ordered live IDs. | Pinned Rust collection iteration only; local V code has already made every filtering and state decision. See below. |
| `start_timer` | `duration_ms == 50` → owned timer. | Background executor timer, created on the first foreground task poll. |
| `poll_timer` | Timer owner → pending or ready. | Timer readiness; no artificial completion. |
| `begin_editor_update` | Upgraded editor owner; text `launch` or `apply` → `bool_value`. | GPUI entity/App update availability. False models the source `.update(...).ok()` failure. |
| `semantic_tokens` | Provider and buffer owners/id → `available == false`, or exactly one owned query receiver. | Provider `Option<Task<Result<BufferSemanticTokens>>>`. All available requests are created before any receiver is polled. |
| `poll_tokens` | Receiver owner/buffer id → pending, or owned token result. | On ready: `failed` and contextual `error_text`, or `Tokens.present` with zero or more server entries. Missing tokens and a present empty map are different results. |
| `multi_buffer_snapshot` | Editor owner → one owned snapshot. | The one shared text snapshot for a nonempty completed result batch. |
| `ordered_adapters` | Project owner and present language name → ordered adapter names. | LanguageRegistry adapter configuration; no call for absent language. |
| `adapter_for_server` | Project owner/server id → optional adapter name. | LspStore server-to-adapter lookup. |
| `get_stylizer` | Project owner/server id/optional language → zero or one owned stylizer snapshot. | LspStore stylizer creation/lookup. Rule lists and modifier-name masks must preserve the pinned stylizer's exact values; keys are unique. |
| `syntax_theme` | Return owned `Theme` snapshot and any necessary native owners. | Current active syntax theme, read for each server after a stylizer exists. |
| `new_interner` | Return one owned empty interner. | `HighlightStyleInterner::default`, once per applied buffer, including present empty maps. |
| `intern_style` | Interner owner and full `HighlightStyle` → index. | Exact pinned `IndexSet` insertion/index behavior and Eq/Hash contract, narrowed to u32 locally. |
| `visible_anchors` | Snapshot owner and flattened start/end text anchors → ordered optional multibuffer anchors. | `text_anchors_to_visible_anchors`; complete TextAnchor/Anchor payloads are retained. |
| `anchor_compare` | Snapshot owner and two multibuffer anchors → negative/zero/positive comparison. | Snapshot-dependent `Anchor::cmp`. |
| `notify` | Editor owner. | GPUI notification. |
| `log_fetch_error` | Buffer id and complete contextual error text. | Native formatting/logging of `Failed to fetch semantic tokens for buffer {buffer_id:?}: {e:#}`; preserve pinned BufferId Debug and alternate error display. |

`Host.color` maps a copied `Rgba` into the pinned GPUI `Hsla` conversion. This keeps exact float arithmetic at its genuine sibling boundary. The test implementation deliberately supplies simple deterministic values to test local precedence without substituting them for the real integration.

## Exact collection and value contracts

`Tokens.servers` owns each server's token array **in the original Rust map iteration order**, with unique server IDs. This ordering can be observable when sorted highlights have equal start positions and equal narrowed precedences. The V merge sort is stable: equal keys keep that server/token iteration order. The host must not sort or reorder the reply before handing it to V.

Local cache/highlight/query maps use ordered V entry arrays for ownership-safe mutation. To reproduce the pinned Rust map/set iteration order, `collection_order` supplies the missing standard-library primitive. The request `ids` and `operations` arrays have equal length: 0 inserts/updates a key, 1 removes it, and 2 clears/drains while retaining capacity (the corresponding ID is ignored). Replay from the default empty collection using the pinned `collections::HashMap` type. `fetched_hash_map` and `highlights_hash_map` carry complete mutation histories; COW clones preserve the existing layout/history. A shared clear resets the history because the source allocates a fresh map. `query_hash_map_collect` describes the insertion stream after the source's filters, including repeated IDs whose last value wins. It uses the source collect operation's non-exact filtered-iterator size hint. `invalidation_hash_set_extend_exact` uses a fresh pinned HashSet and extends it from the ordered drained map keys with exact length `capacity_hint`.

The adapter returns only ordering; V validates that it neither adds nor drops a key and rejects duplicates. Empty live key sets return locally. Deterministic tests provide both forward and reverse legal fixture orders to prove that local code follows the supplied order. They do not claim to implement the pinned Rust hash table internally. Replaying mutation histories costs time proportional to history length and retains that metadata; entry-array lookup/filter/deduplication is linear. These are documented performance differences from the source hash maps, while stable sorting remains O(n log n). A future native collection owner may replace the history bridge without changing its required ordering semantics.

`Version` reproduces `clock::Global.values`: `changed_since` is true if the vector is longer or any zipped left component exceeds the corresponding right component. It is not lexicographic or scalar ordering. `Rules` reproduce ordered Rust equality, including active optional payloads and ordinary f32 RGBA equality. `HighlightStyle` retains all fields, including `fade_out`; token conversion leaves fade-out at its default. The interner must implement the pinned Hsla total-order/bit-sensitive equality and Hash, optional decorations and all other style fields exactly. It must not replace that native definition with V aggregate equality. The focused fixture's simple style equality is restricted to its ordinary finite-valued test data.

Server IDs use u64 on the supported 64-bit target, matching Rust `usize`. Configured precedence is `(maximum_present_server_id + 1) + first_configured_adapter_index`, with source-width wrapping and final u32 narrowing. Unconfigured servers retain their server IDs before narrowing. TextAnchor carries timestamp replica/value, offset, bias and optional-buffer-ID sentinel; valid nonzero buffer IDs match Rust's domain. Anchor carries Min/Excerpt/Max, path index and optional diff-base anchor; snapshot ordering stays native.

## Refresh and style behavior preserved locally

Disabled editor/LSP state clears fetched versions and highlights, cancels the prior task and notifies. A server refresh drains fetched versions before a missing provider/project early return, and that early return preserves the old task. Explicit buffer IDs bypass only the visible-buffer LSP relevance filter. Registration and language settings still apply. Hidden enabled buffers retain existing highlights.

Version reads occur after the timer. All query tasks are launched before join polling, and results are applied in query-map order even when they become ready out of order. Captured invalidations apply before the empty-result check; an empty result batch has no final notification. An error logs and preserves cache/highlights. Missing tokens clear only highlights. A present empty map is a valid cache/highlight update. A stale result is skipped using the full vector clock. Cache insertion happens before weak project upgrade; failed upgrade exits the entire apply callback without notifying. These orders are represented by `refresh.v`, not delegated to a host algorithm.

Rules apply in source order. The last rule can disable highlighting when it defines no style and all its required modifiers match. For each field, an explicit rule value precedes the first named theme style that exists, which precedes the accumulated value. The explicit foreground is applied before inherited decoration colors. `InheritForeground(false)` still creates an active one-pixel decoration with no color. Underline is non-wavy. Unknown required modifiers fail the filter. No matching rule can still yield a default highlight when the last rule is not disabling.

Modifier-name lookups borrow `&string`, matching the Rust rule iterator's borrowed modifier names. They do not consume or clone a caller's owned string. The ownership positive control reuses an explicitly owned modifier name after both matching and nonmatching queries. All three original precedence comments also remain directly beside the translated configured-base calculation, with the comment ledger identifying `server_precedences` as their implementation site.

The source generic iterator is immediately extended into a vector by its only caller. V keeps all token/stylizer/theme/snapshot/interner borrows inside that synchronous conversion call, pairs anchors two at a time, zips only the available pairs with tokens, skips missing anchors/styles, interns in order and returns owned highlights. A trailing odd anchor and excess tokens are ignored exactly as the source tuple/zip pipeline does.

## Reproduction

Use the pinned unchanged V ownership compiler identified in `semantic_tokens_revalidation.json`; the original measurements remain in the historical `semantic_tokens_validation.json`. Set `V_COMPILER` to its path, and use a writable `TMPDIR` such as `$PWD/build/tmp`.

```sh
python3 scripts/record_semantic_tokens_translation.py ../upstream/crates/editor/src/semantic_tokens.rs
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -no-skip-unused -shared \
  -path "$PWD|@vlib|@vmodules" -o build/semantic_tokens/libsemantictokens.so semantictokens
bash scripts/test_semantic_tokens.sh
bash scripts/check_semantic_tokens_ownership.sh
bash scripts/sanitize_ranks_88_90_92.sh semantictokens
```

The behavior fixture exercises state transitions, error/None/empty cases, vector clocks, source ordering, cancellation, project expiry, rule conversion, anchor pairing, stable sorting, COW and escaped owners. Six negative ownership fixtures require rejection at the exact intended file/line/column; a positive fixture compiles and executes real clone/borrow/weak/context behavior. GCC AddressSanitizer checks invalid accesses/frees with `-gc none`, and the runner rejects guarded duplicate-free diagnostics as well. Native acquisition/release counts independently verify resource finalization. This is not a general heap allocation leak audit or a live LSP/GPUI integration test.
