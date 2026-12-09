# Twenty ownership translations: ranks 927–947

This parallel batch implements the twenty file numbers printed before translation:
**927, 928, 929, 931, 932, 933, 934, 935, 936, 937, 938, 939, 940, 941, 942, 943, 944, 945, 946, 947** from `top1000.txt`.
Rank 930 is excluded because the existing `deepseekprovider` port already contains
supporting model logic from that source.

The [selection proof](after800_batch7_selection_proof.json) checks immutable
baseline `1ccb7a8961fa0173b6fbd2c1bd31fa5afa3b1eed`. It scans
1,075 claim/reservation metadata files and
4,264 production V files. All twenty selected source
paths and module directories were unclaimed at that baseline; basename exceptions
are recorded separately in the proof.

## Source coverage

The Rust source revision is `1ee5d079e0c70319134f3579db345be210b808bb`. The maps cover
**232 production functions/declarations**, **533 original production
comment tokens**, and **5,663 production-section Rust lines**. Source fetching
verifies each Git blob, SHA-256, byte count and line count. The audit independently
inventories the source functions, comments and production ranges using the same
policy as the ranking. Inline Rust test modules and test-only functions are
excluded from those counts; focused V behavior suites exercise the translations.

Original production comments, including documentation examples and disabled
alternatives, are preserved in each module's `source_comments.v`. The executable
V implementations carry the adapted explanations. Every source function has an
entry in `docs/MODULE_translation.json` pointing to its V implementation.

| Rank | Pinned source | V module | Functions | Comments |
|---:|---|---|---:|---:|
| 927 | [crates/gpui_web/src/http_client.rs](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/gpui_web/src/http_client.rs) | [webhttpclient](../webhttpclient) | 14 | 16 |
| 928 | [crates/gpui/examples/toggle_headless.rs](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/gpui/examples/toggle_headless.rs) | [toggleheadless](../toggleheadless) | 10 | 9 |
| 929 | [crates/migrator/src/migrations/m_2025_01_29/keymap.rs](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/migrator/src/migrations/m_2025_01_29/keymap.rs) | [keymapmigration20250129](../keymapmigration20250129) | 4 | 11 |
| 931 | [crates/sandbox_linux/src/resolve.rs](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/sandbox_linux/src/resolve.rs) | [sandboxresolve](../sandboxresolve) | 11 | 41 |
| 932 | [crates/ui/src/styles/animation.rs](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/ui/src/styles/animation.rs) | [uianimation](../uianimation) | 10 | 1 |
| 933 | [crates/http_proxy/src/pinned_host.rs](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/http_proxy/src/pinned_host.rs) | [pinnedhost](../pinnedhost) | 8 | 71 |
| 934 | [crates/agent/src/thread_store.rs](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/agent/src/thread_store.rs) | [agentthreadstore](../agentthreadstore) | 15 | 3 |
| 935 | [crates/languages/src/bash.rs](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/languages/src/bash.rs) | [bashlanguage](../bashlanguage) | 10 | 0 |
| 936 | [crates/ui/src/components/keybinding_hint.rs](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/ui/src/components/keybinding_hint.rs) | [uikeybindinghint](../uikeybindinghint) | 10 | 137 |
| 937 | [crates/git_ui/src/repository_selector.rs](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/git_ui/src/repository_selector.rs) | [gitrepositoryselector](../gitrepositoryselector) | 16 | 30 |
| 938 | [crates/gpui/examples/a11y.rs](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/gpui/examples/a11y.rs) | [a11yexample](../a11yexample) | 5 | 39 |
| 939 | [crates/ui/src/components/right_click_menu.rs](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/ui/src/components/right_click_menu.rs) | [uirightclickmenu](../uirightclickmenu) | 14 | 10 |
| 940 | [crates/zed/src/zed/move_to_applications.rs](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/zed/src/zed/move_to_applications.rs) | [movetoapplications](../movetoapplications) | 15 | 0 |
| 941 | [crates/theme/src/theme.rs](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/theme/src/theme.rs) | [themecore](../themecore) | 28 | 72 |
| 942 | [crates/diagnostics/src/items.rs](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/diagnostics/src/items.rs) | [diagnosticsitems](../diagnosticsitems) | 7 | 1 |
| 943 | [crates/fuzzy_nucleo/benches/match_benchmark.rs](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/fuzzy_nucleo/benches/match_benchmark.rs) | [fuzzybenchmark](../fuzzybenchmark) | 9 | 3 |
| 944 | [crates/gpui/src/elements/image_cache.rs](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/gpui/src/elements/image_cache.rs) | [gpuiimagecache](../gpuiimagecache) | 28 | 31 |
| 945 | [crates/ui/src/styles/color.rs](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/ui/src/styles/color.rs) | [uicolor](../uicolor) | 5 | 42 |
| 946 | [crates/streaming_diff/benches/streaming_diff.rs](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/streaming_diff/benches/streaming_diff.rs) | [streamingdiffbench](../streamingdiffbench) | 10 | 4 |
| 947 | [crates/zed/build.rs](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/zed/build.rs) | [zedbuild](../zedbuild) | 3 | 12 |

## Ownership

The gates use unmodified upstream **V 0.5.3 d5b0a85**, refreshed with the repository's
compiler updater. The [toolchain record](after800_batch7_toolchain.md) includes
the full revision, executable fingerprint, ownership-guide hash and build flags.
No historical compiler patch or downgrade was used.

Owned strings, arrays, builders, request bodies, tasks and result objects move
into their next owner. Borrowed APIs use references and current apostrophe
lifetime syntax where the compiler enforces the required relationship. Shared
native entities and callback state use explicit Arc/Weak ownership, and final
resource owners run idempotent destructors. Imported negative programs check
actual ownership diagnostics; the corresponding valid programs compile and run.

The current compiler required several explicit ownership adaptations:

- The sandbox resolver consumes its root descriptor, or a caller can duplicate
  it explicitly, and retains process services in Arc owners. It remains usable
  after the constructor caller's scope ends. Tests check real Linux resolution,
  descriptor closure and final service-owner release.
- Streaming-diff benchmark chunks retain immutable source ownership. Public
  chunk values keep their bytes alive instead of exposing a borrowed slice whose
  owner movement the current checker did not reject. The adapter guide records
  the retention/conversion costs and benchmark timing boundaries.
- Browser response state uses explicit ownership and presence flags to preserve
  pending data through backpressure and cancellation. Dropping a body signals
  its pump to cancel the reader; completed and discarded data release their owners.
- The repository selector explicitly releases captured tasks, results and
  temporary weak upgrades. Native entity counters verify capture, computation,
  application, expired-target handling and final release.
- Keybinding hints use a local borrowed rendering adapter over the existing
  sibling's public primitives. It preserves rendering decisions while allowing
  the original hint and resized temporary to be destroyed after producing the
  independent output. Visible and hidden cases both have final-owner checks.
- Theme caches, image caches, focus/window resources, diagnostic items and
  benchmark executors use direct resource destruction where a field projection
  or implicit cleanup in generated C did not release the original owner.

These representation changes extend ownership safely where necessary. They do
not establish identical Rust static borrowing rules. The per-module
`docs/MODULE_adapters.md` files describe the exact public contracts and cleanup
requirements. Generated-C inspection and explicit final-release regressions were
used for the boundaries whose implicit destruction was unreliable.

## External services and behavior

Missing sibling functions and native facilities have typed placeholders or
adapter interfaces so every selected module can compile. The selected source's
decisions, transformations and state transitions execute locally in V. The
adapters identify operations still requiring native attachment, including GPUI
painting, accessibility and window lifecycle, browser Fetch and stream events,
Git/workspace services, filesystem and language-server services, build tooling,
and benchmark harnesses.

The sandbox resolver exercises real Linux descriptors and paths. The pinned-host
port validates numeric IPv4/IPv6 socket addresses, preserves allowlist policy and
deduplicates resolved addresses. The keymap migration preserves every action and
context rule. Thread storage retains timestamp precision and folder metadata.
The build-script port preserves platform flags, Git version fallback, resource
generation, icon sizing and ConPTY download/copy orchestration behind `BuildHost`;
its tests do not perform the external downloads or installs.

The fuzzy and streaming benchmark ports preserve fixture construction, mutation
rules and setup-versus-timed-body boundaries. External Nucleo/Criterion services
and Rust's exact seeded RNG are typed contracts rather than substituted algorithms.
These compile and behavior checks cover the twenty modules and their combined
program; they do not constitute a full native Zed integration run.

## Validation

All **20 production modules** compile with all declarations retained:

```text
-ownership -nocache -cc gcc -cflags -pipe -gc none -no-parallel -no-skip-unused -W
```

The successful receipts contain **94 behavior groups**, **23 imported
positive ownership controls**, and **29 expected ownership rejections**.
Every behavior suite and positive control executes normally. The
**86 behavior groups in 17 modules** also run
under GCC AddressSanitizer and UndefinedBehaviorSanitizer:
`webhttpclient`, `toggleheadless`, `sandboxresolve`, `pinnedhost`, `agentthreadstore`, `bashlanguage`, `uikeybindinghint`, `gitrepositoryselector`, `a11yexample`, `uirightclickmenu`, `movetoapplications`, `themecore`, `diagnosticsitems`, `fuzzybenchmark`, `gpuiimagecache`, `streamingdiffbench`, `zedbuild`.

[The final report](after800_batch7_validation.json) reuses a module receipt only
when its compiler, complete module file set, transitive local production
dependencies and validation inputs still match the tested hashes. It also
independently checks production ranges against the pinned Rust source inventory.
It then freshly compiles and executes [all 23 positive controls
together](../examples/after800_batch7/main.v), importing all twenty modules,
both normally and under ASAN/UBSan. It checks every input hash again after the run.

Global sanitizer leak detection is disabled. Native release counters, descriptor
checks, Arc strong counts and Weak expiry assertions cover selected final-release
paths. Passing these gates does not prove general leak freedom.

## Reproduce

```sh
CFLAGS=-pipe bash scripts/update_v.sh
export V_COMPILER="$PWD/build/toolchain/v/v"
export TMPDIR="$PWD/build/tmp"
python3 scripts/fetch_after800_batch7_sources.py
python3 scripts/verify_after800_batch7_selection.py
python3 scripts/assemble_after800_batch7_example.py
python3 scripts/validate_after800_batch7.py --sanitizers \
  --output build/after800_batch7_revalidation.json
```

A shallow checkout may first need
`git fetch origin 1ccb7a8961fa0173b6fbd2c1bd31fa5afa3b1eed` for the
immutable selection proof. The updater follows upstream; each validation records
the actual compiler revision used. This command freshly validates every module
and the combined example, with sanitizers enabled for every module in that run.

To recheck the committed independent receipts and freshly run the combined gate
with the exact recorded compiler and inputs:

```sh
python3 scripts/collect_after800_batch7.py
```

## Publication

The translations were pushed incrementally to `main`. After fetching
`origin/main`, the [publication verifier](../scripts/verify_after800_batch7_publication.py)
checks the immutable published tree against the final successful report. It
recomputes every module's complete file set and local production dependency
closure, and compares the tested bytes, validator inputs and combined example.

The [publication proof](after800_batch7_publication.json) identifies the tested
source commit reachable from `main`. The proof is committed afterward to avoid
a circular self-hash. The requested `vlang/zed.v` repository resolves to
`vededitor/ved`.
