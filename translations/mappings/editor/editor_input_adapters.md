# Editor input: source, ownership and adapter contracts

This module translates rank 79, [`crates/editor/src/input.rs`](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/editor/src/input.rs), at the revision pinned by `top 200.txt`. All 52 production function bodies are mapped, including the two local comment-range helpers. The two test-support helpers are excluded under the existing repository policy. The 116 source comments are preserved exactly in `source_comments.v` and accompanied by adapted comments in the implementation files. The inventory also records 11 production macro sites, 165 closures and one derive.

## Implemented decisions

The V code implements input enablement and replay, language-aware autoclose and surround, quote counting, emoji shortcode scanning, read-only selection filtering, adjacent edit handling, linked edit collection, cursor and autoclose-region updates, completion/formatting ordering, newline insertion and neighboring-line insertion, comment/documentation/list continuation, word and line deletion orchestration, line and block comment toggling, syntax unwrapping, snippets, pending input and the complete EntityInputHandler/IME decision logic.

UTF-8 byte positions and UTF-16 coordinates are separate. Conversion and clipping preserve surrogate boundaries. Comment delimiter trimming uses Unicode White_Space where Rust uses `trim_start`/`trim_end`; literal-space-only `trim_*_matches(' ')` sites retain that narrower behavior. Empty list items, Python REPL markers, overlapping comment delimiters, multiple cursors, disabled input and empty accessibility replacement ranges retain their individual branches.

The Rust closures in this file are synchronous iterator or transaction closures. Their state is represented by concrete V arrays, scalar snapshots and helper calls. No source-local closure or editing algorithm is replaced with a callback that merely labels an operation.

## Ownership

`Editor`, `EditRequest`, `EditResult`, `CommandResult` and `FormatTask` are unique owners. Read-only operations borrow receivers and inputs with `&`; mutations use `mut`. Snapshot, range and selection arrays are explicitly cloned when two independent owners are required. Persistent optional highlight arrays are read through an immutable receiver and cloned before a mutating operation; taking an owning option out of a mutable field would consume it.

`Text` represents Rust `Arc<str>` with a real `sync.arc.Arc[string]`. Cloning `Text` shares its allocation. The externally available `copy_string()` returns an independent owned string: the current compiler does not reject every move while a returned Arc-payload reference remains live. The module therefore exposes no borrowed payload-return API. See the separate compiler-limitations note and recorded probe.

`Host` clones share an Arc allocation containing the native context and its capture-free API table. The last host owner calls `release_host`. Native function pointers must not carry V closure environments; retained native state belongs to this explicit context lease.

The on-type-formatting result is a unique `FormatTask`. Abandonment cancels and releases its ticket. Successful detachment transfers a concrete `DetachedFormat` containing a real host clone to the executor; failure leaves the task cancellable. The scoped formatting helper explicitly defers its idempotent drop so the error-logging branch also releases the ticket. Formatting failures are logged and editing continues through completion and prediction refresh. The executor must retain the transferred host capture until the detached operation completes or is cancelled.

## Native and sibling-module boundaries

Every default `NativeApi` callback fails with an explicit error or panic. No missing backend reports successful editing, successful task scheduling or an empty successful result. The defaults permit compilation while identifying exactly which external implementation is missing.

| Boundary | Required behavior |
| --- | --- |
| `Snapshot` | Supply the exact flattened multi-buffer text, excerpt-to-buffer spans, editable capabilities, scoped language settings/classifier IDs, syntax pairs/ancestors and indentation metadata. Returned data is owned and must remain usable independently of the native snapshot. |
| `apply` | Perform the requested buffer edits with the requested autoindent and coalescing mode. Return a new snapshot and one authoritative position per input anchor, in the same order. Resolve linked-buffer edits against their optional `source_version`; `none` means the current snapshot. An explicit revision identifies edits captured before earlier edits in the same transaction. |
| Cached linked ranges | `EditRequest.linked_ranges` is the current owned cache. `EditResult.linked_ranges` must rebase every base and linked range through the edit, using the underlying buffers' original anchor biases. This is required after both primary and linked edits, so successive keystrokes do not use stale ranges. A refresh notification alone is insufficient. |
| Selection operations | `adjusted_selections` performs the sibling editor's adjustment. `resolve_wrapping_selections` resolves the post-edit selection around display blocks without changing count. `select` canonicalizes selections and honors scroll/completion effects; its final boolean distinguishes preserving existing IDs from allocating fresh IDs for `select_ranges`/`select_anchor_ranges`. The V wrapper updates the newest selection and invalidates local autoclose regions after canonicalization. |
| Native commands | `command` borrows the current `Editor` and performs only the sibling methods: beginning/end-of-line selection, backspace, delete, cut and rewrap. It returns a complete `CommandResult`, including the snapshot, selections, newest ID, autoclose regions, linked ranges, both highlight sets, IME transaction and temporary ranges. These fields cannot be omitted when the command changes their anchors. Rewrap uses override-language-settings and preserve-existing-whitespace, with no line-length override. |
| Snippets | `has_project` reports project presence and `snippets_for` returns owned named candidates for the requested optional language. V checks project presence, selects the first matching name, and produces the exact missing-project and missing-snippet errors. The external parser returns owned text/tabstops; insertion returns the same complete state update. |
| Language helpers | Provide the exact character classifier, emoji registry/emoji-word classifier and Rust-compatible ordered-list regular-expression capture. Invalid regexes and absent captures return `none`; they are not successful matches. |
| Buffer lines | `buffer_line_target` performs the source's excerpt-to-underlying-buffer row conversion. It returns the next underlying row's offset and buffer length; V applies the source's clamp. It must not substitute the end of an excerpt for the end of the underlying buffer. |
| UI/IME geometry | Supply actual text layout and display coordinates. `hit_test` rejects points outside the last text hitbox and returns the last position map's owned snapshot plus the previous-valid, left-biased byte position. UTF-16 conversion uses that snapshot rather than the current editor snapshot. |
| Transactions and notifications | Serialize callbacks on the UI executor, forbid mutable re-entry, balance begin/end, and implement the typed input events, highlights, notifications, signature help, completions, prediction refresh and linked-range refresh. Composition/pending highlights use a one-pixel, non-wavy underline without a color override. |

JSX versions are collected before editing and consumed by the post-input JSX helper. Asynchronous native edits and linked-range refreshes must return owned `CommandResult` values to the UI executor and call `Editor.apply_native_update` before subsequent input observes the state. The native queue owns the update until delivery; it must not retain a borrowed pointer to the V `Editor`. `captured_ranges()` exposes an independent snapshot of scoped anchor ranges when a synchronous native command needs to remap them.

The small text engine in `behavior_test.v` is a deterministic fixture. It is not installed as a production fallback. Integrating GPUI, actual CRDT buffers, tree-sitter, language servers and the native event loop remains the responsibility of the typed adapters. The module builds as an ownership-checked library with all declarations enabled; this does not claim that the complete native Zed application is connected.

## Reproduction

Use unmodified V source commit `4309b14acf57bfd2acbff8e1329acf11a3ee33f0`, with its ownership-enabled compiler.

```sh
python3 scripts/record_editor_input_translation.py /path/to/pinned/zed
python3 scripts/audit_ranks_75_78_79.py /path/to/pinned/zed --module editorinput
V_COMPILER=/path/to/v_ownership python3 scripts/check_editor_input_ownership.py
```

The validation script compiles every declaration with `-ownership -no-skip-unused -W`, executes the behavioral groups, verifies intended compiler errors for move and active-borrow violations, and executes an owned-snapshot/Arc-sharing control. Its JSON report records the compiler source revision and fixture hashes. The accepted compiler probe is reported separately and is not counted as a passing negative test.
