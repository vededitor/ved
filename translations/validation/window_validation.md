# Thirteenth source validation

Validated on **2026-11-29**. Rank 13 in `top50.txt` is
`crates/gpui/src/window.rs`, pinned at Zed revision
`1ee5d079e0c70319134f3579db345be210b808bb`.

## Source identity and complete coverage

The complete source is **445,145 bytes and 11,357 lines**. Its Git blob is
`0ff98bb4a64b81af1c6e158e26e2fa7fa4defaf7`, and its SHA-256 is
`14c517ca5a60c5292c03820d3f7f371ed99716d039de3b917a384030bee7c53e`.
The source record script independently checks both identities from the exact
source bytes.

The production prefix occupies **331,934 bytes through line 8,521**. The
trailing `tests` module at lines **8,522–11,195** and `inspector_tests` module
at lines **11,197–11,357** are outside the translation scope. Fifteen
test/test-support helpers within the prefix are recorded and excluded.
These include the constant `HitboxId::placeholder` function and the
`present_if_needed` function guarded by `cfg(all(test, feature = "profiler"))`.
The inventory script has explicit opt-in recognition for constant functions
and nested test guards; its default behavior for earlier ports is unchanged.

The new module contains **41 production V files and four regression files**.
The combined map covers **432 production function bodies and one Focusable
interface declaration**. All four partition maps agree with the combined
inventory. The constructor field table maps **76 of 76 source fields**,
including native fields, canonical shared state and implicit defaults.

All **1,124 production-prefix comments** are preserved exactly in the indexed
V ledger. Adapted comments beside executable code explain ownership,
continuations and callback behavior. Source inventory regeneration and the
declaration/comment checker passed. This establishes source coverage and
comment preservation; it is not a proof of full behavioral equivalence.

See [provenance](window_upstream.json), [inventory](window_source_inventory.json),
[function map](window_translation_map.json),
[constructor fields](window_constructor_fields.json), and
[comment manifest](window_comment_preservation.json).

The GPUI crate and this translation use **Apache-2.0**, unlike the other
GPL-licensed application modules. The pinned crate license is retained in
[LICENSES/Apache-2.0.txt](../LICENSES/Apache-2.0.txt). Production files carry
Apache SPDX headers and modified-translation notices.

## Ownership compiler and native module build

Validation used **V 0.5.2**, revision
`7fc0a72b4dedc8855ccb539f41831ba0ecb49a76`, bootstrapped with the repository's
existing map allocator patch. The compiler binary SHA-256 is
`fdd32a2e9ce09e36acc3b0a51393fe018256788a572c5e9614ea258a95b6eacd`.
The patch SHA-256 is
`fe331569a25bb7a316fe4feea0ed5b33d8f2a2eaa6f4f5e223dcc498f79c2ba5`.
No compiler changes were made for this translation, and the allocator patch
does not disable ownership checking.

The whole-module ownership check and native shared-library build completed
with **exit status 0 and no diagnostics**:

```sh
v_ownership_gitstore -ownership -enable-globals -nocache -no-parallel \
  -check -shared gpuiwindow

v_ownership_gitstore -ownership -enable-globals -nocache -no-parallel \
  -shared -o build/libgpuiwindow.so gpuiwindow
```

There are no `unsafe` blocks in the module. `Window.new` rejects compilation
without `-ownership`. Owned windows, focus and native entity leases,
one-use arena clear tokens, callback references and external resources have
explicit ownership boundaries. Readonly registry access and repeated-read
regressions guard against silently consuming retained map entries.

## Regression results

**All 78 tests passed across four suites.** The final committed runner
compiled each suite directly with
`-ownership -enable-globals -nocache -no-parallel`, then executed each native
binary successfully. The runner exited **0**, printed every suite name and
its final success line, and emitted no compiler diagnostics or failing
assertions.

| Suite | Tests | Main behaviors exercised |
| --- | ---: | --- |
| `core_test.v` | 26 | Cascaded placement, native constructor values and failure cleanup, callback-before-wake ordering, cached/native visibility, viewport insets, focus restoration and leases, deferred ordering and failures, observer type/liveness routing, frame demand and throttling, forced rendering, reentrancy, native effect barriers, display notifications, root lifetime, input regions and window release |
| `input_focused_test.v` | 23 | Capture/bubble order, global action listener updates, chord replay and paused timeouts, focus invalidation, deferred notifications, touch/long-press handling, mutable input handlers, configuration deduplication, per-window handler isolation, prompt completion/cancellation, inspector/accessibility callbacks, close-callback ownership and input destruction |
| `models_test.v` | 19 | Pacer cadence and tolerance, high-rate input boundaries, timeout ownership, IDs and cached prefixes, shared invalidation, strong/weak focus references, hit testing, cursor precedence, native entity leases, frame state/callback/handler transfer and destruction, nested arena identity and window-handle checks |
| `render_focused_test.v` | 10 | Pixel snapping and underline exclusions, split borders and image cropping, actual atlas misses, nested deferred draw ranges, keyed state/native context and leases, handler slots, present failure and repeated presentation, exclusive measurement borrowing, cache reuse and rollback cleanup |

Rendering regressions enable the translated debug assertions. Native fixtures
provide actual callback bodies and typed results, and unavailable native
operations return errors. The source's inline Rust test modules were neither
ported nor run. Other modules' regression suites were not rerun; their
historical validation records retain their original scope.

To reproduce the new suites:

```sh
V_COMPILER=/absolute/path/to/v_ownership_gitstore ./scripts/test_gpuiwindow.sh
```

Direct compilation avoids the pinned compiler's bundled test driver's own
ownership errors. Ownership checks remain enabled for every suite and its
imported translated code.

## Corrections verified during review

Native composition ends before focus changes; native focus synchronization
and App window metadata updates run before dependent callbacks. Native effect
batches execute through an actual acknowledgement barrier before queries,
with a reentrancy guard and stable effect positions for safe native retry.
The constructor registers its frame callback before waking the initial dirty
window, and partial construction releases native resources.

Deferred operations retain global queue order across windows. Appearance
failure logs an error without discarding later callbacks. Event subscriptions
filter by event type, and a native non-root entity absent from the snapshot
cache requires a liveness query instead of being treated as dead.

Frame callbacks release their captures once. Observer wrappers, reused frame
listeners, prepaint rollback, pending tasks, prompt senders, native entity
leases and input handlers have explicit retain/transfer/release behavior.
Native handlers are stored per window. Completed prompt results remain
readable after window destruction. The final suite exercises these boundaries
and idempotent cleanup.

## Repository integration

The rank-14 native-agent commit was already present when this work started.
Before publication, the checkout was also fast-forwarded to the concurrently
published rank-16 commit
[`52c5e1a9d2895f74e3e24bb5aae9b99522ba1ee0`](https://github.com/vlang/zed.v/commit/52c5e1a9d2895f74e3e24bb5aae9b99522ba1ee0).
Its complete dev-container module, documentation, examples and build/checker
integration were preserved. Only the shared README, example, build script and
version metadata needed conflict resolution. All **45 GPUI V files** remained
byte-identical to the tested checkpoint through that merge.

The resulting repository covers **ranks 1–14 and 16 in fourteen modules**,
because ThreadView shares the conversation module. `top50.txt`, previously
translated source files, and the compiler patch are unchanged. The source
checker passed all **fifteen** inventories and their applicable comment
checks after integration. Shell syntax and `git diff --check` also passed.

The final combined fourteen-module executable built and ran with **exit
status 0**:

```sh
v_ownership_gitstore -ownership -enable-globals -nocache -no-parallel \
  -o build/zed_acp_thread .
./build/zed_acp_thread
```

The combined build emitted **zero errors, zero warnings and 13 existing
notices** in conversation, AgentPanel, workspace and editor-core code. Its
execution included:

```text
Dev container: /workspaces/zed.v; editor: v; metadata fields: 1; ID: 9f9c2445e4ae6c1b
GPUI window: focus=true; dirty=true; arena=3
Settings catalogue: 15 pages; language pages: 2
Editor core: 3 lines; selections: 1; rendered editor: 1
Native agent: 1 session; 1 model; slash command: explain; session: native-13
```

Earlier transcript, conversation, ThreadView, workspace, LSP, Git-panel,
AgentPanel, editor-element, Git-store and outline-panel examples also finished
successfully. The GPUI example constructs ownership/model state and checks
focus and invalidation; it does not call `Window.new` or claim to open a native
OS window.

## External execution boundary

Native platform windows, GPU/font/atlas backends, Taffy, keymaps, gesture
recognition, entities and application executors remain explicit adapters.
Missing results are not fabricated. The [adapter guide](window_adapters.md)
documents synchronous effect barriers, real mutable Window callbacks, native
reentrancy queues, deferred delivery, destruction, focus leases and arena
ownership. These checks establish compilation and the recorded fixture
behavior; they do not claim that the native Zed GUI is running.
