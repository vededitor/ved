# Ten more top400 ownership translations within ranks 1–300

## Result and selection

All ten selected primary Rust sources are translated, validated and published to `main`.

The ten selected primary sources contain **381 production functions or required
declarations**, **631 exact source comment tokens**, and **9,817 production
lines**. Source is pinned to Zed revision
`1ee5d079e0c70319134f3579db345be210b808bb`. The selection baseline was
`dda77ed8037a5d967870f5e4ebabfd72c1ce259d`; selected ranks are **225–286**.

Selection excluded existing primary translations, source references, previous
batches, and previously uncounted translations at ranks 226, 236 and 250. The
[selection manifest](top400_batch6_selection.json) records source identities,
sizes, production ranges and completion. Audits independently compare these
records with `top400.txt` and the pinned Git blobs.

Inline test modules and standalone test-attributed functions are excluded in
place. Production after tests remains included: Google AI covers lines 1–464
and 561–1105; utilities cover 1–170, 195–603 and 651–1041, including asset
macros, range implementations and connection-result suffixes.

| Rank | Rust source | V module and contract | Functions / declarations | Comments | Behavior groups | Negative / positive ownership |
| ---: | --- | --- | ---: | ---: | ---: | ---: |
| 225 | `crates/editor/src/movement.rs` | [editormovement](editormovement_adapters.md) | 39 | 121 | 10 | 2 / 1 |
| 240 | `crates/language_models/src/provider/opencode.rs` | [opencodeprovider](opencodeprovider_adapters.md) | 46 | 9 | 21 | 4 / 1 |
| 246 | `crates/lsp_locations/src/lsp_locations.rs` | [lsplocations](lsplocations_adapters.md) | 34 | 47 | 13 | 2 / 1 |
| 258 | `crates/agent_ui/src/agent_ui.rs` | [agentuiinit](agentuiinit_adapters.md) | 23 | 89 | 16 | 2 / 1 |
| 260 | `crates/sandbox_linux/src/policy.rs` | [linuxsandboxpolicy](linuxsandboxpolicy_adapters.md) | 63 | 124 | 17 | 2 / 1 |
| 269 | `crates/agent_ui/src/thread_import.rs` | [agentthreadimport](agentthreadimport_adapters.md) | 32 | 2 | 12 | 2 / 1 |
| 275 | `crates/x_ai_subscribed/src/x_ai_subscribed.rs` | [xaisubscribed](xaisubscribed_adapters.md) | 39 | 7 | 24 | 2 / 1 |
| 280 | `crates/google_ai/src/google_ai.rs` | [googleaiclient](googleaiclient_adapters.md) | 28 | 56 | 16 | 2 / 1 |
| 282 | `crates/util/src/util.rs` | [utilcore](utilcore_adapters.md) | 51 | 136 | 20 | 2 / 1 |
| 286 | `crates/project/src/lsp_store/semantic_tokens.rs` | [projectsemantics](projectsemantics_adapters.md) | 26 | 40 | 14 | 2 / 1 |

## Validation

The managed compiler was refreshed and built from unmodified upstream:
**V 0.5.2 1bb7dc1**, revision
`1bb7dc1e0159a18ec032dca0f11efe6f75504382`. No compiler patch or historical
downgrade was used.

Final collective gate: **passed**.

- 10 production builds with
  `-ownership -gc none -no-skip-unused`.
- **163 behavior groups** passed.
- **22 expected ownership failures** matched the intended
  diagnostic, rather than an unrelated compiler failure.
- **10 imported positive controls** compiled and ran.
- Combined executable: **compiled, linked and ran successfully**. The combined build includes
  every production declaration and does not invoke missing native services.
- Exact source, function/declaration and comment audits passed. Runtime checks
  also reject repeated-destruction diagnostics even when a process exits zero.

The [execution receipt](top400_batch6_validation.json) records compiler identity,
source audits, check results, file hashes and publication history. Production
files tested collectively match commit
[`497694c`](https://github.com/vlang/zed.v/commit/497694c2b82fd1adf675a54e4ef1ad1af17217bb).

AddressSanitizer passed **153 behavior groups across 9 modules**: `linuxsandboxpolicy` (17), `xaisubscribed` (24), `agentthreadimport` (12), `googleaiclient` (16), `utilcore` (20), `projectsemantics` (14), `agentuiinit` (16), `lsplocations` (13), `opencodeprovider` (21). The semantic-token result includes the duplicate-modifier regression; the provider results include the corrected background-producer permit lifetime. Leak detection was disabled, and runs halted or aborted on sanitizer errors. Exact native-release, Arc-count and Weak-expiry assertions remained active. These runs check invalid memory access and destruction; they are not process-wide leak audits.

## Ownership and source-specific decisions

The translations use ordinary V moves, explicit apostrophe lifetimes, actual
Arc/Weak owners, scoped borrow guards, consuming task records, and required
native release callbacks. Shared clones retain allocation identity. Asynchronous
captures own their dependencies; weak workspace/state captures prevent cycles.
Native schedulers must install wakes, preserve executor/thread restrictions,
and release pending work on cancellation.

Explicit scoped destruction handles current compiler gaps around owning
intermediate arrays, optional results and early returns. Destructors used for
scoped cleanup are idempotent. Regression assertions check actual final native
release, alongside logical results.

- **Sandbox policy:** byte-oriented glob behavior, Unix path normalization,
  deep-path fallback, network classes, precedence and callback ownership remain
  local. A linker-wrapped malloc/calloc/realloc test measures **zero allocations
  during the covered shallow and deep path queries**. Copying scalar/fixed-array
  cursor state avoids the compiler's mutable-receiver heap promotion; this is
  a measured query property, not a whole-module allocation claim.
- **Editor and LSP:** movement retains Unicode boundaries, clipping bias,
  wrapped goals and paragraph rules. Location queries preserve fallback/error
  ordering, stable path/range deduplication, snapshot lifetimes, preview and
  fuzzy-worker cancellation. Project semantic tokens preserve cache generations,
  full/delta selection, absent-versus-empty responses, copy-on-write snapshots,
  concurrent joins, UTF-16 conversion and yielding after 5,000-token chunks.
- **Providers:** SuperGrok retains OAuth generations, shared refreshes,
  fatal/transient errors and permit lifetimes. Google AI retains pagination,
  exact URL interpolation, SSE framing, continuation checkpoints and response
  cleanup. OpenCode implements subscription overrides, cache validation/filtering,
  periodic discovery, reserved session headers and completion permits.
- **Agent and utilities:** thread import preserves joins, cursor termination,
  source deduplication boundaries and cancellation cleanup. Agent UI includes
  all 56 simple actions, startup ordering, path validation, weak navigation,
  palette/model settings and migration markers. Utilities retain Unicode and
  CRLF behavior, distinct JSON merge rules, platform branches and asset modes.
  Application-owned shared caches replace static lazy cells; asset text becomes
  independently owned V text with explicit borrowed views.

Review corrected the source-specific stream ownership boundary in both providers.
A direct rate-limited stream retains its permit after EOF until its wrapper is
dropped. Background execution consumes the guarded stream, so its producer
releases the permit when it finishes or is cancelled, independently of how long
the UI retains the receiver. The OpenCode request carrier preserves the original
HTTP version, extensions and streaming body while replacing the session header.
Its periodic worker arms and polls its next timer before returning pending;
regressions check wake registration. The LSP delegate's explicit destructor also
makes the compiler reject a selected-row reference escaping its local owner.

One compiler limitation remains explicit: upstream accepts some escaping
mutable iterator aggregates despite their declared lifetimes. Movement and
semantic-token iterator contracts still require their owners to remain alive;
this gate does not claim exhaustive iterator-escape rejection. Direct borrowed
views and moved owners have independently checked rejection fixtures.

## Required native integration

Module adapter documents specify required typed `Host`, `Services`, HTTP,
codec, filesystem, UI, executor and protocol contracts. Source-local algorithms
and decisions are implemented in V; imported services retain their original
roles. Test hosts exercise these boundaries, and production has no default
adapter that fabricates successful native operations.

The complete editor still requires real GPUI, filesystem/database, server,
authentication and network integration. Native ownership is represented by
actual owned handles; numeric IDs and diagnostic path strings do not replace
full native identity.

## Reproduction

From the repository root:

```sh
bash scripts/update_v.sh
V_COMPILER="$PWD/build/toolchain/v/v" \
  python3 scripts/validate_top400_batch6.py --require-complete --jobs 3
```

For one port, replace the final arguments with `--module utilcore` or another
selected module. The driver provides repository-local temporary directories,
uses `-nocache`, and records the actual refreshed compiler. The combined example
is [`examples/top400_batch6/main.v`](../examples/top400_batch6/main.v).

## Incremental publication

Completed ports were pushed to `main` after focused validation.

| Commit | Published scope |
| --- | --- |
| [7a5b4af](https://github.com/vlang/zed.v/commit/7a5b4aff956fdeaada6af36b41733ab15a66a157) | Editor movement |
| [1878419](https://github.com/vlang/zed.v/commit/187841942e40df5857a01c1ef0dc7301dcec0d95) | Linux sandbox policy and SuperGrok |
| [06cdb57](https://github.com/vlang/zed.v/commit/06cdb5767988310708f86bcf8732123f1382e508) | Agent thread import |
| [4d3b743](https://github.com/vlang/zed.v/commit/4d3b743f763b9db714bdb4f172847f7bd488ac6d) | Utilities, Google AI and project semantic tokens |
| [96f24cd](https://github.com/vlang/zed.v/commit/96f24cdfbbe536676358ac1aa921beb08b64f345) | Agent UI and LSP locations |
| [869356d](https://github.com/vlang/zed.v/commit/869356dd45b39c7af2b6d7b2fb678c8c2429203d) | OpenCode provider |
| [497694c](https://github.com/vlang/zed.v/commit/497694c2b82fd1adf675a54e4ef1ad1af17217bb) | SuperGrok background-producer and direct-stream permit ownership correction |

Concurrent unrelated commits on `main` were preserved through rebases and branch updates requiring the expected head. No force push was used.
