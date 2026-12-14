# Hashed regions translation

`hashedregions` translates rank 299, `crates/zeta_prompt/src/hashed_regions.rs`, from Zed commit `1ee5d079e0c70319134f3579db345be210b808bb`. Its production range is lines 1–968; the inline Rust test module is excluded. The machine-readable map identifies all 31 production functions, including the nested trailing-deletion helper, and all 135 source comment tokens. The code and exact comment ledger retain GPL-3.0-or-later attribution.

## Implemented behavior

The module computes the source's seeded FNV-1a hashes directly, emits four low-order base64 groups, reseeds collisions across the entire context table, and provides the editable-only table variant. Rendering and parsing retain the source's framing newlines, two-tag pairing, intermediate-marker removal, malformed-tag errors, same-marker handling, and cursor placement at byte boundaries.

Cursor lookup maps the input excerpt's UTF-8 byte offset into related-file rows and columns. Normalization replaces an uncovered cursor file's excerpts with a shared synthesized window, or prepends a new file. Contiguous excerpts merge only when file index, adjacent excerpt index, and row boundary all match. Marker offsets include any inserted separator newline.

Patch assembly validates marker identity, snippet identity, and range order; normalizes the replacement newline to the original span; rejects suspicious trailing deletion; preserves first-seen snippet order and stable edit-start ordering; and skips overlapping edits. The actual Rust cursor precedence is retained: the last accepted cursor in a snippet wins, and the first cursor-bearing snippet supplies the overall result. Hunk encoding handles each hunk independently, skips missing files and unresolved contexts, preserves patch order, and emits exactly one output terminator. The first matching context snippet for a path is selected, matching the source even when a later disjoint snippet could resolve the hunk.

## Ownership

All builds and tests use the current unmodified V compiler with `-ownership` and named apostrophe lifetimes. Owned strings, arrays and records move. `Marker` and `SnippetMarkers` allow explicit clone because the Rust marker table derives `Clone`; resolved cursor and edit records are move-only. Scalar ranges and ordering keys are copyable.

`MarkerView['a]` and the parse-snippet carrier retain named source loans. Explicit reference-returning producer helpers make escaping a local table/input fail in the current compiler. `nearest_marker_id` remains a direct borrowed string result.

Current upstream V nevertheless accepts two aggregate-owner moves that Rust would reject: moving the input while parse snippets exist, and moving a marker table while a marker view exists. The original reproductions remain in `hashedregions/compiler_probes/`; they are recorded as accepted compiler limitations, not counted as passing negative tests. Safe retaining guards cover both cases. A parse snippet holds an Arc clone of the original excerpt without copying its bytes; the first merge materializes owned text. A marker lookup makes a documented copy of just the selected marker vector and owns it through an Arc; `view.markers()` borrows that immutable guard. Thus early source-owner destruction cannot invalidate either data view. Exact pointer identity, owner counts, early-destruction behavior and final Weak expiry are regression-tested. This extra marker-vector allocation is an ownership adaptation, not the Rust lookup's allocation behavior.

`ParseSnippets['a]` owns the vector of borrowed/owned snippets and retains its input loan. Consuming carrier helpers keep whole aggregates intact and explicitly release temporary snippet guards after parsing or encoding, including error paths. Marker-table arguments and returned owned strings have genuine move rejection controls.

The existing `zetaprompt` DTO exposes immutable fields. Cursor normalization rebuilds its outer records, preserving Arc payload identity and all unaffected input fields. The replacement operation uses an explicit dereferenced mutable slot, avoiding the upstream compiler's incorrect C lowering for whole-record assignment to a mutable parameter. This remains an exclusive caller-owned slot; the replaced record is destroyed once and the replacement moved once. Exact Arc-count and Weak-expiry regressions cover the operation.

Candidate byte offsets are mapped to line numbers before invoking the sibling line-number disambiguator with a noncapturing identity function. This avoids introducing an owning raw closure environment while preserving first-candidate tie selection and the single-candidate fast path.

Negative controls check consumed marker-table arguments, escaped parse-snippet and marker-view lifetimes, and returned-string moves. A positive executable verifies borrowed reads, subsequent consumption, and explicit independent clones.

## Dependency boundaries

No function from the assigned Rust file is a placeholder. The module uses these existing translations:

| Rust dependency | V dependency | Boundary |
| --- | --- | --- |
| Input, related-file/excerpt DTOs and shared text | `zetaprompt` | Real shared Arc payloads and existing context-source enums. |
| Block segmentation and intermediate-tag stripping | `multiregion` | Existing complete algorithms. |
| Diff parser, context candidates, disambiguation and patch text | `unifieddiff` | Existing translated algorithms and its documented line-diff adapter. |
| Rust string line iteration | `reorderpatch.source_lines` | CRLF handling and omission of a phantom terminal line. |
| Rust native lexical path operations | Local typed path helpers | Unix and Windows component/prefix semantics, independent of the current test host. |

`unifieddiff` currently supplies an exact-LCS fallback where its external `imara_diff` histogram engine is absent. It emits valid minimal line edits, but ambiguous repeated-line tie selection can differ from native imara; that existing sibling adapter remains the integration point. No hash or span service is stubbed.

Native path helpers preserve Unix roots and leading `.` and Windows drive, UNC, device and verbatim prefixes. Only drive-letter identity is case-insensitive; ordinary components and UNC server/share names remain case-sensitive. Ordinary Windows paths recognize both separator forms; verbatim paths recognize backslashes. Reconstruction uses native path joining rather than inserting `/` blindly. Native OS paths containing non-UTF-8 bytes remain outside the shared prompt DTO's UTF-8 string representation.

## Validation

The focused gate is:

```sh
V_COMPILER="$PWD/build/toolchain/v/v" \
VTOOLS_CACHE_DIR="$PWD/build/toolchain/tools_cache" \
python3 scripts/validate_top400_batch3.py --module hashedregions
```

The gate verifies the exact source blob, function/comment maps, every production declaration, behavioral tests, expected diagnostic text on negative ownership controls, and a compiling/running positive control. It uses `-ownership -enable-globals -no-parallel -cc gcc -gc none -nocache`. Validation status and the exact compiler revision are recorded in `hashedregions_translation.json` after completion.

The completed focused gate uses **V 0.5.2 5f62b50**, upstream revision `5f62b5079ebf2dea05773c4f9a606dced7345d60`, with unmodified compiler sources. It passes all production declarations, **22 behavioral groups**, **4 strict negative ownership fixtures**, and **1 positive ownership executable**. All 22 groups also pass AddressSanitizer and UndefinedBehaviorSanitizer. Leak detection is disabled for standard-library allocations under `-gc none`; exact Arc counts and Weak expiry still verify the guards' resource lifetimes.

Both separate aggregate-owner-move probes compile with exit code 0 on this revision. They are preserved as known compiler limitations and excluded from passing-negative totals. `MarkerView` has a retained custom destructor because the compiler omitted automatic destruction of its nested `Arc[[]Marker]` field; the final Weak-expiry test detects that omission. The guard's own destructor uses the unmodified standard Arc release operation.
