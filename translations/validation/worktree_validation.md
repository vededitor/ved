# Worktree validation

The rank-26 production translation is frozen. Its exact compiler/source/hash
record is [worktree_validation.json](worktree_validation.json).

| Gate | Result |
| --- | --- |
| Pinned source identity | Exact SHA-256 `255cf2536074853b86fb2bde3b31abc9dfb35697a9676de57c0a65727059e274`; commit `1ee5d079e0c70319134f3579db345be210b808bb`. |
| Production inventory | All 304 production bodies mapped; 14 test-only entries excluded. |
| Comment preservation | All 450 comments preserved in source order with exact text and destination markers. |
| Production boundary | Lines 1–7915; 294,495 production bytes; post-test sections explicitly considered. |
| Formatting | Ordinary V formatter passed over all module V files. |
| Ownership compilation | Exit 0; no errors, warnings or notices. |
| Native build | Passed with ownership enabled; no errors, warnings or notices. Exact command, input hashes and artifact hash are in the JSON/build record. |
| Tests | No tests or test-only helpers translated, created or run. |

The preliminary declaration check used:

```sh
v_ownership_serial -ownership -enable-globals -nocache -no-parallel \
  -message-limit 1000 -check -shared worktree
```

This uses the repository's V 0.5.2 `7fc0a72` toolchain with the existing allocator
and serial generic-check patches. The ordinary compiler is used for formatting.
The source recorder is reproducible against the pinned checkout:

```sh
python3 scripts/record_worktree_translation.py \
  /path/to/zed/crates/worktree/src/worktree.rs
```

The common checker verifies the function map, production/test classification,
production sections and exact comments independently of the recorder.

The source review resolved scanner queue/timer interleaving, native path order
and fallback, ignore/repository discovery behavior, owned native resources,
shared File lifetimes, background future captures, task cancellation,
pre-await state capture, remote observer draining and protocol chunking.
[worktree_adapters.md](worktree_adapters.md) documents the resulting contracts.

Compilation and source audits do not exercise native filesystem, watcher,
encoding, matcher or RPC implementations. The module keeps those operations
explicit and pending until real replies arrive; missing adapters fail instead
of reporting fabricated success. `example_summary()` uses actual local
snapshot/entry code and makes no claim to have performed native I/O.

The final full-module native build and the merged application build both passed
with ownership checking enabled. The combined build required explicit string
copies at four call sites (`new_snapshot`, byte loading, Git metadata lookup,
and ignore-stack lookup); the final native artifact includes those changes.
The production example also exited successfully. See
[batch validation](ranks_26_28_30_validation.md) and the exact
[build record](ranks_26_28_30_build.json), which verifies unchanged source hashes
through the final build and example execution.
