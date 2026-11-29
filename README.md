# Zed source files in V

Ownership-checked V translations of the production code in **Zed's two largest non-test Rust source files by on-disk byte size**. The source files are split into the `acpthread` and `conversation` modules.

[top50.txt](top50.txt) records the 50 largest eligible Rust files, including byte sizes, line counts, and the pinned source revision. Regenerate it with `python3 scripts/rank_rust_sources.py /path/to/zed > top50.txt`.

## Source and scope

The upstream repository was cloned with `git clone --depth 1 https://github.com/zed-industries/zed.git`. The pinned source is [`crates/acp_thread/src/acp_thread.rs` at `1ee5d079e0c70319134f3579db345be210b808bb`](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/acp_thread/src/acp_thread.rs).

The complete file is **1,049,386 bytes and 26,643 lines**. Its prefix before the test module is **326,159 bytes and 8,867 lines**. Dedicated test files, test directories and fixtures were excluded from selection. Inline tests count toward a file's size when ranking, then are omitted from the translation. The larger `editor_tests.rs` is excluded.

The test module, three test-only content inspection helpers, and `send_raw` under `test-support` are excluded. No upstream tests are ported. See [ACP source provenance](docs/upstream.json), [source function/comment inventory](docs/source_inventory.json), and the [431-function translation map](docs/translation_map.json).

The second source is [`crates/agent_ui/src/conversation_view.rs` at the same revision](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/agent_ui/src/conversation_view.rs): **883,145 bytes and 22,512 lines**. Its production prefix is **169,343 bytes and 4,459 lines**, with **140 production functions** and three excluded test-only helpers. The `conversation` module translates conversation registration and permission selection, server startup and authentication, thread events, request elicitations, UI render decisions, notifications, Markdown path resolution, and plan labels. See [conversation provenance](docs/conversation_upstream.json), [inventory](docs/conversation_source_inventory.json), and [translation map](docs/conversation_translation_map.json).

Run `python3 scripts/check_translation.py` to verify both complete function inventories against the V declarations. This checks source coverage; it is not a behavioral test suite.

## Build

Use V with ownership support. The compiler revision is pinned in [docs/toolchain.json](docs/toolchain.json).

```sh
./scripts/build.sh
# Or select the compiler explicitly:
V_COMPILER=/absolute/path/to/v ./scripts/build.sh
./build/zed_acp_thread
```

The script checks both whole modules, builds `libacpthread.so` and `libconversation.so`, and builds a transcript/conversation example with **`-ownership -enable-globals`**. The executable rejects compilation without ownership checking. Globals are the atomic content-version and Markdown-identity counters.

The conversation library and executable use `-nocache` to avoid an optional-type C-generation mismatch in the pinned compiler's imported-module cache. Ownership checking remains enabled for these builds.

To bootstrap the pinned compiler:

```sh
git clone --depth 1 https://github.com/vlang/v.git /your/path/v
cd /your/path/v
git fetch --depth 1 origin 7fc0a72b4dedc8855ccb539f41831ba0ecb49a76
git checkout --detach FETCH_HEAD
make
./v -d ownership -o v_ownership vlib/v/v.v
```

## ACP thread code layout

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

## Conversation view code layout

| Files in `conversation/` | Responsibility |
| --- | --- |
| `model.v`, `model_support.v`, `profile_support.v` | Error classification, native profiles, ordered permission queues and selection |
| `server.v`, `server_types.v`, `server_support.v` | View state, sessions, connection startup, authentication and external contracts |
| `events.v`, `event_support.v` | Thread event handling, activity completion, draft persistence and editor operations |
| `input.v` | Selection buffering, file drops, native accessors, reauthentication and logout |
| `ui.v`, `ui_support.v`, `render.v` | Typed element trees, event callbacks, request forms, error states and plan labels |
| `notifications.v` | Visibility, sounds, notification windows, font and Mermaid invalidation |
| `code_spans.v` | Worktree snapshots, path candidates and resolution cache |
| `support.v` | Host effects, event context and external selection payloads |

## Ownership and integration boundaries

Owned Rust strings/collections become owning V values. Read-only methods borrow through reference receivers; updates use `mut`. Retained independent snapshots are explicitly cloned. Enum payloads become tagged structs, and `Patch[T]` retains ACP's omitted/null/value distinction. GPUI entities and oneshot channels use shared heap handles with identity and cancellation state. No `unsafe` blocks suppress ownership errors.

The support files expose the remaining integration work:

- GPUI event loops, subscriptions, timers, activity guards and transport operations are pending task records. A host must dispatch them and invoke completion methods.
- Async closures with thread logic become dispatch/completion pairs. Generation guards and stale-location checks remain in translated code; streaming ticks and cancellation are explicit.
- Markdown source and identity are retained. Graphical rendering, Markdown AST parsing, image dimension codecs and mention resolution are external.
- Project reads work for explicitly supplied in-memory buffers. Disk persistence, anchored collaborative edits, formatting and rejecting action-log edits return missing-adapter errors.
- Terminal launch descriptors retain environment, shell, sandbox and process inputs. Placeholders launch no processes; external completions supply terminal backends.
- Wire parsing and conversions belonging to other Rust modules remain adapter responsibilities.
- Conversation rendering produces a typed `UiElement` tree retaining conditional children, styles and callback data. A GPUI-compatible host must render it and route actions through `dispatch_ui_action`.
- `ViewContext.effects` records calls into external modules; the host supplies connection, authentication, terminal-login, form-validation, draft-persistence and notification completions. Task identities prevent stale completions from changing replacement work.
- `ThreadView`, message editors, workspaces, project paths and queue internals belong to other source files. Their data contracts and visible calls are placeholders; the host supplies their state and operation results. `dispatch_thread_event` delivers an ACP event to both translated conversation subscriptions.

A successful ownership compile does not prove equivalence to Zed's full GUI or asynchronous runtime. Pending tasks are never represented as completed remote operations.

See [validation results](docs/validation.md) for the completed build and source-coverage checks. Upstream test suites are excluded as requested.

## Attribution

Derived from Zed, copyright its contributors, under **GPL-3.0-or-later**, as specified by `crates/acp_thread/Cargo.toml` and `crates/agent_ui/Cargo.toml`. This modified V derivative is not an upstream Zed release. See [LICENSE](LICENSE).
