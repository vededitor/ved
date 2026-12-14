# Split-commit evaluation generation

`splitcommit` translates all **33 production functions** and **141 production comment entries** in `crates/edit_prediction_cli/src/split_commit.rs`, rank 130, at Zed revision `1ee5d079e0c70319134f3579db345be210b808bb`. The source map includes the helpers after the main command implementation. The indexed comments remain in `source_comments.v`; the source's inline test module and its separate `#[cfg(test)]` weighted-selection helper are excluded from the production inventory.

## Local behavior

The module implements split-point parsing and validation, fractional/index clamping, service-file filtering, submodule/gitlink detection, bounded random split sampling and classification into FIM, nearby same-file, distant same-file and cross-file examples. Kind-constrained sampling first eliminates impossible candidates, shuffles the remaining candidates, and performs the source's bounded attempts at each candidate. `NoMatchingSplitPointError` remains a distinct error type so the CLI skips an expected missing kind even under the keep-failures policy.

Splitting selects the prefix's ordered edit indices, preserves the appropriate contiguous comment header for the target hunk, and removes trailing group comments from the source patch. Human-edit reconstruction implements every equal/replace/insert/delete branch from the source: it accumulates weighted UTF-8 character-boundary candidates, reconstructs a partial line, optionally retains a sufficiently similar source suffix, inserts the partial source addition and matching target deletion, and adjusts hunk counts. The source's character-match count divided by byte-length sum in `fuzzy_ratio` is retained, including its behavior for multibyte text.

Cursor sampling preserves the order of random draws, the 80/20 source/target preference, fallback selection and optional saturating jitter. Cursor columns and line lengths retain the source's byte-based semantics. Excerpt selection checks the last source edit, matching target hunks and then matching source hunks, with the deletion-only and addition-only fallbacks. Cursor marker insertion clamps to a valid UTF-8 boundary.

The CLI implements default stdin input, empty-line skipping, per-line contextual errors, optional repeated sampling with wrapping seed addition, per-commit serialized-output deduplication, skip/keep policy, progress and flush requests, and final JSON Lines assembly. `num_samples = 0` still obtains the source's base seed and advances the processed-commit count. Generation normalizes the group header, builds the example name and revision, obtains the cursor excerpt before clearing a zero-split target, validates an explicit kind and fills every `ExampleSpec` field from the source.

The port uses 64-bit values for Rust `usize` inputs and counters, matching the supported 64-bit native validation target. Numeric parsing preserves Rust's accepted integer/decimal forms, checked integer overflow and saturating float-to-integer conversion. The small `rust_lines` helper preserves Rust's LF/CRLF and terminal-empty-line behavior rather than using a broader line splitter. Rust Unicode whitespace is implemented directly. `char::is_alphanumeric` uses the same Alphabetic/Number range table as the existing `languagebuffer` translation, including combining marks: [the Unicode provenance record](language_buffer_unicode.json) records Rust 1.100.0, Unicode 18.0.0 and the source hash; [the Rust MIT notice](rust_unicode_LICENSE-MIT) is retained. That Rust version is specified by the pinned Zed checkout's `rust-toolchain.toml`.

## Typed external adapters

`Engine` holds the native context and a typed `SiblingApi`. Its defaults return a named unavailable error for every operation that needs an untranslated sibling or native service. Successful patch parsing, edit extraction, diff calculation, random generation, JSON serialization or file access is never fabricated by a production placeholder.

| Adapter group | Required native or sibling behavior |
| --- | --- |
| `parse_patch`, `render_patch`, `extract_edits`, `locate_edit`, `edit_locations` | The `reorder_patch` parser, renderer and edit-index semantics. Projections preserve hunk ranges, filenames, inherited-filename state, comments and all four patch-line kinds. Edit locations must contain valid hunk/line indices and source/target line numbers. |
| `tokenize`, `diff_tokens` | Default to the local `predictionworddiff` tokenizer and Myers operations with old and new token ranges. |
| `diff_chars` | Supply `similar::TextDiff` character operations. Equal ranges count Unicode scalars. |
| `new_rng`, `random_range`, `random_bool`, `shuffle`, `entropy_seed`, `close_rng` | The source's seeded `StdRng` or unseeded thread RNG and its draw/shuffle semantics. Range endpoints are inclusive. `None` selects the unseeded source; `Some(seed)` must preserve the original seeded algorithm for reproducibility. The V module determines every draw's placement and parameters. |
| `open_reader`, `next_line`, `close_reader` | Stdin for `"-"` or a filesystem buffered reader. `next_line` returns an owned decoded line without its line terminator, a distinct EOF flag, or a read/decoding error. Native path representation and platform filesystem behavior remain the host's responsibility. |
| `decode_commit`, `encode_example` | Serde-compatible annotated-commit decoding and complete `ExampleSpec` JSON serialization, including the requested pretty/compact mode. Deduplication compares the actual serialized strings supplied by this adapter. |
| `write_output`, `stderr` | The actual filesystem/stdout write, stderr writes and requested progress flush. Output path `None` selects stdout. Native errors propagate through the source's contextual error paths. |

`SplitCommitArgs`, `AnnotatedCommit`, `Patch`, `Hunk`, `EditLocation`, `DiffOp` and `ExampleSpec` are typed owned projections of sibling values. CLI argument registration/derives, serde derives, the operating system streams and the missing crates' algorithms are outside this source file. An application must connect the callbacks before invoking generation or the command entry point. The fixture adapters in `behavior_test.v` provide controlled patches, edit locations, token/diff results, RNG draws, JSON and I/O for tests; their deliberately small fixture renderer and tokenizer are not installed as production implementations.

## Ownership and cleanup

Patch data, strings, token lists, candidate arrays, generated examples and output lines are ordinary owned V values. Methods borrow their inputs, move newly created data into their result, and use explicit deep clones where Rust retains or clones an owned value. Explicit optional result structs own their payloads; they do not return a reference into a temporary aggregate through a compiler projection gap.

`Engine` owns a real `sync.arc.Arc[NativeState]`; cloning an engine retains that same native allocation. The native state invokes its supplied release callback when the last owner is dropped. Its opaque handle identifies a host-owned resource and is always protected by that Arc; it is not used in place of an owner. Borrowing the native state through `Arc.get()` is tied to the engine's lifetime, and the escape fixture verifies that returning it from a local engine is rejected.

`RandomSource` and the private `InputReader` are unique, non-cloneable owners of their native handles. Each retains an engine clone for the whole handle lifetime. Their `Drop` implementations close the active handle while the context is alive, then release the retained engine; successful completion, early returns and errors all use this path. `Engine.drop`, reader cleanup and RNG cleanup call the owned field's `drop()` directly. This avoids a compiler lowering behavior where passing an Arc-containing field to the generic `drop_owned` helper could retain a clone instead of releasing the original field. The focused resource test observes the actual engine strong count changing from two to one and the RNG close callback running once after a move into a consuming function. CLI failure tests check that open readers and RNGs are closed on the relevant error paths.

Callbacks receive only a borrowed native context for the duration of the call. A host that starts asynchronous work must retain its own owner; this CLI's source operations and adapter calls are synchronous. Host adapters that successfully allocate readers or RNGs must also supply their corresponding close callback. The default close callbacks allocate nothing and are paired with factories that report unavailable.

## Validation

Validation uses the unmodified upstream **V 0.5.2**, revision `369a19248be1d70ae9f36d0c5473496f9df6024f`, through `v -ownership`. The complete declaration gate uses `-W -gc none -no-parallel -cc gcc -no-skip-unused -shared`. Twelve focused behavior groups cover parsing and numeric edges, service/gitlink classification, Unicode and weighted candidates, hunk headers, split retries/classification, cursor/excerpt fallbacks, partial human edits, every diff operation kind, example generation, sample seeds/deduplication/progress, I/O errors and real resource release.

```sh
python3 scripts/audit_top200_batch_110_165.py /workspace/scratch/b4ce3ed7f57a/zed-upstream --module splitcommit
python3 scripts/validate_top200_batch_110_165.py --module splitcommit --sanitizers
```

Behavior binaries run with address and undefined-behavior sanitizers. Ownership fixtures require rejection of a moved `RandomSource` used again and an escaping borrow from a local native owner; the positive control retains the parent across an owned argument and verifies shared ownership and deep cloning. The positive control also compiles and executes natively under the sanitizers. Each compile uses a fresh temporary directory. The driver records the source fingerprint and results under `build/top200_batch_110_165/splitcommit`. Leak reporting is disabled under the batch's `-gc none` policy; invalid accesses and undefined behavior remain fatal. These checks validate the translated policy and ownership with controlled native inputs; complete native CLI operation still requires the missing adapters above.
