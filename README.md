# Zed ACP thread in V

An ownership-checked V translation of the production code in **Zed's largest non-test Rust source file by on-disk byte size**. The original single file is split into the `acpthread` module's V files.

## Source and scope

The upstream repository was cloned with `git clone --depth 1 https://github.com/zed-industries/zed.git`. The pinned source is [`crates/acp_thread/src/acp_thread.rs` at `1ee5d079e0c70319134f3579db345be210b808bb`](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/acp_thread/src/acp_thread.rs).

The complete file is **1,049,386 bytes and 26,643 lines**. Its prefix before the test module is **326,159 bytes and 8,867 lines**. Dedicated test files, test directories and fixtures were excluded from selection. Inline tests count toward a file's size when ranking, then are omitted from the translation. The larger `editor_tests.rs` is excluded.

The test module, three test-only content inspection helpers, and `send_raw` under `test-support` are excluded. No upstream tests are ported. See [upstream provenance and ranking](docs/upstream.json) and [source function/comment inventory](docs/source_inventory.json). The [translation map](docs/translation_map.json) accounts for all 431 production functions. Run `python3 scripts/check_translation.py` to verify that their V symbols remain present.

## Build

Use V with ownership support. The compiler revision is pinned in [docs/toolchain.json](docs/toolchain.json).

```sh
./scripts/build.sh
# Or select the compiler explicitly:
V_COMPILER=/absolute/path/to/v ./scripts/build.sh
./build/zed_acp_thread
```

The script checks the whole module, builds a shared library, and builds a transcript example with **`-ownership -enable-globals`**. The executable rejects compilation without ownership checking. Globals are the atomic content-version and Markdown-identity counters.

To bootstrap the pinned compiler:

```sh
git clone --depth 1 https://github.com/vlang/v.git /your/path/v
cd /your/path/v
git fetch --depth 1 origin 7fc0a72b4dedc8855ccb539f41831ba0ecb49a76
git checkout --detach FETCH_HEAD
make
./v -d ownership -o v_ownership vlib/v/v.v
```

## Code layout

| Files | Responsibility |
| --- | --- |
| `models.v` | Metadata, message identities, elicitation lifecycle, compaction, entry helpers |
| `content.v` | Source blocks, rendering decisions, versions, Markdown, resources, images, audio |
| `plans.v`, `thread_plans.v` | Plan replacement, entry reuse, visibility, fallback, usage and retry metadata |
| `tool_calls.v`, `tool_call_content.v`, `thread_tools.v` | v1/v2 patches, status authority, permissions, content preparation, locations |
| `thread_types.v`, `thread_base.v`, `thread_state.v` | Sessions, subagents, activity, notifications, usage, retention |
| `thread_messages.v`, `thread_streaming.v` | Upserts, chunk merging, message links, compaction, UTF-8 streaming |
| `thread_submission.v`, `thread_cancel.v` | Settlement, turn generations, cancellation, refusal cleanup, rewind |
| `thread_legacy.v` | v1 update dispatch |
| `thread_files.v`, `thread_terminals.v` | File-operation sequencing, terminal registration and provider events |
| `*_support.v` | Explicit external dependency placeholders and data contracts |

## Ownership and integration boundaries

Owned Rust strings/collections become owning V values. Read-only methods borrow through reference receivers; updates use `mut`. Retained independent snapshots are explicitly cloned. Enum payloads become tagged structs, and `Patch[T]` retains ACP's omitted/null/value distinction. GPUI entities and oneshot channels use shared heap handles with identity and cancellation state. No `unsafe` blocks suppress ownership errors.

This is a port of one source file. The support files expose the remaining integration work:

- GPUI event loops, subscriptions, timers, activity guards and transport operations are pending task records. A host must dispatch them and invoke completion methods.
- Async closures with thread logic become dispatch/completion pairs. Generation guards and stale-location checks remain in translated code; streaming ticks and cancellation are explicit.
- Markdown source and identity are retained. Graphical rendering, Markdown AST parsing, image dimension codecs and mention resolution are external.
- Project reads work for explicitly supplied in-memory buffers. Disk persistence, anchored collaborative edits, formatting and rejecting action-log edits return missing-adapter errors.
- Terminal launch descriptors retain environment, shell, sandbox and process inputs. Placeholders launch no processes; external completions supply terminal backends.
- Wire parsing and conversions belonging to other Rust modules remain adapter responsibilities.

A successful ownership compile does not prove equivalence to Zed's full GUI or asynchronous runtime. Pending tasks are never represented as completed remote operations.

See [validation results](docs/validation.md) for the completed build and source-coverage checks. Upstream test suites are excluded as requested.

## Attribution

Derived from Zed, copyright its contributors, under **GPL-3.0-or-later**, as specified by `crates/acp_thread/Cargo.toml`. This modified V derivative is not an upstream Zed release. See [LICENSE](LICENSE).
