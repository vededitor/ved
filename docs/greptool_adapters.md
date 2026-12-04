# Grep tool translation adapters

`greptool` translates every production function and comment from the pinned `crates/agent/src/tools/grep_tool.rs`, including the streaming result loop. `GrepTool` is the public entry type. The source selection, exact function/comment mapping, and ownership description are in `greptool_translation.json`.

## Scheduling and ownership

Call `run` with an owned `Arc[GrepTool]`, `InputSource`, and `EventStream`. The host can schedule this continuation on the GPUI executor. The three suspending boundaries are `InputSource.recv`, `SearchSource.select_next`, and `ParseWatch.changed`; an integration must suspend and resume at these boundaries with the same ordering as the Rust future.

`SearchSource.select_next` must race the next result with user cancellation and return `Cancelled` when cancellation wins. Its implementation also owns the native search producer. It must not detach that task or substitute an eagerly collected result list. `SearchTask` retains the producer and receiver together until normal completion, pagination, cancellation, or failure, then destroys the dynamic owner.

Both callable interfaces require an explicit `drop()` method. Implementations declare `implements Drop, InputSource` or `implements Drop, SearchSource` and release their captured owners in their destructor. This makes capture destruction explicit and testable on the unmodified ownership compiler. Production hook fields are **stateless** function pointers; an integration stores state in the native object addressed by the supplied identifier and provides its matching release function. Do not attach captured V closures to these hook fields.

The input continuation initially owns a project `Arc`, then downgrades it to `Weak` immediately after starting the search. A search can therefore continue producing buffer-owned results after the project expires; resource links are omitted when the project cannot be upgraded. Each result owns its buffer `Arc`. Parse watches and immutable snapshots own native leases, and the snapshot also owns the text it exposes.

## Native and sibling services

`ProjectServices` connects project path style, global exclusions, Rust-compatible glob/regex validation, project search, worktree-specific privacy/exclusions, absolute path lookup, and `MentionUri::Selection` URI encoding. Query creation preserves all flags: no whole-word restriction, caller-selected case sensitivity, no ignored files, no one-match-per-line restriction, full project paths, and no explicit buffer restriction. Global scan exclusions precede private-file patterns.

`BufferServices.metadata` supplies optional file metadata and an owning parse-status watcher from one buffer read. `snapshot` is called only once parsing reaches idle. Snapshot parser hooks supply the smallest syntax ancestor and containing symbols for the requested positions. Missing connected services fail explicitly; a no-op release is appropriate only for an adapter with no native resource.

Context mapping is lazy, with an owning one-item peek buffer matching Rust's `map(...).peekable()`. Skipped ranges are mapped before skipping, merges consume their lookahead, and a full page consumes exactly one extra mapped range before stopping. Symbol and ancestor hooks are never called for later unconsumed ranges.

The module itself implements UTF-8 byte-column point conversion, syntax-ancestor prefix capping, context fallback with saturating row arithmetic, overlapping-context merging, offset skipping, 20-match pagination, filenames, line labels, content/location ordering, and all early-return branches. Markdown inline and code-block formatting are adapted from Zed's Apache-2.0 `util::markdown`; code-block fences exceed every backtick run in the snippet.

`decode_input` preserves the source's unknown-field rejection and defaults. A native receiver returning typed `Input` must enforce the same JSON contract if it uses another decoder. In particular, a misspelled scoping field must fail instead of expanding the search to the entire project.

## Regression coverage

Behavior tests cover query flags and validation order, title/default/unknown-field handling, parse waits and errors, ancestor containment and capping, context merging and offset order, pagination and unread-buffer destruction, privacy/exclusion/fileless branches, status/limit results, clickable locations and fence escaping, UTF-8 columns, cancellation, input failures, actual project weak expiry, and captured-owner weak expiry after each continuation ends. Two single-buffer pagination regressions count the exact symbol/ancestor call order through skipped ranges, merged pairs and the one-item page lookahead. All 13 behavior groups pass the focused gate on unmodified V `5f62b5079ebf2dea05773c4f9a606dced7345d60`. Separate ownership fixtures reject reuse of a moved input and accept borrowing plus actual shared-owner destruction.
