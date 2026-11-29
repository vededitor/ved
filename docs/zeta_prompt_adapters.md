# Zeta prompt translation and dependency contracts

The `zetaprompt` module translates the production code in rank 34,
`crates/zeta_prompt/src/zeta_prompt.rs`, at Zed commit
`1ee5d079e0c70319134f3579db345be210b808bb`. The implementation covers all **104
production function entries** and retains all **284 production comments**.
Production appears in three sections: **1–3149, 4038–4663, and 5316–5521**.
The embedded Hashline tests, variable-edit tests, and final test module are
excluded; production functions after the first two test modules are included.

## Implemented behavior

All nineteen formats retain their source names, token limits, stop markers,
training delimiters, special-token detection, and dispatch decisions. The
`parse_format` helper performs case-insensitive exact matching before substring
matching and rejects ambiguous matches. `deserialize_format` separately handles
the two Serde aliases (`Zeta2` and `Zeta2.1`), which are not aliases in the source's
substring parser. `default_format` is the Rust default,
`v0131_git_merge_markers_prefix`.

The module implements the source-local logic for:

- Legacy FIM layouts, Git-style merge markers, Seed SPM and Qwen PSM ordering,
  prefill token boundaries, and Zeta1 rendering and cleanup.
- Estimated-token budgets and the 90% margin; event recency selection; stable
  related-excerpt priority and original rendering order; omitted-row ellipses;
  closest-diagnostic selection and snippet truncation.
- Zeta2/Zeta3 cursor-region selection, range rebasing, UTF-8 byte-column clipping,
  duplicate-context filtering, and current-file excerpt selection.
- Hashline checksums, borrowed command parsing, endpoint validation, original-line
  replacement/insertion semantics, newline preservation, and patch-to-command
  encoding with local coordinates independent of patch-header line numbers.
- Variable-edit context matching, content-based unified-diff hunk parsing,
  reverse edit application, changed-span detection, cursor rebasing, and
  expansion of ambiguous prefix/suffix context.
- Multi-region and hashed-region orchestration, required cursor-context budget
  admission, skip-versus-stop selection rules, expected-output dispatch, cursor
  extraction, patch normalization, and error propagation.

The source's behavior is preserved even where its comments describe a different
policy. `clean_zeta1_model_output` returns the whole response when boundary
markers are absent. Hashline patch conversion updates (and may clear) its
optional cursor position on each added line. Ordinary related-context selection
stops at the first candidate that does not fit; hashed-context selection skips
an oversized optional candidate and continues. The exact comments are retained
in `source_comments.v`, with adapted explanations beside the V logic.

## Ownership mapping

| Rust representation | V representation |
| --- | --- |
| `Arc<Path>`, `Arc<str>` | `SharedText` containing `sync.arc.Arc[string]` |
| `Vec<Arc<Event>>` | An owning `[]arc.Arc[Event]` |
| Independent `String`, `Vec<T>` values | Owning V strings and arrays with normal move checking |
| `&str`, borrowed excerpt, borrowed command content | `&^a string`, `CurrentExcerpt[^a]`, `ResolvedRegion[^a]`, and `ParsedCommands[^a]` |
| `&mut String` | `mut TextBuffer` with one owning string field |
| `Range<usize>`, `Range<u32>` | Copyable half-open `ByteRange` and `RowRange` values |
| `Option<String>` plus a dependency error | `!OptionalText`, whose `value ?string` preserves absence separately from failure |

Cloning `SharedText` or a prompt input clones its Arcs; it does not copy shared
path/text payloads. Arc cleanup releases the payload after its last owner exits.
An explicitly cloned owned DTO has independent arrays and strings where the
Rust `Clone` implementation does. Read-only operations borrow through reference
parameters. Mutation uses `mut`; functions accepting owned prompt collections or
parsed output consume them. Returned owned strings and collections transfer to
the caller.

Borrowed views retain the original source lifetime. A resolved context is an
addressed string slice, not an independently owned copy. `ParsedCommands` owns
its command list and borrows the raw response; scalar content ranges select
substrings from that borrowed response. Hashline hunk buffers likewise retain
byte ranges into the caller's patch instead of manufacturing duplicate owners.

`TextBuffer` is needed because the compiler currently rejects `mut string`
parameters, even though the ownership documentation contains that illustrative
signature. It preserves the source's borrowed mutable accumulator. The port has
no `unsafe` blocks, manual frees, or disabled ownership checks.

Two equivalent single-return forms avoid a compiler cleanup bug exposed during
validation: the original V translation of Zeta1 cleanup and the empty-marker
encoder caused the compiler to emit the same local-string destructor twice on
an early branch return. Their final V code computes the branch result and
returns after the branch's lexical cleanup. The resulting text and ownership
transfers are unchanged.

## Missing sibling modules

The user-requested file declares four sibling modules. Their algorithms are
outside this source translation and are represented by the typed `Adapters`
record. Default callbacks return `missing adapter: ...` errors. They do not
fabricate marker transformations, apply pretend patches, or return successful
no-op results. Basic legacy, Seed, Hashline, variable-edit, budgeting, and Zeta1
operations work without these adapters when the input supplies precomputed
ranges.

| Adapter field | Source dependency and contract |
| --- | --- |
| `compute_ranges` | `excerpt_ranges::compute_editable_and_context_ranges`; borrows text/syntax ranges and returns the model-budget editable/context ranges |
| `compute_single_file_range` | `multi_region::compute_v0327_editable_range`; returns the current-file editable span |
| `write_marked` | The four `multi_region::write_editable_with_markers*` variants; returns marked text using the requested `MarkerStyle` and cursor marker |
| `marker_offsets`, `nearest_marker_number`, `marker_tag` | Multi-region marker layout, nearest marker selection, and absolute/relative tag generation |
| `apply_marker_span` | The four `multi_region::apply_marker_span*` variants; returns actual replacement text or an error |
| `encode_marker_span` | `multi_region::encode_from_old_and_new_v0316/v0317/v0318`; borrows old/new text, cursor, and output terminator |
| `hash_context` | `hashed_regions::build_marker_table` and `locate_cursor_in_related_files`; returns the complete marker table and optional cursor location |
| `hash_markers`, `render_hash_snippet` | `hashed_regions::markers_for_text` and `write_snippet_with_markers`; marker IDs/offsets and actual rendered snippet |
| `related_patch_path` | `hashed_regions::related_file_patch_path`, rendered by joining its path components with `/` |
| `parse_hash_patch`, `encode_hash_patch` | Hashed related-file model-output and expected-output conversions |
| `apply_diff` | `udiff::apply_diff_to_string_with_hunk_offset`; returns new text and optional first-hunk offset |
| `unified_diff` | `udiff::unified_diff_with_context`; receives normalized old/new strings, absolute row starts and old-region context count |
| `encode_cursor_in_patch` | `udiff::encode_cursor_in_patch`; returns the actual cursor-bearing patch |

All callbacks synchronously borrow their inputs and return owned results. They
may not retain borrowed pointers after returning. Adapter errors propagate to
the caller. A missing cursor excerpt, unsupported Zeta3 format, or an exhausted
prompt budget remains an absent `OptionalText.value`, not an adapter error.
`parse_zeta2_model_output` explicitly rejects hashed-region output and directs
callers to the patch-returning API, because a jump edit may target another file.

`SnippetMarkers`, `HashMarker`, `RelatedFileCursor`, `RangePair`, and
`DiffApplication` retain the data needed for these contracts. `marker_table_index`
implements the trivial lookup for the externally supplied table. No service
process, network request, filesystem write, or Rust execution is hidden behind a
placeholder.

## Coordinates and text contracts

Text is valid UTF-8, as Rust `str` requires. Offsets and columns count bytes;
row ranges are half-open. `floor_char_boundary` prevents column/prefill clipping
inside a UTF-8 code point. Rust line splitting omits a final empty line and strips
CR only when followed by LF. Hashline whitespace recognizes Unicode
`White_Space`, matching Rust rather than V's ASCII-only `trim_space`.
Line references retain an unsigned 64-bit index and accept the Rust numeric
parser's leading plus sign; out-of-range references are ignored before indexing.

Paths enter as native lossy UTF-8 display strings. The current implementation
uses POSIX `Path::components` semantics, including root components, repeated
separators, leading `.` and lexical `..`. This matches the validated Linux target.
A Windows host must supply native path-component adaptation if it needs drive,
UNC, or backslash path semantics; source-local prompt decisions are unchanged.

## Build and validation entry points

```sh
V_COMPILER=/absolute/path/to/v_ownership_serial ./scripts/test_zetaprompt.sh
V_COMPILER=/absolute/path/to/v_ownership_serial ./scripts/test_zetaprompt_asan.sh
V_COMPILER=/absolute/path/to/v_ownership_serial python3 scripts/check_zetaprompt_ownership.py
```

The first runner builds each targeted V suite directly with `-ownership
-enable-globals -nocache -no-parallel`. The sanitizer runner adds `-gc none` and
AddressSanitizer and checks invalid accesses and double frees; leak detection is
separate because V standard-library values can remain GC-managed in that mode.
Ownership fixtures verify moved owners and escaping borrowed views at the public
API. The canonical function/comment map is also checked by the repository's
shared translation checker. `example_summary()` creates a real Seed prompt for
the combined application.


Final runtime, shared-library, and compiler-rejection results are recorded in
`zeta_prompt_validation.md` and `zeta_prompt_validation.json`. The separate
`zeta_prompt_ownership_validation.json` is the authoritative current public-API
rejection report; an accepted invalid fixture is recorded as a failed check.
