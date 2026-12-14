# First ownership translation batch from top400

Ten previously untranslated sources at ranks **201–210** now have frozen V packages, covering **569 production functions or trait declarations, 846 Rust comment tokens, and 143 focused behavior groups**. These totals are derived from the ten `docs/<module>_translation.json` manifests. All ten source packages are published on `main`. The full batch, combined executable, source audit, and ownership controls passed with frozen source and compiler hashes.

| Final evidence | Recorded result |
| --- | --- |
| Published source commit | [`5017fd5`](https://github.com/vlang/zed.v/commit/5017fd5bd5e2d69c4139763229d83f87500fd757); exact files also verified at `5017fd5bd5e2d69c4139763229d83f87500fd757` |
| Combined ten-module executable, normal plus ASan/UBSan | **Passed** in both modes; output `top400 batch1 smoke passed` |
| Ownership controls: 20 required rejections and 10 positive controls, each positive run normally and sanitized | **Passed:** 20 intended rejections, 10 normal positive runs, and 10 ASan/UBSan positive runs |
| Full batch result and frozen-source hash check | **Passed:** ten full production builds, 143 normal groups, 143 ASan/UBSan groups, and frozen hashes; [record](top400_batch1_validation.json) |
| Final published coverage, with exact inspected commit | 196/200 (98.0%) and 213/400 (53.25%) at `5017fd5bd5e2d69c4139763229d83f87500fd757` |

## Sources and scope

Every source is pinned to Zed revision `1ee5d079e0c70319134f3579db345be210b808bb`. At selection baseline `7022f537cce58db143d67424d5172a8852806196`, rank 150 and ranks 151–200 already had primary translations. The next ten sources were absent from both primary source maps and active reservations.

| Rank | V package | Pinned Rust source | Functions | Comments | Behavior groups |
| --- | --- | --- | ---: | ---: | ---: |
| 201 | `linuxsandbox` | `crates/sandbox/src/linux_bubblewrap.rs` | 42 | 269 | 13 |
| 202 | `predictioncli` | `crates/edit_prediction_cli/src/main.rs` | 24 | 65 | 13 |
| 203 | `uiscrollbar` | `crates/ui/src/components/scrollbar.rs` | 102 | 71 | 12 |
| 204 | `acpconnection` | `crates/acp_thread/src/connection.rs` | 106 | 109 | 19 |
| 205 | `devcontainerclient` | `crates/dev_container/src/lib.rs` | 62 | 11 | 19 |
| 206 | `vimsearch` | `crates/vim/src/normal/search.rs` | 15 | 59 | 14 |
| 207 | `openairesponses` | `crates/open_ai/src/responses.rs` | 17 | 25 | 12 |
| 208 | `threadworktreearchive` | `crates/agent_ui/src/thread_worktree_archive.rs` | 17 | 200 | 14 |
| 209 | `commandpalette` | `crates/command_palette/src/command_palette.rs` | 37 | 12 | 14 |
| 210 | `workspacedock` | `crates/workspace/src/dock.rs` | 147 | 25 | 13 |
| **Total** | **10 packages** | | **569** | **846** | **143** |

The manifests record each Git blob, exact production ranges, function-to-V mappings, comment tokens, commands, compiler revision, and validated file hashes. The audit uses the Rust lexer in `scripts/source_inventory.py`, preserving actual comments while excluding string contents. Production sections after inline tests remain included: `predictioncli` covers lines 1–622 and 647–1704, and `acpconnection` also includes lines 1751–1754. Guarded test helpers and inline test modules are excluded explicitly. The audit verifies pinned source identity, complete declared function mappings, target-symbol presence, and comment preservation. Behavioral fidelity is supported separately by source review and focused tests; the mapping counts alone do not establish it.

## Ranking extension and fetched sources

`top400.txt` extends the same pinned ranking algorithm: eligible Rust blobs ordered by byte size descending, then path ascending, with the existing test/fixture exclusions. There are **1,921 eligible sources**. All **400 selected blobs** are locally available and verified for path, byte size, line count, ordering, and recomputed Git blob identity. The original `top 200.txt` remains unchanged, and the top400 header plus first 200 rows is byte-for-byte identical to it.

| Artifact | SHA-256 |
| --- | --- |
| `top400.txt` | `757cddb574ea75aab394f5b1c31c20eac7214255639c2c85f7f1f34bf1af6a62` |
| Original top200 and identical top400 prefix | `8c2ced74e85be1fcec703792b6cf767e1c19ce3cbfb1c7bcc1639244a69b5765` |

The bounded fetch began with 88 of the selected blobs available and supplied the remaining 312. Exactly ranks 201–210 were newly materialized as source worktree files. This is a verified 400-blob inventory, rather than a count of 400 newly downloaded files; an earlier canceled ranking probe may also have cached other Rust objects. `docs/top400_ranking.json` records the partial-fetch recovery and reproducible bounded retrieval method.

## Ownership and imported dependencies

The ports use actual `sync.arc.Arc` and `Weak` allocations, move-only `Owned` values, concrete `Drop` implementations, and explicit apostrophe lifetimes for borrowed handles and views. Unique native resources release through their native callbacks. Async jobs own their captured requests, handles, and cancellation tokens; weak callbacks stop when their target expires. Mutex-backed state has ordinary owned payloads and scoped guards, with the mutex initialized at the final allocation address. Owned slots and in-place cleanup preserve moves across optional, fallible, and callback boundaries without changing the compiler.

The translated V code owns the source-local decisions: sandbox argument and validation policy; CLI provider, batching, resume, output and cleanup flow; scrollbar geometry and events; ACP defaults, permissions, errors and sessions; dev-container modal and OCI workflows; Vim search and replacement; Responses JSON and streaming; worktree archive/restore; command matching/history/dispatch; and dock state, persistence and rendering.

Typed adapters represent imported GPUI, filesystem, Git, database, HTTP, native sandbox, protocol and executor operations. Local continuations select and order those operations. Required unlinked services report missing dependencies according to each adapter contract. Fixtures exercise those boundaries deterministically; live GUI, operating-system sandbox, network-service, and complete-editor integration remain outside these results. Each package documents its contracts in `docs/<module>_adapters.md`.

## Recorded validation and final gates

All ten manifests record passing full production compilation and the **143 groups both normally and under AddressSanitizer plus UndefinedBehaviorSanitizer**. Initial package records retain their actual unmodified V revisions, `e35f54e0b45fc5cfdd5300b29e91a4e329649269` or `acdd8dcec1588a9c2826ee44b5037ace0520e7ca`. The collective run uses **V 0.5.2 acdd8dc**, unmodified revision `acdd8dcec1588a9c2826ee44b5037ace0520e7ca`; all collective gates passed, as recorded above.

The production gate uses:

```sh
v_ownership -ownership -nocache -W -gc none -enable-globals -cc gcc \
  -no-parallel -path "$PWD|@vlib|@vmodules" -no-skip-unused -shared \
  -o build/MODULE.so MODULE
```

Behavior builds keep ownership checking enabled. Sanitized builds add `-g`, `-cflags '-fsanitize=address,undefined -fno-omit-frame-pointer'`, and `-ldflags '-fsanitize=address,undefined'`. Runs use `ASAN_OPTIONS=detect_leaks=0:halt_on_error=1` and `UBSAN_OPTIONS=halt_on_error=1`. Process-wide leak scanning is disabled. Exact allocation/release counters and strong/weak lifetime assertions check fixture-created native owners on exercised completion, cancellation, and error paths. The 20 rejection cases check representative public ownership APIs. Sanitizer success applies to those executions; it does not establish whole-process leak freedom or validate every imported adapter.

The final runner checks source and compiler hashes before reusing completed module gates. It reruns combined imports, source audit and ownership controls. `--allow-pending` can preserve a checkpoint, but cannot mark the batch passed. Ownership negatives require the intended moved-owner or escaping-borrow diagnostic from the specific fixture, compiler exit 1, and no unrelated error; positive controls execute normally and sanitized. A compiler crash or arbitrary compilation failure is rejected as evidence.

## Review corrections

- Independent review covered all 24 CLI, 62 dev-container client, and 37 command-palette production functions. The command-palette review found an observable callback-order mismatch: boxed command actions were cloned before interception/channel creation/link parsing. The corrected implementation follows the Rust order and has an exact callback-order regression. No further concrete local behavior omission was found in these reviews.
- The batch verifier initially treated expected compiler diagnostics embedded in successful ownership-checker JSON as a runtime failure. Only that step now accepts the diagnostic JSON envelope; it still requires a successful checker process and parsed `passed: true`. Ordinary build/runtime diagnostic checks remain strict.
- Resume bookkeeping retains completed module records even when a later attempt stops before revisiting them. Each reused record still requires identical module, compiler source, and compiler binary hashes.
- The combined executable exposed a sandbox launcher borrow whose scope overlapped deferred owner cleanup. The translation now ends that borrow before cleanup; source-local parsing behavior and the normal/sanitized sandbox suites were revalidated.
- Positive ownership controls now run under ASan/UBSan as well as normally, and negative diagnostics are matched to the intended fixture and ownership reason. Cleanup and anonymous-parameter corrections were validated with the unmodified compiler; no compiler patch or downgrade was used.

## Reproduction and evidence

Run `bash scripts/build_top400_batch1.sh` to refresh upstream V and execute the batch gates. A prepared matching compiler can be supplied through `V_COMPILER` and `V_SOURCE_ROOT`; `--resume` requires identical recorded source/compiler hashes. The Rust checkout is selected by `ZED_SOURCE_DIR`.

- `scripts/verify_top400_batch1.py`: full production, normal/sanitized behavior, combined smoke, hashes and ownership orchestration.
- `scripts/audit_top400_batch1.py`: exact pinned function/comment/source audit.
- `scripts/check_top400_batch1_ownership.py`: 20 compile-negative cases and 10 paired positive controls.
- `scripts/audit_top400_coverage.py`: immutable-commit primary source inventory, excluding reservations and entries without production code.
- `docs/top400_ranking.json` and the ten translation manifests: source provenance and individual gate evidence.
- [Collective validation](top400_batch1_validation.json), [source audit](top400_batch1_source_audit.json), and [ownership controls](top400_batch1_ownership.json): final collective evidence.
- [Coverage ledger](top400_batch1_coverage.json): separate first200 and top400 unique-source coverage at the inspected source snapshot recorded above.

## Incremental publication

| Change | Commit on `main` |
| --- | --- |
| `reservation` | [`1f3ab47`](https://github.com/vlang/zed.v/commit/1f3ab472874294549c9240276f37f2cf5bcbd2b1) |
| `uiscrollbar` | [`3062051`](https://github.com/vlang/zed.v/commit/30620515ce5c66d0d31be828c097ee12292a91af) |
| `linuxsandbox` | [`301e466`](https://github.com/vlang/zed.v/commit/301e466a8e3e0707a760aa11dde2b3dab84e2516) |
| `threadworktreearchive` | [`1cb217b`](https://github.com/vlang/zed.v/commit/1cb217b0b87e383926c0510bf598fb933b939dce) |
| `workspacedock` | [`155b605`](https://github.com/vlang/zed.v/commit/155b6051cac82c36f3903407592fcd0051121663) |
| `openairesponses` | [`f1cec97`](https://github.com/vlang/zed.v/commit/f1cec9726cc95d5750c839a2f23cbc1d62edb90b) |
| `acpconnection` | [`3f6cad5`](https://github.com/vlang/zed.v/commit/3f6cad565cd209d32f1876cb37c1a4712f28f47f) |
| `predictioncli` | [`fe6a773`](https://github.com/vlang/zed.v/commit/fe6a773bf16aa18f6fcf5aee9e0f8f284de9c488) |
| `vimsearch` | [`7ea23da`](https://github.com/vlang/zed.v/commit/7ea23da89b0ac7d5b4d18bba73dbfa4de287a94e) |
| `acpconnection_refresh` | [`9c39d8f`](https://github.com/vlang/zed.v/commit/9c39d8f6877d496cf7c68a960358059730d0160b) |
| `commandpalette` | [`d25e1c3`](https://github.com/vlang/zed.v/commit/d25e1c31093e559e1d5fd6e44d995766693277ec) |
| `commandpalette_followup` | [`2b95063`](https://github.com/vlang/zed.v/commit/2b95063d2484f20a0aa6ff8b68b23eca8c96ca91) |
| `devcontainerclient` | [`9314d72`](https://github.com/vlang/zed.v/commit/9314d72e419b0af3e14ecc6b1a20f71a8ff36b02) |
| `devcontainerclient_refresh` | [`8cc517d`](https://github.com/vlang/zed.v/commit/8cc517d04ea60b8cbfa8caa9a05b7d808a8fa2f1) |
| `linuxsandbox_refresh` | [`278f3b0`](https://github.com/vlang/zed.v/commit/278f3b01f39372584c2110c9564fd7b6b91b7b74) |
| `acpconnection_combined_refresh` | [`ba3f36c`](https://github.com/vlang/zed.v/commit/ba3f36c66b2f1f64a1b73ff0ffa70081e3339063) |
| `acpconnection_ownership_controls` | [`5017fd5`](https://github.com/vlang/zed.v/commit/5017fd5bd5e2d69c4139763229d83f87500fd757) |
