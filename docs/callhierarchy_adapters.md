# Call hierarchy translation

`callhierarchy` translates all 49 production functions and the production documentation comment in `crates/call_hierarchy/src/call_hierarchy.rs`, rank 110, at Zed revision `1ee5d079e0c70319134f3579db345be210b808bb`. This includes the nested `is_word` function and every helper after the picker implementation. The translation map records source line, owner and V implementation for each function; Rust inline tests are excluded from the production count.

## Local behavior

Incoming/outgoing results are normalized to calls, sites are sorted by their resolved buffer offset, the first site is selected, missing sites fall back to the symbol's selection range, and the displayed count is at least one. Calls receive signature-derived labels first, then grouped language-adapter labels. Results sort by optional display path and byte offset. Paths use visible project names, compact local paths or remote full paths as in the source.

The state machine implements initial preparation, no-symbol/error outcomes, buffer-registration and language-server-work retries, switching direction, clearing query state, child expansion and parent restoration, identity/fuzzy match updates, selected-call validation, same-buffer previews, scroll restoration and primary/secondary confirmation. Confirming clears the saved scroll before opening the target so dismissal does not undo navigation. Source weak-entity checks are explicit live-state checks on the projected runtime; missing or closed views/workspaces cannot receive native effects.

The text helpers retain Unicode whitespace and alphanumeric boundary semantics, collapse indented multiline signatures without spurious block spaces, remove closing/trailing commas, prefer label suffixes, and reject UTF-8-invalid label ranges. `is_word` preserves underscore and uses an allocation-free binary search of the exact Alphabetic plus Number table from Rust 1.100.0, the pinned Zed toolchain, with Unicode 18.0.0 properties. `callhierarchy/unicode_properties.v` owns its copy of the verified table, so classification does not depend on the host's Unicode version or on another translated module. [The provenance record](language_buffer_unicode.json) records the original source hash and exhaustive classification checks; [the Rust MIT notice](rust_unicode_LICENSE-MIT) is retained. Regressions include U+16EA0 and U+3D000, which the previous installed PCRE2 Unicode 16 classifier missed, and verify their effect on symbol boundaries and multiline signature spacing. Fuzzy match positions are byte offsets, grouped using each UTF-8 character's full length.

Width calculations preserve the source row insets, ceiled signature widths, separate-detail gap, path font, and tooltip threshold. Rendered nodes contain the complete source item, footer and tooltip structure, actions, keybinding focus, styles, selection and text content. Syntax highlight IDs and custom background highlight layers remain ordered in `StyledText`; a GPUI renderer resolves theme colors and combines those layers.

## External module boundaries

`Backend`, in a real `sync.arc.Arc`, supplies typed owned requests for missing project/LSP preparation and call queries, language syntax highlighting, language-server symbol labels, fuzzy matching, modal-width settings conversion, text shaping and workspace opening. Each default callback returns a descriptive unavailable error. No placeholder fabricates calls, match rankings, text widths, labels or successful editor navigation. The source logs and tolerates query/label failures; preparation failures also reach the workspace and dismiss. Unavailable geometry prevents applying an incompletely measured result and is reported.

`Runtime` is a typed projection of editor, workspace, picker, theme and native event state. The host provides resolved UTF-8 byte anchors, stable buffer identities, path metadata, fonts and current liveness, and delivers subscription events through `language_server_buffer_registered` and `language_server_work_end`. The source's opaque GUI entity handles and future executor are absent; methods represent execution of each completed callback and the projected effects. A native integration schedules these operations and maps row highlights, focus, notifications, dismissal and opening requests to its event loop. `init` and `register` preserve observer/action registration decisions. `dispatch` routes the source actions to their local handlers.

`CallHierarchySettings` retains the external modal-width discriminant and value; the host implements `ModalWidthContent.to_pixels`. Symbol requests retain the upstream LSP symbol-kind value for the missing language adapter to convert. `Buffer` is an immutable snapshot shared through Arc; native changes produce a new snapshot. Standard byte-point conversion, local home compaction and source path selection are implemented locally.

## Ownership

Rust shared buffer, code-label, candidate-list and service ownership becomes actual V `sync.arc.Arc` ownership. `CallHierarchyItem`, locations, calls and render data implement deep cloning; their nested Arcs retain references rather than aliasing untracked pointers. Requests own their input and can be retained by a native scheduler. View/delegate construction and loading consume their owning inputs, and borrowed helper parameters use references. `buffer_text['a]` borrows a buffer string through its real Arc owner and ties the result to the item's lifetime.

Optional owned entities use zero-or-one vectors, avoiding the compiler's aggregate-option projection limitations. `selected_call` returns an owned clone instead of an aggregate reference that could escape. Native label and editor data remain valid as long as any explicit Arc clone exists. Unicode classification uses local immutable data and requires no native regex FFI or unsafe blocks.

## Validation

Validation uses unmodified upstream V 0.5.2 revision `369a19248be1d70ae9f36d0c5473496f9df6024f` via `v -ownership`. The all-declaration native gate uses `-W -gc none -no-parallel -cc gcc -no-skip-unused -shared`. Focused behavior tests run under ASan and UBSan. Ownership fixtures check production `load_calls` move rejection, a real buffer borrow escaping its local item, and a positive cloned-owner control. The positive control also compiles and runs natively under the sanitizers. Fresh compiler caches isolate each invocation.

```sh
python3 scripts/audit_top200_batch_110_165.py /workspace/scratch/b4ce3ed7f57a/zed-upstream --module callhierarchy
python3 scripts/validate_top200_batch_110_165.py --module callhierarchy --sanitizers
```

The driver writes the actual source fingerprint and pass/fail logs to `build/top200_batch_110_165/callhierarchy`. Leak reporting is disabled consistently with the batch's `-gc none` policy; address and undefined-behavior diagnostics remain fatal.
