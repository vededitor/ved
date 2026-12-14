# Ten more top400 ownership translations: batch 3

## Result and scope

This batch translates ten previously unported production sources selected from `top400.txt`, at Zed revision `1ee5d079e0c70319134f3579db345be210b808bb`. Selection excluded existing primary-source translation maps and the other batches' reservations at baseline `87640e503a7c37bee566f8f783d945bbb14e46cb`. Three agents translated separate modules in parallel; completed modules were pushed incrementally to `main`.

The completed batch contains **200 production functions and 595 exact Rust comment tokens**. The audit verifies each source's pinned Git blob and byte length, complete production-function mappings, the presence of every mapped V function, and preservation of every production comment. Source review and runtime regressions separately check behavior; an inventory does not prove semantic equivalence. Inline Rust test modules are outside the ranking's production scope and have been replaced by focused V regressions.

| Rank | Rust source | V module | Functions | Comment tokens | Behavior groups | Negative / positive ownership |
| ---: | --- | --- | ---: | ---: | ---: | ---: |
| 220 | `crates/zeta_prompt/src/multi_region.rs` | [multiregion](../multiregion) | 41 | 58 | 10 | 2 / 1 |
| 226 | `crates/vim/src/surrounds.rs` | [vimsurround](../vimsurround) | 17 | 69 | 10 | 1 / 1 |
| 236 | `crates/agent/src/tools/grep_tool.rs` | [greptool](../greptool) | 7 | 50 | 13 | 1 / 1 |
| 299 | `crates/zeta_prompt/src/hashed_regions.rs` | [hashedregions](../hashedregions) | 31 | 135 | 22 | 4 / 1 |
| 300 | `crates/acp_thread/src/diff.rs` | [acpthreadiff](../acpthreadiff) | 30 | 8 | 18 | 2 / 1 |
| 341 | `crates/go_to_line/src/go_to_line.rs` | [gotoline](../gotoline) | 14 | 1 | 12 | 2 / 1 |
| 346 | `crates/vim/src/normal/repeat.rs` | [vimrepeat](../vimrepeat) | 10 | 18 | 16 | 1 / 1 |
| 350 | `crates/languages/src/eslint.rs` | [eslintadapter](../eslintadapter) | 19 | 12 | 17 | 4 / 1 |
| 366 | `crates/file_content/src/file_content.rs` | [filecontent](../filecontent) | 19 | 94 | 21 | 3 / 1 |
| 390 | `crates/agent/src/tools/tool_permissions.rs` | [agenttoolpermissions](../agenttoolpermissions) | 12 | 150 | 27 | 5 / 1 |

## Ownership implementation

The ports use V's real `-ownership` mode with current apostrophe lifetime syntax. Consuming parameters, builders, result strings and action lists transfer their owners. Explicit clones distinguish independent values from retained shared handles. Shared state and deferred captures use real Arc/Weak owners; native leases and queued work implement concrete Drop cleanup.

Vim replay keeps the source's shared interior state behind a short checked exclusive borrow. Owned window/application tasks retain their action and replayer captures until invocation or cancellation, including nested replay. Borrowed traversal avoids cloning action boxes merely to inspect them. Go-to-line observers and ACP completion work retain the intended strong or weak entity handles, and async state transitions release UI borrows before suspended work.

The file-content port retains the original reader identity and position through an owned `ReaderLease['a]`. On the recorded compiler, a returned lifetime-generic aggregate does not fully enforce the Rust exclusive mutable borrow against every competing alias. The port therefore also retains the native reader through an Arc and uses an atomic exclusive-access guard. Conflicting access is rejected at runtime, and cancellation releases the guard. This is a documented adaptation, not a claim that V currently provides the same static check for that case. Strict escape, moved-owner and positive controls remain enabled.

The hashed-region port has two related aggregate-owner move limitations. Parse snippets retain the original text through an Arc without copying its bytes. Marker lookup retains an immutable owned marker snapshot behind an Arc; this introduces a documented copy at that lookup boundary. Named lifetimes and escaping-reference checks remain active. The two owner-move probes accepted by the compiler are recorded as limitations rather than counted as passing negative fixtures, and runtime regressions verify safe early owner destruction and final guard release.

Tool-permission display paths use an owning `DisplayPath` boundary that transfers the original string allocation into stable Arc storage. Single escape results and collections retain those same bytes, including empty collections. Explicit lifetime-bearing constructors and `@[noinit]` construction restrictions make local-scope escapes through the constructor, `detect`, and `collect` APIs fail. The remaining aggregate-owner moves accepted by V are safe through retained guards and are covered by byte-identity and expiry regressions; they are not counted as rejected negative controls.

Explicit owning carriers handle compiler cleanup and inference cases encountered during translation: returned strings identify their producer ownership, custom destructors release payloads and array backing storage, and typed callable objects own deferred captures. No compiler patch, downgrade or private generated-C cleanup hook is used.

## Implemented behavior and integration boundaries

The prompt-region modules implement marker construction and parsing, editable-region extraction, snippet merging, offset/cursor mapping and edit assembly. Vim surrounds and repeat implement their selection and mode decisions, surround transformation rules, recording/register effects and replay scheduling. Grep implements search-result grouping, ordering, truncation and formatting. ACP diff implements patch association, range validation/merging and pending/finalized/deferred transitions. Go-to-line implements input interpretation, navigation, highlighting and modal lifecycle. File content implements binary signatures, encoding detection, BOM handling, UTF-16 processing and streamed decoding. ESLint implements version/install decisions, settings conversion and working-directory selection. Tool permissions implements the source's authorization decisions and asynchronous flow.

Missing sibling and native services are typed adapter contracts: editor and workspace handles, filesystem/project snapshots, encoding backends, language-server/runtime services, task queues, UI interactions and other external crate operations. Their contracts identify the owner of each handle, borrow duration, clone behavior and cancellation/release responsibilities. Required unconnected services fail explicitly or return an explicit error; the production decisions remain in the translated modules.

The hashed-region port reuses the existing `unifieddiff` implementation. Its documented exact-LCS fallback can choose different ambiguous repeated-line diff ties from the native `imara_diff` histogram engine; that sibling integration remains a dependency boundary. The shared prompt DTO also represents paths as UTF-8 strings.

Every module has a `docs/<module>_translation.json` source map and a `docs/<module>_adapters.md` integration guide. The ten-module executable verifies compilation and linkage of all declarations. It does not invoke the live editor, filesystem authorization UI, Node/npm or other missing native integrations.

## Verification

The complete local gate passed with **V 0.5.2 5f62b50**, unmodified upstream source revision **`5f62b5079ebf2dea05773c4f9a606dced7345d60`**:

- All ten pinned source/function/comment audits.
- Every production declaration compiled with `-ownership -enable-globals -no-parallel -cc gcc -gc none -nocache -no-skip-unused -shared`.
- **166 behavior regression groups**.
- **25 negative ownership fixtures**, rejected for their intended move, lifetime, or construction-boundary diagnostic. Matching accepts actual error messages and excludes echoed source markers.
- **10 positive controls**, compiled and executed.
- One executable importing all ten modules, compiled with `-ownership -no-skip-unused` and run successfully.

Runtime regressions exercise exact shared-owner counts, Weak expiry, native release counts, cancelled work and error cleanup where applicable. Supplemental AddressSanitizer/UndefinedBehaviorSanitizer runs also passed for go-to-line, file content, ACP diff, Vim repeat, hashed regions and tool permissions; process-wide leak scanning was disabled. The machine-readable collective report records the common gate above; the adapter guides describe the runtime ownership assertions and integration contracts.

Independent source review checked the complete file-content binary-signature table and decoding flow, ACP patch/range/state logic, Vim replay decisions and capture cleanup, and the prompt/ESLint ports. Review corrected unsigned intermediate arithmetic for large marker coordinates, Windows drive/root/component semantics in ESLint and hashed-region paths, and lazy grep context evaluation at pagination boundaries. The combined build also exposed an upstream interface-name collision between ACP logging and a Vim replay function field; giving the ACP native logging operation a distinct name fixes the generated-C call without changing the compiler or disabling ownership checks. Targeted regressions and the combined executable cover these cases. Review is supplementary evidence, not a formal equivalence proof.

The gate also rejects the upstream runtime diagnostic for repeated `string.free()` calls, even when the process exits with status zero. A focused validator probe confirmed this rejection and normal successful-process acceptance. This prevents an ownership cleanup error from being recorded as a successful runtime check.

The [machine-readable report](top400_batch3_validation.json) records each result and SHA-256 fingerprints of module files and ownership fixtures. The [selection manifest](top400_batch3_selection.json) records exact source identities and completion. The batch workflow runs the same complete-batch command and retains diagnostic logs; local results do not imply a completed GitHub Actions run.

## Reproduce

From the repository root:

```sh
mkdir -p build/tmp
TMPDIR="$PWD/build/tmp" bash scripts/update_v.sh
V_COMPILER="$PWD/build/toolchain/v/v" python3 scripts/validate_top400_batch3.py --require-complete --jobs 3
```

The compiler policy refreshes unmodified upstream V. The recorded revision identifies the exact compiler used for these results, rather than pinning future work. For one module, omit `--require-complete` and pass `--module <name>`. Separate temporary directories allow independent module builds after one serial compiler bootstrap.
