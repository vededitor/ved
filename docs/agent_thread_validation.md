# Rank 17: Agent thread validation

Validated on **2026-11-29**. The frozen production module passes ownership checking and compiles as a native shared library. All **107 native regression tests** also compile and pass, with **zero errors, warnings or notices** across these gates. The complete source-entry and comment checks pass.

## Source coverage

The input is `crates/agent/src/thread.rs` at Zed commit `1ee5d079e0c70319134f3579db345be210b808bb`, ranked seventeenth in the pinned `top50.txt`. The complete source contains **409,350 bytes and 10,577 lines**. Its SHA-256 is:

```text
ab7f2f096b7bcecdb76a350926eccd04caf14ed786c6dc5dfa89347ddae524ca
```

The production section occupies lines **1–7345**, totaling **283,863 bytes**. The source inventory identifies **271 production function bodies and 20 bodyless interface declarations**. All 291 production entries have V destinations in the [translation map](agent_thread_translation_map.json). Eighteen test or test-support helpers and the final inline Rust test module are excluded under the repository's source-scope policy.

All **569 source comments** are preserved exactly in `agentthread/source_comments.v`, with source-line markers checked against the [comment ledger](agent_thread_comment_preservation.json). The inventory, map and comment checks are independent of the runtime tests. A separate [constructor audit](agent_thread_constructor_audit.json) enumerates every one of the Rust `Thread` structure's **43 fields** across normal construction, database restoration and subagent construction.

The translation has **23 production V files**, including its indexed comment ledger, and four native regression suites. The three prompt files are the exact pinned upstream title, detailed-summary and compaction templates. Module-local functions wrap their embedded bytes so the same defaults compile both within the module and when imported by another V module.

## Compiler and reproducible gates

The compiler is V **0.5.2**, pinned to commit `7fc0a72b4dedc8855ccb539f41831ba0ecb49a76`, with the repository's existing preallocation map-rehash patch. No compiler source or ownership rule was changed for this port. Every production check and native regression compilation uses:

```text
-ownership -enable-globals -nocache -no-parallel
```

From the repository root, reproduce the gates with the pinned ownership compiler:

```sh
python3 scripts/record_agent_thread_translation.py /path/to/pinned/thread.rs
python3 scripts/check_translation.py

/absolute/path/to/v_ownership -ownership -enable-globals -nocache -no-parallel \
  -check -shared agentthread

/absolute/path/to/v_ownership -ownership -enable-globals -nocache -no-parallel \
  -shared -o build/libagentthread.so agentthread

V_COMPILER=/absolute/path/to/v_ownership ./scripts/test_agentthread.sh
```

Set `TMPDIR` to a writable directory and `VMODULES` to the installed module cache when required by the local compiler installation. `test_agentthread.sh` compiles each actual `_test.v` source into a native executable and then runs it. It avoids the pinned compiler's `v test` driver, which does not pass its own ownership check. A successful test compile includes the complete production module; runtime assertions exercise the translated entry points and continuations.

## Native behavior covered

| Suite | Tests | Principal behavior |
| --- | ---: | --- |
| `execution_regression_test.v` | 32 | Real pending completions; streaming and final tool input; provider-release barriers; observed tool-completion order; cancellation and detached turns; frozen message ownership; retry timers; refusal and model fallback; Unicode compaction; local versus provider errors; stale or dead owners; saved snapshots; replay |
| `permission_regression_test.v` | 28 | Permission choices and labels; shell and pattern dependencies; response/settings races; cancellation; closed channels; callback ownership; elicitation; shared sandbox grants; persistent patterns; fallback grants; generation-checked weak owners; scoped tool and diff identities |
| `thread_regression_test.v` | 28 | Message/request conversion; context ordering; large JSON integers; UTF-8 history budgets; exact threshold arithmetic; token accounting; constructors and restoration; settings patches; tool filters and gates; cached terminal directory identity; structured permission outcomes; snapshot persistence |
| `titles_regression_test.v` | 19 | Shared detailed summaries; first-line and CRLF behavior; temperature overrides; native stream disposal; `FnOnce` callback consumption; manual title changes; pending cancellation; completed shared-result retention; dead and stale generations; repeated immutable polling |
| **Total** | **107** | Native execution of source-local logic using explicit, typed dependency fixtures |

The tests check outcomes and ordering at the native boundaries. They require an explicit provider EOF or release acknowledgment, a real tool result, an actual retry timer completion, or the relevant typed host response before a pending operation can finish. Missing dependencies are exercised as errors rather than successful empty values.

### Ownership and lifetime findings resolved

Native execution exposed consuming reads of options in mutable owners that a syntax-only check could not reveal. Pending-message polling, unchanged-title assignment, the sandbox terminal directory cache, default-model restoration and permission-stream construction now obtain snapshots through immutable borrows before mutation. Repeated reads and restoration preserve the canonical value, while explicit take/clear paths still consume it as intended.

Title and summary tasks now release native streams on all terminal paths. Unused callbacks are released, successful callbacks run once, manual title replacement removes an unstarted request, and clearing an unfinished summary cancels its stream. A completed shared summary remains available to external pollers after `clear_summary` or final owner release. Weak permission streams carry generations, so reopening a persisted thread ID cannot revive an old weak reference.

An independent review of the execution state machine found three ordering defects that were corrected and covered by focused regressions:

- A failed compaction could previously accept late terminal text and become successful. Finished-stream guarding now precedes compaction dispatch; release continuation retains the original error.
- An automatic compaction that produced only whitespace could previously enter the provider retry path. The local empty-summary error now fails immediately, matching the Rust error type and branch.
- Tool results completed while the provider stream was still open could previously be applied in start order. Ready results retain their observed completion sequence and are drained in that sequence after provider release.

Other parity checks preserve Rust Unicode whitespace trimming, full-width unsigned token thresholds, model-specific temperature overrides, exact source feature gates, image length semantics and the externally tagged serialized tool-error content.

## Evidence and limits

The [machine-readable validation record](agent_thread_validation.json) records the exact compiler, commands, file hashes, executable hashes and all test names after the final native run. The [upstream provenance](agent_thread_upstream.json) records the source commit, byte hash, Git blob and supplemental imported type references. The repository root separately validates the combined application before publication.

Function maps demonstrate complete source-entry coverage; they are not a proof of behavioral equivalence. The native regressions exercise translated logic and ownership using typed fixtures. They do not run a live language-model provider, GPUI application, sandbox process, database or external tool. Those services remain explicit result-bearing boundaries described in the [adapter guide](agent_thread_adapters.md). Production integration must dispatch the requested work, retain its native identity, and deliver actual completion or failure through the documented continuation APIs.

The implementation uses ordinary checked ownership, owned canonical contexts, independent cloned snapshots, typed interfaces and stable registry IDs. It contains no `unsafe` ownership bypass.
