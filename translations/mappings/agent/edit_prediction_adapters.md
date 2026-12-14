# Edit prediction: local behavior and host adapters

This module translates the complete production scope of
[`crates/edit_prediction/src/edit_prediction.rs`](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/edit_prediction/src/edit_prediction.rs)
at Zed `1ee5d079e0c70319134f3579db345be210b808bb`. The exact source has 3,640 lines,
100 production function bodies, one excluded `cfg(test)` Deref helper, 66 indexed
comments, and 39 production macros. The `cli-support` recent-path setter is
included. The external `edit_prediction_tests` module is a declaration rather
than an inline test body. The source map records the excluded helper explicitly.

The module requires V ownership mode. It builds independently and its pure
history, policy, wire-format, scheduling and continuation logic executes without
a running editor. Native project/text services and sibling prediction providers
are supplied through `NativeApi`. A missing operation returns a named error, or
panics for a source operation whose signature cannot return an error. Missing
services never synthesize successful predictions or successful transport work.

## Executable local behavior

`history.v` preserves version continuity, source-sensitive coalescing, the
eight-line distance rules, pause splitting, old-range reconstruction with
checked versus saturating arithmetic, three-line diff context, the 6,144-byte
context limit, rename-only events, future-history boundaries and the four-event
sample cap. Recent/navigation cursor positions are UTF-8 byte offsets. A
matching recent path is removed even when its replacement supplies a cursor;
only an absent replacement cursor inherits the old offset.

`projects.v` and `changes.v` preserve registration idempotence, subscriptions,
project/buffer/worktree release handling, weak file-context lookup, git-history
loading and retry after failure, context/debug metadata, active-entry tracking,
locality filtering, and capture updates before remote-edit filtering. Range
overlap is strict, as in the pinned `text::AnchorRangeExt`: merely touching
ranges do not extend capture quietness. License decisions query the live
`LicenseDetectionWatcher` adapter each time; they do not reuse the registration
snapshot. Private or nonlocal files fail the collection check independently of
license status.

`requests.v` makes cloud credential/subscription/backoff decisions, assembles
history and related context, computes diagnostic bounds, applies the staff
repository exception, checks organization/user collection policy, chooses jump
context, and selects Zeta/FIM/Sweep/Mercury. Provider-specific prompt generation,
interpolation and inference belong to their original sibling modules and remain
typed operations. `ModelInput` is a structured owning capture rather than a
callback that decides these policies.

`predictions.v` owns debounce and same-entity throttle phases, enqueue-time
duplicate checks, acceptance tracking, the provider-specific pending limits,
replacement of the newest pending request on overflow, completion ordering,
rating eligibility, and rejection of canceled/replaced/nonpreferred results.
The native executor calls `poll_store` after events, deadlines, or task wakeups;
it does not implement the state transitions.

`rejections.v` preserves biased ready-message selection, the half-capacity
threshold, fifteen-second debounce, newest capped suffix, organization from
the triggering message, and failed-batch retention. Failure alone does not
create another retry. `settlement.v` checks TTL before quietness, limits editable
regions to 4,096 bytes, records the pending history event, groups by optional
organization, waits for sample context, and submits chunks of 32. Failed
sample context removes sample data while retaining metrics. Submission failures
are logged and later chunks continue.

`wire.v` implements the source-owned serialization rules, including PascalCase
rejection reason values, optional-field omission, explicit nulls for settled
`example` and `model_version`, flattened kept-byte metrics, byte ranges,
navigation history, feedback fields, and saturated settled latency. Rejection
latency retains the full Rust `Duration::as_millis()` range as an exact decimal
number. V3/V4 inputs are serialized foreign prompt objects and remain flattened;
the wrapper does not introduce an `input` key.

## Typed external operations

| Adapter group | Required host behavior |
| --- | --- |
| Native resources and subscriptions | Return retained `NativeHandle` leases. Final release must cancel or release the represented resource exactly once. Route typed project/buffer/worktree/user/workspace events to the corresponding free handler. Detached subscription leases live with the host application. |
| Project and buffer snapshots | Return an owning `ProjectSnapshot`/`Buffer`, retaining any native snapshot backing. `ProjectPath.path` and file paths are already validated native relative/full paths; their representation must preserve the host's path identity and encoding conventions. |
| Text operations | The imported `bufferdiff.TextApi` supplies actual CRDT anchor creation, resolution, ordering and versioned edits. Point columns and cursor offsets count UTF-8 bytes. The immutable local text adapter is valid only for a single version and deliberately refuses cross-version edit queries. |
| Diff and syntax services | Supply `language::unified_diff_with_offsets`, syntactic locality expansion, prediction interpolation and preview-region extraction, Tree-sitter error counts, and `metrics::compute_kept_rate`. Range projection, limits, filters and caller ordering remain local. |
| Related files and license watchers | Return `RelatedExcerptStore` results and the watcher's current boolean. The module performs the active-file/history/related-file conjunction and the staff-repository exception itself. |
| Git history | Start and poll `TaskKind.git_history` with repository, repository-relative path and commit limit 100. A ready response preserves the returned ordering; the module chooses its final file-set result or an empty default. Failure remains retryable. |
| Editable/captured context | Start typed owning context requests. `capture_context` returns zero or one ticket, preserving the sibling function's optional task result. Pending and failed tasks remain distinguishable. Shared context tasks cache their first terminal result. |
| Prediction providers | `TaskKind.prediction` receives the selected model, complete `ModelInput`, optional collection task and prompt boundary, repository URL, credentials and cloud configuration. Return zero or one prediction result. Provider code may call `enqueue_settled_prediction` when its original sibling implementation would do so. The adapter must retain its captures until completion/cancellation. |
| Copilot | Allocate a language-server ID only after AI is enabled, the project has no existing Copilot and a node runtime exists. `CopilotRequest` carries the project, filesystem and node-runtime owners into native creation. |
| HTTP and authentication | `authenticate` and transport model the existing client's authenticated-LLM service. A ready `retry_token` is an externally decided authentication retry, not an HTTP-status guess. The local task rebuilds the authorization header while preserving URL, UUID, compressed body and request metadata. The transport owns asynchronous body reads and reports body-read errors separately. |
| HTTP codecs and compression | Supply strict foreign response deserialization, client usage-header parsing, UUID v4 and zstd level 3. `process_api_response` implements version gating, successful versus failed status behavior, UTF-8 body validation, error precedence and the typed timeout. Experiment list JSON decoding is local. |
| Persistence and UI effects | Supply key-value reads, settings writes, notification/telemetry effects, onboarding and external feedback submission. User-store callbacks call `handle_user_store_event`; only private user-info updates trigger the free-plan notice. The native notice's Upgrade callback invokes `free_plan_notice_upgrade_clicked`, and it has no suppress button. |

`HttpResponse.status_debug` preserves the original HTTP library's debug status
format when a host requires exact error text. The fallback is the numeric code.
`DecodedResponse` carries the foreign response kind and serialized/decoded result
representation; its native codec must enforce the original response schema.
Authentication retry policy, token refresh and remote networking are external
client operations. No deterministic test performs a real external request.

## Ownership and executor handoff

`NativeHandle` and `WeakHandle` contain actual `sync.arc.Arc`/`Weak` ownership.
The numeric ID is a routing key, not the resource owner. Persistent project
state stores weak project references. Pending request continuations retain the
strong project/buffer captures that Rust's `async move` owns. File contexts use
shared state behind an Arc and weak lookup entries; their final drop clears
owned descendants under the lock. Shared task clones retain a single task and
its cached terminal result.

The host serializes `EditPredictionStore` mutation like a GPUI context.
`StoreRef` provides locked shared access through `store_update`. Native async
work is represented by tickets and polling, with `pending`, `ready`, and
`failed` replies. A pending result never becomes a fabricated empty success.
Timer inputs are monotonic nanoseconds supplied by the executor; the host must
schedule the next wake at the task/worker deadline.

Before the GPUI release adapter destroys a store, it calls
`detach_store_background`. The returned `DetachedWork` belongs to the executor,
and `poll_detached_work` drives it independently. It contains the rejection
receiver, already detached settled batches, feedback submissions, and tracked
canceled prediction continuations. An already started canceled provider task
survives the store and is polled through completion. A canceled task still
waiting for debounce/throttle retains its captures until that wait ends, then
skips the unavailable weak store update. Completion after release does not
install a prediction or send a cancellation rejection through a dead store.
Uncanceled pending tasks remain store-owned and are canceled when it is dropped.

The host must perform this executor handoff as part of entity release; dropping
the bare data record without that integration intentionally destroys its owned
work. This is the explicit boundary for GPUI's external executor rather than a
new background thread or hidden global runtime.

## Representation changes and limits

Identity maps and deques use owning arrays with linear lookup. Their ordering
and state changes match the source; hash-map cross-project/organization order
is unspecified upstream and the V port processes insertion order. Linear
lookup and retained snapshots trade performance for transparent ownership in
the pinned compiler. Optional owner values use zero-or-one arrays; public
setters validate cardinality where applicable. Copy-only options retain normal
V Option values.

The semantic-version implementation follows the pinned Rust semver 1.0.28
`Version` total order, including build metadata. Its numeric identifiers are
compared without narrowing to V's signed integer range. The comparison includes
numeric build-component magnitude, leading-zero length and later components.
The source of those supplemental ordering rules is the project's
[official implementation](https://docs.rs/semver/1.0.28/src/semver/impls.rs.html),
licensed MIT OR Apache-2.0.

This is a compiled production module with explicit native boundaries. It is not
a running Zed application or a provider integration. See the source map,
comment ledger, ownership validation and final validation records for the
precise coverage and commands.
