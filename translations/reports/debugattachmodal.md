# Debugger attach modal translation

This module translates rank 807, `crates/debugger_ui/src/attach_modal.rs`, at Zed revision `1ee5d079e0c70319134f3579db345be210b808bb`. The source map covers all 15 production functions. The two `cfg(test)` helper functions are excluded from production coverage. The Rust file contains no comment tokens.

## Process discovery and matching

Local discovery requests only process data, disables task refresh, always refreshes command lines, applies the pinned `utilpaths` OS-lossy conversion, and stably sorts candidates by name. Remote discovery is an owned deferred task; it requests the symbolic `REMOTE_SERVER_PROJECT_ID` through the typed RPC boundary, treats RPC failure as an empty response, and sorts the resulting candidates. No local process scan is substituted for a remote error.

Construction creates an initially empty picker, applies embedded mode when requested, owns its dismissal subscription, and schedules process loading. Completion updates the candidate snapshot and refreshes the picker. Delayed work carries a native registry key and generation; it never captures a pointer to stack-owned modal state. A released or replaced target is rejected, and the load task's detached error path logs that failure.

Matching is split into owned task stages so a native executor can preserve the original await boundaries. `MatchesTask.prepare` reads the candidate snapshot when the queued task starts. `MatchRequest.run` builds each exact `command + PID + name` string and calls the external fuzzy matcher with both boolean options enabled, a 100-result limit and default cancellation state. `MatchedProcesses.apply` ignores a dead target, replaces matches and resets/clamps selection. It does not implement a substitute fuzzy algorithm.

## Confirmation, rendering and lifetime

PID resolution emits dismissal before sending, converts `u32` PIDs to `i32` with the original wrap behavior, and takes its sender once. Dismissal resets selection, sends `None` before emitting, and cannot send twice. The optional sender uses an owned zero-or-one container so taking it transfers the resource exactly once.

Attach confirmation handles invalid selection, the launch-configuration diagnostic, missing workspace/panel, missing adapter and failed configuration conversion in the same order as Rust. The definition is cloned into an owned task. Session start receives default options and two absent optional parameters. Dismissal still follows a failed panel update, while conversion failure returns without dismissing.

Native panel, adapter, remote-client and rendered-picker references retain `sync.arc.Arc` leases; their release callback runs on the final owner. The subscription and one-shot sender have `Drop` cleanup. Weak registry keys do not extend entity lifetime. Native lookup absence is represented by empty handle containers, and the optional remote client by a checked zero-or-one container. This keeps resource-bearing option extraction explicit and avoids relying on partial option moves in the current V compiler.

The complete row request includes identifier, inset/sparse styling, selection, name/PID label, command tooltip and the small muted label that skips the executable argument. Modal rendering retains the key context, focus handle and shared picker lease. Source-local logic is executable; `Platform`, `ProcessBackend`, `Matcher` and `Renderer` expose the missing native modules with explicit failures.

The host contract for scheduled work is concrete: queue the owned job, resolve its weak target at the appropriate stage, execute the supplied local methods, and forward native refresh/dismiss/notify operations. `create_uniform_picker` also installs the dismissal subscription whose callback calls `AttachModal.picker_dismissed`. A host must not reuse a native identifier with the same generation.

## Validation

Nine behavior groups cover local/remote discovery, stable ties and lossy bytes, task timing, stale targets, fuzzy arguments, selection bounds, one-shot send ordering, signed conversion, all attach early returns, owned configuration capture, session defaults, row rendering and missing adapters. Two imported public-API rejection fixtures reuse consumed intent/query values; the positive control keeps independent shared candidate/placeholder owners.

Run `scripts/validate_after800_batch1.py build/upstream --module debugattachmodal --sanitizers` with the latest managed compiler. The receipt records actual production, behavior, ownership and sanitizer outcomes; OS process enumeration, RPC, fuzzy matching and native debugger sessions remain explicit external adapters.
