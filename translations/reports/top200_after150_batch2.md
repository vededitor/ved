# Second ten-file ownership batch after rank 150

Status: **completed and published to `main`**. The validated source commit is
`19a25a1378eb6127185272326bf25b8a6593fd47`. All ten production modules and 82 focused
behavior groups pass on unmodified V 0.5.2 `872062401080747fab42125f2c7c1867e331ec78`.
The all-module native executable and three ownership rejection controls pass.
See the [validation record](top200_after150_batch2_validation.json),
[source audit](top200_after150_batch2_source_audit.json), and
[coverage ledger](top200_after150_batch2_coverage.json).

The ten sources were absent from the completed-source ledger at selection
commit `375650158bf49211207434ae8903145b3c455630`. Ranks 1–150 are excluded.
All translations use pinned Zed revision
`1ee5d079e0c70319134f3579db345be210b808bb`.

## Source coverage

| Rank | Rust source | V module and adapter guide | Production functions | Comment entries |
| ---: | --- | --- | ---: | ---: |
| 158 | `crates/copilot_chat/src/copilot_chat.rs` | [`copilotchat`](copilotchat_adapters.md) | 62 | 23 |
| 164 | `crates/agent_ui/src/threads_archive_view.rs` | [`threadsarchive`](threadsarchive_adapters.md) | 62 | 7 |
| 169 | `crates/agent_ui/src/inline_prompt_editor.rs` | [`inlineprompt`](inlineprompt_adapters.md) | 57 | 10 |
| 171 | `crates/editor/src/selections_collection.rs` | [`selectionscollection`](selectionscollection_adapters.md) | 78 | 51 |
| 172 | `crates/edit_prediction_cli/src/pull_examples.rs` | [`pullexamples`](pullexamples_adapters.md) | 37 | 14 |
| 180 | `crates/node_runtime/src/node_runtime.rs` | [`noderuntime`](noderuntime_adapters.md) | 56 | 76 |
| 183 | `crates/copilot/src/copilot.rs` | [`copilotclient`](copilotclient_adapters.md) | 32 | 6 |
| 188 | `crates/title_bar/src/title_bar.rs` | [`titlebar`](titlebar_adapters.md) | 25 | 16 |
| 194 | `crates/gpui_macos/src/window/native_views.rs` | [`nativeviews`](nativeviews_adapters.md) | 50 | 285 |
| 195 | `crates/gpui_wgpu/src/cosmic_text_system.rs` | [`cosmictext`](cosmictext_adapters.md) | 49 | 40 |

The source audit accounts for **508 production functions and 528 real source
comment entries**. It verifies the exact ranked paths, pinned Git blobs,
production function mappings, V symbol presence, and preserved comment text.
For pull examples, it also compares all six complete SQL statements against
the pinned Rust `indoc!` strings. Inline Rust test modules and explicitly
guarded test-support helpers are excluded consistently with the ranking;
focused V behavior suites are included separately.

## Ownership translation

Owned requests, examples, tasks, UI plans, collections and native resources
move through V APIs. Shared editor/provider/font/view state retains actual
`sync.arc.Arc` owners; weak entity and callback captures use `sync.arc.Weak`.
Borrowed accessors and mutation guards use current apostrophe lifetime syntax.
The source code uses explicit clones where Rust retains shared ownership, and
native handle destructors release their resources after the last owner.

Mutable shared state uses ordinary owned Arc payloads and private mutex guards.
The mutex is initialized at the payload's final address, and guards are
explicitly released at callback and return boundaries. This avoids putting
owning values in V `shared` fields, whose current cleanup behavior differs from
the required nested ownership. Generic Arc/Weak types are module-qualified for
combined native compilation.

Targeted regressions verify actual retained-owner counts and Weak expiration,
including queued/cancelled work, snapshots, model selection, UI captures,
fonts, missing-glyph callbacks, native views and multi-partition example
aggregation. Source-level adaptations avoid measured upstream cleanup issues:
indexed borrowing instead of implicit owner-bearing loop copies, explicit
release of loop-local batches, Arc-owned task payloads, and borrowing a whole
response instead of partially extracting its owning optional fields. The V
compiler is unmodified.

## Validation results

| Module | Normal groups | ASan groups | UBSan groups |
| --- | ---: | ---: | ---: |
| `copilotchat` | 7 | 7 | 7 |
| `threadsarchive` | 5 | 5 | Not run |
| `inlineprompt` | 7 | 7 | Not run |
| `selectionscollection` | 10 | 10 | Not run |
| `pullexamples` | 17 | 17 | 17 |
| `noderuntime` | 9 | 9 | Not run |
| `copilotclient` | 7 | 7 | 7 |
| `titlebar` | 5 | 5 | Not run |
| `nativeviews` | 8 | 8 | Not run |
| `cosmictext` | 7 | 7 | Not run |
| **Total** | **82** | **82** | **31** |

Every production module is compiled with `-no-skip-unused -shared`; the
combined executable imports all ten and also enables `-no-skip-unused`.
The move/borrow controls require the expected ownership error at the test
source and reject unrelated diagnostics. All final normal builds use
`872062401080747fab42125f2c7c1867e331ec78`. Pull examples and native views also
use that revision for ASan; the other eight ASan suites use unmodified
`ec332e490be962418b1a9fabb43b1f763f8171a1`. Per-module manifests record the
exact commands and compiler revisions. ASan runs disable leak detection.

This batch adds ten distinct ranks to the previous 142-source ledger, for
**152 of 200 ranked sources (76.0%)**. That is source coverage, not a claim
that the entire native editor is complete.

## Reproduce validation

Run with a checkout containing the pinned Rust sources:

```sh
ZED_SOURCE_DIR=/path/to/pinned/zed bash scripts/build_top200_after150_batch2.sh
```

The script refreshes unmodified upstream V, builds its ownership-enabled
compiler once, then compiles each module with `-ownership -nocache -W -gc none
-enable-globals -cc gcc -no-parallel -no-skip-unused -shared`. It builds and runs
each focused behavior suite, builds and runs the all-module example with
`-no-skip-unused`, audits the source mappings, and checks three deliberately
invalid moves/escaping borrows. Logs and a machine-readable result are written
to `build/top200_after150_batch2/`.

For an already refreshed, ownership-enabled compiler, set `V_COMPILER` to its
absolute path and `V_SOURCE_ROOT` to the matching unmodified compiler checkout.
Module names may be supplied as positional arguments for focused runs. A
nonzero exit or runtime diagnostic such as `double string.free() detected`
fails the run even when the generated executable otherwise exits zero.

## Integration scope

Missing GPUI, operating-system, provider, native text/shaping, HTTP/executor,
and sibling-module operations have typed adapters documented per module.
Their absent implementations fail explicitly; production control flow,
render decisions, parsing, query logic and ownership remain in V. Deterministic
fixtures exercise these boundaries without claiming a complete native Zed
application or live provider integration. Sanitizer runs disable global leak
detection; exact ownership counters provide additional checks for the resource
graphs exercised by the suites.
