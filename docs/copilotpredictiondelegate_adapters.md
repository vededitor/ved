# Copilot edit prediction delegate

Rank 318 translates all 15 production functions in `crates/copilot/src/copilot_edit_prediction_delegate.rs` at pinned Zed revision `1ee5d079e0c70319134f3579db345be210b808bb`. Lines 1–229 contain no production comment tokens. Inline Rust tests start at line 230 and are outside the ranked production scope.

The module preserves metadata/icons, authorization, refresh state, debounce ordering, first-result selection, UTF-8 prefix/suffix trimming, whitespace-only rejection, edit preview construction, accept/discard, anchor and buffer guards, edit interpolation, and both LSP notification payloads. Notification failures are deliberately ignored as in the source. Empty or rejected refresh results leave the existing pending task and completion state unchanged.

## Native integration

`Host` is a required typed boundary to GPUI, the Copilot client, buffer snapshots/anchors, edit interpolation, the executor, and LSP. It has no successful default stubs. `spawn_refresh` takes ownership of a concrete `RefreshJob`, queues its `run` method, and returns a native task lease whose destruction cancels that task. The executor must not run the job synchronously inside `spawn_refresh`; this matches GPUI spawning. Awaiting adapters run on that executor. `complete_refresh` updates the still-live delegate using `finish_refresh`, which clears the task, replaces the completion, and notifies. `accept_completion` schedules/detaches the imported client's request and logs its failures.

Anchor offsets, validity, UTF-16 conversion, snapshots, preview generation, and interpolation remain imported language-module contracts. These require actual native implementations for editor integration. The V translation calculates trimming itself; Rust Unicode whitespace and UTF-8 byte counts are preserved.

## Ownership

Copilot, buffers, snapshots, previews and native task leases use real `sync.arc.Arc` allocations with an owning `Release` callback. The callback type declares `Drop` and releases its captures; `NativeHandle` calls native release exactly once. `RefreshJob` owns strong Copilot/buffer captures and a `Weak` delegate handle. It cannot retain a closed delegate. Task replacement destroys the previous lease. `active_completion` returns a lifetime-bound borrow. Stored strings and arrays move, while source clones of shared text/preview values clone Arc ownership.

## Validation

Validated with latest unmodified upstream V source revision `929a437f0278ec29a60348bfc04f629b09c28b30` using `build/toolchain/v/v_ownership -ownership -no-parallel -cc gcc -gc none`. All production declarations compile with `-no-skip-unused -shared`. Eight behavior groups pass, including task lease cancellation and dead weak captures. Three ownership fixtures check moved command reuse, an escaping Arc borrow, and the actual `active_completion` API returning a borrow after its delegate drops; the positive Arc control compiles and runs. `RefreshJob.run` explicitly consumes and destroys its captures even on early exit. Test files are compiled directly because invoking `v -ownership test` rebuilds the upstream test runner under ownership and currently triggers errors in that runner.
