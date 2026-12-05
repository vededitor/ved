# Ten top400 ownership translations within ranks 1–300

## Result and selection

All ten selected primary Rust sources are translated and published to `main`.
Their maps cover **319 production functions or required declarations** and
**487 exact source comment tokens**. The source is pinned to Zed revision
`1ee5d079e0c70319134f3579db345be210b808bb`.

The selection baseline was `9815b8b7a4912e2920dcc37e3ce6e0e06b769b25`.
Every selected rank is at most 300; the actual selected range is 249–296.
Selection used the smallest remaining production sections after excluding
existing primary translations and source references. Ranks 226, 236, and 250
were excluded because their translations already existed despite incomplete
historical completion metadata. The ten selected production sections span
7,910 source lines. Inline tests and individually test-gated helpers are excluded;
all production code and comment tokens are included.

The [selection manifest](top400_batch5_selection.json) records ranking positions,
source byte/line counts, Git blob identities, production ranges and completion.
The verifier checks them against `top400.txt` and independently inventories each
pinned source's functions and comments.

| Rank | Rust source | V module and native contract | Functions / declarations | Comment tokens | Behavior groups | Negative / positive ownership |
| ---: | --- | --- | ---: | ---: | ---: | ---: |
| 249 | `crates/editor/src/git/blame.rs` | [editorgitblame](editorgitblame_adapters.md) | 36 | 15 | 8 | 2 / 1 |
| 251 | `crates/agent/src/db.rs` | [agentdb](agentdb_adapters.md) | 21 | 46 | 16 | 2 / 1 |
| 264 | `crates/editor/src/runnables.rs` | [editorrunnables](editorrunnables_adapters.md) | 26 | 11 | 9 | 2 / 1 |
| 270 | `crates/rpc/src/peer.rs` | [rpcpeer](rpcpeer_adapters.md) | 25 | 21 | 19 | 2 / 1 |
| 271 | `crates/agent/src/sandboxing.rs` | [agentsandbox](agentsandbox_adapters.md) | 29 | 222 | 10 | 2 / 1 |
| 283 | `crates/prettier/src/prettier.rs` | [prettiercore](prettiercore_adapters.md) | 11 | 4 | 11 | 2 / 1 |
| 284 | `crates/gpui_ios/src/ios/text_input.rs` | [iostextinput](iostextinput_adapters.md) | 79 | 18 | 9 | 1 / 1 |
| 287 | `crates/repl/src/outputs.rs` | [reploutputs](reploutputs_adapters.md) | 23 | 53 | 9 | 1 / 1 |
| 289 | `crates/language_models/src/provider/open_router.rs` | [openrouterprovider](openrouterprovider_adapters.md) | 32 | 16 | 9 | 2 / 1 |
| 296 | `crates/language_model_core/src/language_model_core.rs` | [languagemodelcore](languagemodelcore_adapters.md) | 37 | 81 | 8 | 2 / 1 |

## Complete validation

Unmodified **V 0.5.2 f0cb403**, revision
`f0cb403042fcf845468cbe6e5d2a9af3573db761`, passed the complete batch gate.
The managed compiler was refreshed and built from upstream without local
compiler patches or a historical compiler downgrade.

- Ten complete production builds with `-ownership -gc none -no-skip-unused`.
- **108 behavior groups** passed with ownership checking and GC disabled.
- **18 expected ownership failures** produced the intended moved-value or
  escaping-borrow diagnostic, rather than an unrelated compiler error.
- **10 imported positive controls** compiled and ran successfully.
- One executable linked **every production declaration from all ten modules**
  and ran successfully. It does not invoke missing native services.
- Exact source functions, declarations, comments, bytes, and Git identities
  passed the source audit. All selected ranks satisfy the requested limit.
- The verifier also rejects repeated-destruction runtime diagnostics even when
  the process returns zero.

The [complete execution receipt](top400_batch5_validation.json) includes the
compiler identity, per-check results, source audit, module file SHA-256 values,
tested translation commit, verifier/example fingerprints, and publication
history. Each module also has a separate `MODULE_validation.json` receipt.
The production files in the collective gate exactly match published commit
`9f08d5a7ab4ea84e4e3d7e0b92d528859c16483c`.

Additional targeted AddressSanitizer runs passed for `agentdb`,
`editorrunnables`, `openrouterprovider`, and `rpcpeer`: **53 behavior groups**.
Leak detection was disabled; exact native release counts, Arc counts and Weak
expiry assertions remained active. These targeted runs check the corrected
native lifetime paths and do not constitute a process-wide leak audit.

## Ownership translation and review corrections

The ports use ordinary V moves, explicit apostrophe lifetimes, real Arc/Weak
ownership, owned asynchronous work records and native `Drop` hooks. Shared
clones preserve allocation identity. Borrowed views are tied to their owner or
lock guard, and consuming operations prevent reusing moved values.

The current upstream compiler needs explicit scoped cleanup for some owning
values returned through interfaces or optional results. The ports use
idempotent scoped destruction and borrowed projections at those boundaries.
They do not weaken ownership checks or patch the compiler. Regression tests
assert both native object lifetime and logical behavior.

Review and runtime checks corrected these concrete cases:

- **RPC:** timers begin on the lazy future's first poll; incoming streams expose
  pending, ready and closed states and drain queued messages; an unstarted
  stream future retains its strong table owner until start; temporary Weak
  upgrades release their strong lease; native construction requires a release
  adapter. Request barriers and biased timeout priorities are preserved.
- **Editor runnables:** workspace storage is Weak, debounce begins on first
  poll with the pinned 50 ms delay, and snapshots, buffer projections and
  locations end at the appropriate scope. Tests cover expired workspaces,
  vector-clock races, tag precedence, captures and completion callbacks.
- **Agent database:** migration results retain valid title, summary, snapshot,
  model and profile owners before destroying the input; shared import releases
  consumed title/version storage; extracted directory paths are owned clones;
  codec buffers and native leases are scoped; filesystem deletion occurs after
  releasing the database lock. All 14 SQL constants match the pinned source.
- **OpenRouter:** reasoning JSON retains exact shared identity, optional state
  upgrades release temporary owners, stop strings survive request consumption,
  and streams retain their limiter permit through completion.
- **iOS, REPL and Git blame:** native release hooks are mandatory, temporary
  handler/workspace/delegate/buffer leases are scoped, and strong-count/Weak
  tests cover completion and cancellation. REPL line splitting and inline
  trimming retain Rust newline and Unicode whitespace behavior.
- **Prettier and sandboxing:** discovery preserves platform-specific path
  semantics and diagnostics; shell and sandbox path ownership survive branch
  returns, native capture and persisted grant conversion.

## Imported services and implementation limits

Each module documents required typed `Host`, `Services`, or equivalent
interfaces for missing imported functions. These cover native UI/editor
services, executors, filesystem, Git, SQLite, codecs, networking and protocol
primitives. The source-local decisions, state transitions and algorithms are
implemented in V. Controlled test hosts provide those imported services during
behavior checks; production has no default adapter that fabricates success.

The complete editor and live native services still require integration.
Git-blame span lookup and runnable collection lookup use local sequential
storage, so their complexity differs from the imported Rust tree/hash
collections. Their documented row ordering, rebasing and selection behavior
is retained.

## Reproduction

From the repository root:

```sh
bash scripts/update_v.sh
V_COMPILER="$PWD/build/toolchain/v/v" \
  python3 scripts/validate_top400_batch5.py --require-complete --jobs 3
```

The driver supplies repository-local temporary directories, avoids compiler
module-cache sharing, and records the actual refreshed compiler revision.
For one port, replace `--require-complete --jobs 3` with `--module agentdb`
(or another selected module). The combined example is
[`examples/top400_batch5/main.v`](../examples/top400_batch5/main.v).

## Incremental publication

Completed ports were pushed directly to `main` as they passed their focused
gates. Concurrent unrelated commits on `main` were preserved through rebases
and updates requiring the expected branch head.

| Commit | Published scope |
| --- | --- |
| [4bb3993](https://github.com/vlang/zed.v/commit/4bb3993f178157cdbf65e42846f0815a8b3bb6f1) | Language model core |
| [47a5251](https://github.com/vlang/zed.v/commit/47a5251b3e3dfe3fb009af6b855491df9847cf30) | Agent sandbox policy and grants |
| [bfc855d](https://github.com/vlang/zed.v/commit/bfc855df7b4233c8284b0e950c2e8969d3ddc7d0) | Prettier discovery and formatter |
| [fbc00e0](https://github.com/vlang/zed.v/commit/fbc00e0803275543b8b651436a4bf14f259bd7cc) | Git blame, iOS input and REPL outputs |
| [7d8a2c9](https://github.com/vlang/zed.v/commit/7d8a2c9c3ec580d9efbc3f6f537f0e022d9306d3) | OpenRouter provider and language-model followups |
| [1ed6558](https://github.com/vlang/zed.v/commit/1ed655898aa0b7542bc5d954391096ab7c15ad08) | RPC peer |
| [72a5f50](https://github.com/vlang/zed.v/commit/72a5f50c63112fbe44d85d2868c6643be00e246d) | Editor runnable tasks |
| [9f08d5a](https://github.com/vlang/zed.v/commit/9f08d5a7ab4ea84e4e3d7e0b92d528859c16483c) | Agent database |
