# Seventh ten-file ownership batch after rank 300

**Status: passed.** All ten complete production builds, **170 behavior groups**
normally and under **ASAN/UBSAN**, **30 expected ownership rejections**,
**10 imported positive ownership controls**, and the combined ten-module
executable normally and sanitized passed. The collective run took 379.096 seconds.

## Scope and provenance

The selection contains ten previously untranslated primary Rust sources from
`top400.txt`, all at ranks 301–400. Ranks 1–300 were excluded. The baseline audit
checked exact source paths against committed translations and other selection
records before the work began. The selection baseline was
`89d70963b7c3e59aaffa9fc579fdfdfbe263ed94`; the Zed source revision is
`1ee5d079e0c70319134f3579db345be210b808bb`.

The complete maps cover **374 production functions and 255 original comment
tokens**, spanning **11,075 lines** in the covered production sections. The audit
verifies exact Git blob identity, all production ranges,
function mappings, declared V target symbols, and every original comment token.
This includes production code following the inline test module in the evaluator
CLI. Inline Rust tests are excluded from the production inventory; focused V
behavior tests cover the translated behavior separately.

| Rank | Rust source | V module | Functions | Comments | Behavior groups |
| ---: | --- | --- | ---: | ---: | ---: |
| 314 | `crates/project/src/lsp_store/log_store.rs` | [`lsplogstore`](../lsplogstore) | 49 | 12 | 12 |
| 319 | `crates/dap/src/transport.rs` | [`daptransport`](../daptransport) | 39 | 8 | 16 |
| 332 | `crates/channel/src/channel_store.rs` | [`channelstore`](../channelstore) | 57 | 24 | 17 |
| 333 | `crates/client/src/user.rs` | [`userstore`](../userstore) | 55 | 23 | 12 |
| 342 | `crates/livekit_client/src/livekit_client/playback.rs` | [`mediaplayback`](../mediaplayback) | 26 | 30 | 37 |
| 368 | `crates/collab/src/db/queries/channels.rs` | [`dbchannels`](../dbchannels) | 25 | 30 | 16 |
| 378 | `crates/project/src/debugger/breakpoint_store.rs` | [`breakpointstore`](../breakpointstore) | 38 | 14 | 14 |
| 380 | `crates/collab/src/db/queries/buffers.rs` | [`dbbuffers`](../dbbuffers) | 25 | 20 | 15 |
| 381 | `crates/project/src/debugger/dap_store.rs` | [`dapstore`](../dapstore) | 42 | 8 | 17 |
| 388 | `crates/eval_cli/src/main.rs` | [`evalcli`](../evalcli) | 18 | 86 | 14 |

## Translation decisions

The ports use owned values and consuming calls for Rust moves, explicit
apostrophe lifetimes for borrowed access, `sync.arc` strong/weak owners for
shared entities and callbacks, and `Drop` implementations for native leases and
transaction guards. Pending work owns its inputs and continuation state. The
current upstream ownership guide is the language reference:
[doc/ownership.md](https://github.com/vlang/v/blob/master/doc/ownership.md).

- **LSP logs and DAP transport:** preserve message framing, request/response
  timing, trace and log filtering, bounded storage, interpolation, stream
  ownership, and shutdown/error handling.
- **Channel and user stores:** preserve queued updates, weak store lifetimes,
  asynchronous buffer loading and rejoining, contact/request ordering,
  participant caching, plan/organization rules, and protocol conversions.
  Review corrected collaborator identity to preserve both `PeerId.owner_id` and
  `PeerId.id` and verified the nonzero-owner case.
- **Database queries:** preserve SQL construction, access decisions, membership
  and ordering changes, transaction commit/rollback, snapshots, operation
  serialization and version-vector conversion. Regression checks cover Rust's
  Unicode whitespace trimming and zero timestamps below the highest observed
  clock replica.
- **Debugger stores:** preserve breakpoint transitions and restoration, DAP
  conversion, adapter resolution, session trees and shutdown, environment
  precedence, inline value formatting, and persistence. An asynchronous
  continuation rechecks weak-store liveness after binary resolution.
- **Evaluator CLI:** preserves argument parsing, provider/model selection,
  authentication and environment setup, task scheduling, timeout/termination
  races, evaluator state, statistics, and conversation exports. End-to-end
  adapter tests check `result.json`, `thread.md`, and `thread.json` and ensure
  provider overrides survive continuation stages.
- **Media playback:** preserves 10 ms audio packet processing, resampling/APM
  order, diagnostic counters, shared queues, device reconfiguration, video
  conversion and capture. Microphone queues model the locked futures-channel
  version's per-sender reservations, FIFO unpark order, producer EOF and receiver
  destruction. Audio capture and both video startup awaits retain explicit
  pending owners; completion, failure and cancellation release those owners.

## Validation

The final gate uses the latest unmodified upstream compiler refreshed for this
run: **V 0.5.3 a680a30**, revision
`a680a306a558db22a8263a05a618a10e111d3f69`. Earlier incremental receipts retain the
compiler actually used for their run; the collective receipt validates every
module again with the same final compiler. No compiler patch or older pin is
applied.

Every production declaration is included with:

```text
-ownership -nocache -b c -cc gcc -gc none -no-parallel -W -no-skip-unused
```

The validator compiles each complete module as a shared library, compiles and
runs each behavior suite normally and under ASAN/UBSAN, checks three intended
ownership rejections and one imported positive ownership control per module,
and builds/runs an executable importing all ten modules in both modes. That
combined smoke contains ten behavior groups and 43 assertions. Negative controls
must fail at the marked source line with the expected ownership diagnostic.

The [collective receipt](top400_after300_batch7_validation.json) records source
identity, compiler version/revision and binary hashes, exact commands' flags,
normalized environment, test results, and complete module/dependency input
fingerprints. The validator verifies that those inputs did not change during the
run. Native counters and weak-owner expiry assertions check release on exercised
success, error and cancellation paths. Process-wide leak scanning is disabled;
ASAN/UBSAN results do not establish absence of all leaks.

## Missing-module boundaries and compiler limits

Typed host interfaces provide missing GPUI/executor, filesystem, RPC, database,
DAP-session, model-provider and native media operations. Their default missing
operations produce explicit unavailable errors, or are required interface
methods. Source-local decisions and state machines are implemented in V. These
builds validate the translated modules and their controlled adapter contracts;
they do not link or launch the complete native Zed application.

The compiler accepted an experimental raw reference escape and omitted cleanup
in some owned optional/anonymous-callback/loop-local cases. The committed ports
use scoped borrow guards, retained owners, zero-or-one owner arrays, named
consuming helpers, and explicit pending-state cleanup in the affected paths.
These choices are tested with ownership rejections, sanitizer runs and release
counts; they do not assert that the compiler proves every possible program safe.
See [media adapter details](mediaplayback_adapters.md),
[LSP adapter details](lsplogstore_adapters.md),
[user adapter details](userstore_adapters.md), and
[evaluator adapter details](evalcli_adapters.md).

## Reproduction

Run from the repository root. The fetcher verifies all ten pinned source blobs.
The explicit ownership executable identifies the checker used in the receipt.

```sh
mkdir -p build/tmp
TMPDIR="$PWD/build/tmp" bash scripts/update_v.sh
(
  cd build/toolchain/v
  TMPDIR="$PWD/../../tmp" ./v -d ownership -o v_ownership cmd/v
)
python3 scripts/fetch_top400_after300_batch7_sources.py build/upstream-zed
V_COMPILER="$PWD/build/toolchain/v/v_ownership" \
  python3 scripts/validate_top400_after300_batch7.py build/upstream-zed \
  --sanitizers --output build/top400_after300_batch7_validation.json
```

Refreshing the compiler may select a newer upstream revision. The regenerated
receipt records the actual revision and results. Selection and exact mappings
are in the [completed manifest](top400_after300_batch7_selection.json) and each
module's `*_translation.json` file. Completed ports were pushed incrementally to
`main`, preserving concurrent work in the other rank range.
