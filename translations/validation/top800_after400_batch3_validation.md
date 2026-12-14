# Ten ownership translations after the first 400 ranks: batch 3

All ten selected sources are complete and were pushed incrementally to `main`.
They were previously untranslated and unreserved at selection baseline
`86f937b4a1d70446a19a1b153fd29bba46e32a04`. Selection begins strictly after
rank 400; the chosen ranks are 714–796. No source from the first 400 ranks is
part of this batch. The selection commit and subsequent branch updates retain
concurrent work from the other session.

The pinned Zed source revision is
`1ee5d079e0c70319134f3579db345be210b808bb`. Source maps cover **121 production
functions**, **380 original production comment tokens**, and **3,672
production-section Rust lines**. Function declarations, complete production
ranges, comment inventories, source blob identities and ranking positions are
audited. Recognized upstream test sections are represented by focused V
behavior tests; the production counts exclude those original test sections.

## Sources

| Rank | Pinned Rust source | V module | Functions | Comments | Behavior groups |
| ---: | --- | --- | ---: | ---: | ---: |
| 714 | `crates/theme_importer/src/vscode/converter.rs` | [`vscodethemeconverter`](../vscodethemeconverter) | 7 | 3 | 8 |
| 715 | `crates/edit_prediction_cli/src/filter_languages.rs` | [`filterlanguages`](../filterlanguages) | 9 | 25 | 12 |
| 724 | `crates/gpui/src/queue.rs` | [`gpuiqueue`](../gpuiqueue) | 25 | 77 | 17 |
| 741 | `crates/editor/src/display_map/custom_highlights.rs` | [`customhighlights`](../customhighlights) | 6 | 0 | 10 |
| 760 | `crates/sandbox/src/util/canonical_path.rs` | [`canonicalpath`](../canonicalpath) | 10 | 107 | 6 |
| 765 | `crates/git_hosting_providers/src/providers/forgejo.rs` | [`forgejohost`](../forgejohost) | 14 | 6 | 7 |
| 781 | `crates/zeta_prompt/src/excerpt_ranges.rs` | [`excerptranges`](../excerptranges) | 14 | 29 | 8 |
| 786 | `crates/ui/src/utils/apca_contrast.rs` | [`apcacontrast`](../apcacontrast) | 6 | 52 | 10 |
| 794 | `crates/util/src/markdown.rs` | [`utilmarkdown`](../utilmarkdown) | 9 | 59 | 7 |
| 796 | `crates/mermaid_render/src/postprocess/accent_colors.rs` | [`mermaidaccentcolors`](../mermaidaccentcolors) | 21 | 22 | 14 |

Each module has `docs/<module>_translation.json`,
`docs/<module>_adapters.md`, and an individual completed validation receipt.
The [completed selection](top800_after400_batch3_selection.json) links them.

## Validation results

Validation used unmodified **V 0.5.3 d2e47e4**, full revision
`d2e47e499b4ebf28bb09d06db79230c9e8dd38ac`, and its explicitly built
`v_ownership` executable. The validator checks the actual compiler's embedded
`@VCURRENTHASH`, the launcher version, the checked-out revision, clean tracked
compiler sources and the executable SHA-256. The separate `@VHASH` bootstrap
identity is also recorded. No compiler patch or downgrade was used.

All production declarations are built, including otherwise unused functions:

```text
-ownership -nocache -b c -cc gcc -gc none -no-parallel -W -no-skip-unused
```

The completed module gates passed:

- **10 full production builds**.
- **99 behavior groups**, normally and under AddressSanitizer/UndefinedBehaviorSanitizer.
- **24 intended ownership rejections**, each matched to its marked source line and diagnostic.
- **11 imported positive ownership controls**, normally and under sanitizers.

The [ten-module example](../examples/top800_after400_batch3/main.v) also passed
fresh complete compilation and execution, normally and under sanitizers. It
exercises all ten public APIs together and prints:

```text
top800 after-400 batch 3: all 10 module integration checks passed
```

The [aggregate receipt](top800_after400_batch3_validation.json) verifies the
completed module gates against their exact current source, fixture, map,
validator, compiler and dependency hashes, then records that fresh combined
execution. Its execution model is
`verified_completed_module_gates_and_fresh_combined_execution`.
The finalizer reuses the completed module executions after checking their
fingerprints; it freshly runs the combined executable. File-set checks detect
added or removed module files as well as changed bytes.

ASAN runs use `detect_leaks=0`; UBSAN uses `halt_on_error=1:print_stacktrace=1`.
The gate also rejects V's duplicate-string-cleanup diagnostic even when V
returns process status zero. Explicit resource tests verify descriptor closure,
native queue allocation counts, final Arc/Weak release and exactly-once payload
destruction. These are targeted ownership checks, not a whole-program leak audit.
Native runtime validation used Linux on the current 64-bit host. Windows/macOS
native integration and an actual 32-bit executable were not exercised. The
queue's 32-bit RNG algorithm is checked directly against its reference stream.

## Ownership decisions

Owning values move through constructors, queues, results, events, iterators and
pending tasks. Read operations borrow with `&`; explicit apostrophe lifetimes
are used where references must remain tied to their owners. Copy markers follow
the source: scalar-only Rust types without `Copy`, including ranges, APCA
constants and Mermaid rectangles, remain explicitly owning. Range cloning is
explicit through `IClone`; GPUI colors and the accent stack entries stay copyable.

Shared identity uses actual `sync.arc.Arc` allocations for queue state, pinned
file descriptors, highlight snapshot storage and HTTP clients. Queue receivers
share the same mutex-protected FIFO state. Final-sender destruction performs
the source's lock/unlock and broadcast sequence, including tests with two
receivers confirmed to be waiting on the condition variable. Pending avatar
tasks own client captures and release them on completion or cancellation.

Native file handles, queue synchronization objects and guards have concrete
`Drop` owners. Explicit, idempotent cleanup covers current compiler gaps in
nested-block/generic guard cleanup. Canonical-path consumption explicitly
releases the descriptor Arc after moving out the path string. The filter's
writer helper keeps the owned parent path outside an option-guard return that
otherwise caused duplicate generated cleanup.

Current V accepts several retained-reference owner moves that Rust would reject.
Those boundaries use retained Arc storage or immutable owned snapshots so that
moving or dropping an original owner cannot invalidate live data. Highlight
iterators/chunks retain source text; Markdown formatters and URL fragments own
safe snapshots; Mermaid owns its immutable theme; pending avatar work snapshots
its borrowed provider/repository inputs. Positive controls execute the accepted
owner-move and scope-exit cases under sanitizers. The per-module adapter notes
record the specific source ownership contract and compatibility adjustment.

## Missing-module boundaries

| Module | Typed external boundary |
| --- | --- |
| `vscodethemeconverter` | Importer/theme input types and application registration; the complete sibling syntax-token catalog is implemented locally. |
| `filterlanguages` | Embedded grammar assets or a supplied grammar checkout, plus CLI registration metadata. Native streaming and filtering are implemented. |
| `customhighlights` | Prepared native buffer chunks, resolved anchors/metadata, and a GPUI style-composition callback. |
| `canonicalpath` | Missing macOS/Windows canonicalization services; Linux descriptor operations and identity checks use real native calls. |
| `forgejohost` | Typed HTTP transport and editor task scheduling. URL handling uses V's RFC 3986 implementation; full WHATWG/IDNA normalization is outside this adapter. |
| `mermaidaccentcolors` | Parsed XML event source/serialization and callbacks for the separate class, mindmap and sequence handlers. |

Unconnected service operations fail explicitly. Focused tests supply deterministic
callbacks where needed; live HTTP requests are not part of validation. The queue,
excerpt-range algorithms, APCA calculation and Markdown utilities are directly
callable with their translated dependency representations. This batch establishes
compilable source translations and documented integration boundaries; it does
not establish a fully integrated native editor.

## Reproduce

Use a checkout containing the pinned Rust sources, then refresh and build the
current unmodified upstream V compiler according to the repository policy:

```sh
bash scripts/update_v.sh
export TMPDIR="$PWD/build/tmp"
(cd build/toolchain/v && ./v -d ownership -o v_ownership vlib/v/v.v)
export V_COMPILER="$PWD/build/toolchain/v/v_ownership"
python3 scripts/audit_top800_after400_batch3.py /path/to/pinned/zed
python3 scripts/validate_top800_after400_batch3.py /path/to/pinned/zed \
  --sanitizers --output build/top800_after400_batch3_revalidation.json
```

That validator freshly builds all ten production modules, runs their behavior
suites and ownership fixtures, and runs the combined example. Individual modules
can be selected with repeated `--module` arguments. The recorded compiler
revision identifies this execution; it is not a pin for future work.

For the already completed per-module receipts, the narrower finalization gate is:

```sh
python3 scripts/finalize_top800_after400_batch3.py /path/to/pinned/zed
```

The [publication proof](top800_after400_batch3_publication.json) is generated
from an immutable published Git tree by
`scripts/verify_top800_after400_batch3_publication.py`. It verifies complete
module/dependency file sets and all recorded source and validation-input hashes
against committed blobs. Publication identity is checked separately from runtime
execution.
