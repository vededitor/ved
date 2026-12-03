# Buffer code generation: ownership and integration

This module translates the production code of rank 100 in `top 200.txt`,
`crates/agent_ui/src/buffer_codegen.rs` at Zed commit
`1ee5d079e0c70319134f3579db345be210b808bb`. The production section is lines
1–1640. All 43 production functions and 26 comments are mapped; the two
test-support inspection helpers and the trailing inline test module follow the
ranking file's exclusion policy. The original comments are retained in an
indexed ledger, and adapted explanations appear beside the corresponding V code.

## Executable source logic

`BufferCodegen` creates alternatives, switches their activity, retains the seen
indices, forwards only the active alternative's notifications/events, restarts
all configured models, and coordinates transformation and initial-transaction
undo. `CodegenAlternative` owns one generation, its captured snapshots, edit
history, provisional/final diff, explanation/failure, completion and metadata.

The generation's explicit `poll()` continuation preserves the Rust asynchronous
branches. Context and provider streams can remain pending. Before text rewriting
begins, the selected range is resolved in a fresh snapshot. Incremental text is
filtered, measured for latency, reindented, sent through the external streaming
diff engine, and converted to anchored edits by V code. The local code groups
agent transactions, retains equal ranges, rebuilds line highlighting and waits
for the final regular diff even after streaming fails.

Tool preprocessing also remains V code: it handles message IDs, token usage,
partial inputs, duplicate rewrite IDs, shortening or invalid UTF-8 suffix
boundaries, failure/rewrite ordering, incomplete EOF, and interruption by maximum
tokens or refusal. Tool replacement payloads bypass Markdown/cursor filtering.
The plain-text `delete` shortcut skips the context/provider request but retains
the provider lookup, empty stream, diff, telemetry and completion decisions.

`StripInvalidSpans` owns its buffered fragments. Its queue supports pending,
items, errors and EOF, including markers split across arbitrary chunks. The
upstream final-line behavior is retained: the original final line is emitted
when its cursor-stripped counterpart is used to test the closing fence.

## Native and sibling-module contracts

`NativeApi` is the typed boundary for functions defined outside this Rust file.
Operations that require a native implementation return a descriptive error by
default. Empty registry/settings values denote absence; they do not simulate a
successful edit, provider request or completed asynchronous task.

| Callback family | Required behavior |
| --- | --- |
| `snapshot`, `resolve_anchor`, `anchor_at`, `point_to_buffer` | Return an owned immutable snapshot and preserve native versioned anchor bias/offset semantics, including multi-buffer excerpts. Offsets are UTF-8 bytes. |
| `old_buffer`, `old_language`, `language_at`, `suggested_indent` | Select the last underlying buffer in `range_to_buffer_ranges`, create its normalized local copy with line-ending/language/registry metadata, and supply actual language/indentation values. Missing indentation suggestions may fall back to the selected line's indentation. |
| `prompt`, `tool_schema` | Run the sibling PromptBuilder transformation method and normalized JsonSchema generation. The `tools` flag selects the system-prompt variant; ordinary prompting includes the user's prompt. |
| `parse_tool_input` | Implement the language-model input object's partial-input/Serde parsing, returning `replacement_text` or `message` as selected by the tool name. Omitted fields have empty-string defaults. Incomplete parse errors are ignored by V; completed errors are reported. |
| `poll_context`, `open_stream`, `poll_stream`, `stream_metadata` | Return actual readiness and provider events. Context content precedes the final user prompt. A stream resource remains owned until completion/cancellation. Ordinary text mode delivers the already-converted LanguageModelTextStream events and its shared usage/message metadata. |
| `new_diff`, `push_diff` | Own the sibling `StreamingDiff` and `LineDiff` state. Each push returns its incremental character operations and full current line operations. A final push includes the pending text, `StreamingDiff.finish()`, and `LineDiff.finish()` exactly once. |
| `line_diff` | Complete the sibling regular line-diff calculation and return half-open row ranges relative to the supplied old/new strings. V offsets those ranges and creates the source's inclusive deleted-row ranges and inserted anchors. |
| Transaction/edit callbacks | Perform the requested operation before returning. `end_agent_transaction` returns an absent ID for no transaction. Edits in one batch use their original anchor coordinates. Undo/forget/merge/preview must preserve the native transaction semantics. |
| Subscription callbacks | Return owned observation/event subscription tokens. Queue native callbacks for delivery to `handle_buffer_event` or the foreground pump after the current locked operation returns. Do not reenter the same alternative while its state lock is held. |
| Telemetry/report callbacks | Receive the source's response event, Anthropic editor-response report and completion usage event, retaining absent IDs/latencies/errors distinctly from empty values. |
| `release_resource`, `release` | Release the adopted native resource or host exactly once after its last V owner is gone. Closing a live stream/context/diff must cancel its pending native work. |

The host should call `BufferCodegen.poll()` on foreground wakeups. Individual
alternatives can instead be polled directly and their `take_events()` consumed
by the embedding entity. Buffer mutation and batch-diff callbacks are completion
boundaries: a native executor may perform their work elsewhere, but the callback
returns only when the corresponding Rust awaited result is available. No
production native editor, renderer or provider is supplied by these placeholders.

## Ownership

The module requires unmodified V `-ownership`. Owned strings, requests,
collections, edits and continuations move by value. Immutable inputs use `&`;
mutations use `mut` or a scoped shared-state lock. Host, native resource and
alternative identities use real `sync.arc.Arc`; cloning retains the allocation
instead of copying the native object. `WeakAlternative` uses `sync.arc.Weak`,
and upgrading cannot resurrect a destroyed alternative.

Rust's `active_alternative()` returns an App-scoped borrowed entity reference.
The V accessor returns a retained `CodegenAlternative` lease. This deliberately
avoids an unenforced raw reference into an owning array in the current compiler;
the result stays valid across switching, moving or dropping `BufferCodegen`.
Other App-scoped views return independent snapshot values or retained resource
leases so a lock guard never escapes. Explicit `&Resource` borrows are checked
by negative compile fixtures.

Replacing a generation cancels its owned context/stream/diff resources. A
matching transaction-undone event does the same and emits `Undone`; Stop clears
equal ranges, derives Idle/Done from the diff and emits `Finished`. The final
alternative owner destroys all remaining state and native leases. The small
`shared_cleanup.h` shim only destroys the now-unlocked private V shared wrapper
and frees that allocation after payload destruction. Its layout uses `offsetof`
and its deallocation uses V's allocator. The narrowly scoped unsafe calls are
destructor operations; they do not disable or evade ownership checks.

## Validation and limits

The module is compiled as a shared library with `-no-skip-unused` so all
production declarations are checked and compiled. Nine focused behavior tests
cover arbitrary two-boundary stream chunking, EOF/pending/error behavior,
context waiting, indentation/blank lines, Unicode Delete, requests/telemetry,
incremental UTF-8 tools, ordering/interruption failures, cancellation,
stream-error final diff, undo and final native-owner release.

Seven negative ownership fixtures require exact-line move/borrow/reassignment
diagnostics; a positive program verifies clones, retained native identity and
filter execution. The behavior executable also runs under AddressSanitizer with
leak detection disabled. These checks validate the translated control flow and
ownership using typed in-memory native adapters; they do not establish complete
Zed GUI/provider integration or reproduce the excluded upstream test suite.

Run from the repository root:

```sh
V_COMPILER=/path/to/v_ownership bash scripts/test_buffercodegen.sh
V_COMPILER=/path/to/v_ownership python3 scripts/check_buffer_codegen_ownership.py
python3 scripts/record_buffer_codegen_translation.py /path/to/zed/crates/agent_ui/src/buffer_codegen.rs
```
