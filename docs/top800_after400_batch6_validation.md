# Ownership batch six: twenty sources beyond rank 400

Completed **20 previously untranslated Rust source files** from `top800.txt`, using parallel translation and independent source/ownership review. The complete source-local production functions and comments are mapped to compiling V modules. The twenty modules also compile and execute together.

The source revision is `1ee5d079e0c70319134f3579db345be210b808bb`. The [completed selection](top800_after400_batch6_selection.json) records all source paths, ranks, source blobs, licenses, maps and individual validation receipts. Source maps cover **203 production functions**, **347 original production comment tokens**, and **5,449 production-section Rust lines**. Rust test-only sections are excluded from that production inventory; the V behavior suites exercise the translated production paths.

## Selection and source coverage

Ranks **1–400 were excluded**. The [historical selection proof](top800_after400_batch6_selection_proof.json) independently examines baseline commit `ae2a802ae46fb396a8fa7cc6cf40b4ccf7ef77d5`, using immutable Git blobs. It checks 473 primary-map files and 35 manifests within 1,519 metadata JSON files. None of the twenty selected source identities had a primary map, manifest claim, reservation or completed translation; all twenty selected module directories were absent. The ranked paths and source blob identities match the pinned ranking.

| Rank | Rust source | V module | Functions | Comments | Behavior groups | Ownership rejections |
|---:|---|---|---:|---:|---:|---:|
| 449 | `crates/path/src/path.rs` | [`pathcore`](../pathcore/) | 28 | 19 | 9 | 2 |
| 487 | `crates/mermaid_render/src/render.rs` | [`mermaidrender`](../mermaidrender/) | 5 | 7 | 6 | 1 |
| 504 | `crates/vim/src/helix/surround.rs` | [`vimhelixsurround`](../vimhelixsurround/) | 10 | 29 | 8 | 1 |
| 522 | `crates/agent/src/tools/move_path_tool.rs` | [`movepathtool`](../movepathtool/) | 4 | 30 | 14 | 1 |
| 539 | `crates/agent/src/tools/copy_path_tool.rs` | [`copypathtool`](../copypathtool/) | 4 | 29 | 12 | 1 |
| 542 | `crates/settings_profile_selector/src/settings_profile_selector.rs` | [`settingsprofileselector`](../settingsprofileselector/) | 19 | 0 | 6 | 1 |
| 548 | `crates/project_bookmarks/src/project_bookmarks.rs` | [`projectbookmarks`](../projectbookmarks/) | 13 | 1 | 6 | 1 |
| 593 | `crates/edit_prediction/src/cursor_excerpt.rs` | [`cursorexcerpt`](../cursorexcerpt/) | 10 | 22 | 7 | 2 |
| 594 | `crates/vim/src/normal/scroll.rs` | [`vimscroll`](../vimscroll/) | 3 | 37 | 8 | 1 |
| 606 | `crates/agent_servers/src/acp/debug_log.rs` | [`acpdebuglog`](../acpdebuglog/) | 7 | 7 | 7 | 1 |
| 621 | `crates/markdown/src/selection.rs` | [`markdownselection`](../markdownselection/) | 15 | 16 | 6 | 2 |
| 622 | `crates/vim/src/replace.rs` | [`vimreplace`](../vimreplace/) | 9 | 7 | 11 | 1 |
| 634 | `crates/tabular_data_preview/src/tabular_data_preview.rs` | [`tabulardatapreview`](../tabulardatapreview/) | 14 | 9 | 8 | 2 |
| 661 | `crates/git_hosting_providers/src/providers/gitlab.rs` | [`gitlabhost`](../gitlabhost/) | 16 | 8 | 4 | 1 |
| 675 | `crates/zed/src/zed/edit_prediction_registry.rs` | [`predictionregistry`](../predictionregistry/) | 6 | 2 | 6 | 1 |
| 686 | `crates/dap/src/client.rs` | [`dapclient`](../dapclient/) | 14 | 6 | 20 | 3 |
| 689 | `crates/remote_server/src/tcp.rs` | [`remotetcp`](../remotetcp/) | 5 | 2 | 6 | 1 |
| 705 | `crates/vim/src/helix/paste.rs` | [`vimhelixpaste`](../vimhelixpaste/) | 2 | 17 | 7 | 1 |
| 718 | `crates/sqlez/src/connection.rs` | [`sqlezconnection`](../sqlezconnection/) | 12 | 14 | 6 | 1 |
| 759 | `crates/proxy_handshake/src/proxy_handshake.rs` | [`proxyhandshake`](../proxyhandshake/) | 7 | 85 | 7 | 1 |

Every module includes a `docs/<module>_translation.json` source map, a `docs/<module>_adapters.md` boundary description, production V, behavior tests and ownership fixtures. Original production comments are preserved inline or in the compiling `source_comments.v` archive. The source audit checks the exact function and comment inventories, source ranges, blob identities, and the presence of every mapped V declaration. That structural coverage supports the source review; it is not a formal proof of behavioral equivalence.

## Validation result

The [aggregate receipt](top800_after400_batch6_validation.json) verifies all twenty completed module receipts against the final source files, full fixture and test file sets, transitive local dependencies, maps, scripts and compiler identity. It freshly regenerates the historical selection proof, then freshly compiles and executes the [combined example](../examples/top800_after400_batch6/main.v).

- **20 complete production modules** compile, including declarations unused by the examples.
- **164 behavior groups** pass normally and under AddressSanitizer/UndefinedBehaviorSanitizer.
- **26 negative ownership fixtures** fail at the expected source line with the intended ownership diagnostic.
- **20 imported positive controls** compile and execute normally and under ASAN/UBSAN.
- The combined executable imports and exercises **all twenty modules**, passing normal and sanitized execution.
- The runner rejects assertion failures and memory diagnostics even if a generated test runner exits with status zero.

Compiler: **V 0.5.3 a5b2a54**, upstream revision `a5b2a54c070d4ff25ba55bb79d3db2d30cd965e0`. The compiler was refreshed from upstream and built without source patches. The explicit `v_ownership` executable, its embedded revision, bootstrap revision and SHA-256 are recorded and rechecked. Production, behavior, imported positive and combined builds use:

```text
-ownership -nocache -b c -cc gcc -gc none -no-parallel -W -no-skip-unused
```

Ambient compiler and test filters are cleared. Sanitized execution uses `ASAN_OPTIONS=detect_leaks=0` and `UBSAN_OPTIONS=halt_on_error=1:print_stacktrace=1`. Process-wide leak scanning is disabled. Targeted Weak-expiry tests and native release/cancellation counters check the concrete lifetime paths described below. Linux is the validated native platform; lexical Windows-path cases are tested on Linux, while native Windows and WebAssembly builds are not claimed.

## Ownership decisions

Owned strings, arrays, task inputs, operation paths and callbacks move into their consumers. Direct synchronous inputs borrow through `&` or mutable parameters. Shared entities, immutable source storage, cancellation counters and native leases use actual `sync.arc` owners and Weak references. Non-Copy scalar wrappers preserve source ownership where a bare V scalar would otherwise be copyable.

The current unmodified compiler does not reliably enforce every returned-reference loan when an owner is moved. Public getters that would expose that gap therefore return an independent owned snapshot or a retained immutable view. Path and Markdown views retain their backing Arc; tabular editor views retain the editor; the DAP binary getter returns an owned snapshot. These APIs preserve values and storage safety while conservatively extending the possible lifetime. They do not claim the same compile-time lifetime restriction as Rust's borrowed return type. Imported positive controls and lifetime regressions read these results after the originating owner is moved or dropped.

Custom Drop implementations release their owning fields explicitly. Review also found cleanup omissions for certain consumed arrays and native receiver paths, so the affected implementations use explicit owning guards and cleanup on success and error returns. The compiler remains unmodified and garbage collection remains disabled. The combined example uses distinct local names for copy and move tasks to avoid a spurious moved-value diagnostic between those two imported APIs; ownership checking remains enabled.

Concrete lifetime checks include project-task release after success, operation failure, cancellation, early input failure and abandonment; tabular parser/subscription cancellation on replacement and scope exit; retained path/editor views; ACP consumed-message arrays, queued subscriptions and repeated initialization reads; and DAP transport, response receiver and captured callback release across success and failure paths.

## Behavior preserved and review corrections

**Paths and editor text.** Path operations preserve Unix/Windows separators, prefixes, lexical normalization, parent/filename/stem/extension behavior and relative-path validation. The final correction strips leading current-directory components before checking for an absolute root, matching `RelPath::new`. All 46 source parent cases and 53 prefix cases execute with retained views. Cursor excerpts preserve syntax selection, token budgets, clipping and expansion. Markdown selection keeps source/event boundaries and delimiter balancing. Helix paste preserves clipboard distribution, UTF-8 movement, insertion anchors, linewise behavior and count consumption.

**Vim actions.** Scrolling retains action defaults, page adjustments, viewport margins, hover/offscreen behavior, cursor goals and visual-block dispatch. Surround operations retain stable edit order, selection direction and different left/right biases at excerpt boundaries. Replace operations retain inverse replacement stacks, newline insertion, undo lookup, exchange range relations and highlight lifecycle. Regressions cover newest selection independently of buffer order and restoring the pre-edit display point after edits change lines.

**Copy/move tools.** Deferred tasks own their inputs and retain project owners. Local control flow preserves permission ordering, eager sensitive-path checks, symlink-authorization precedence, global-skill resolution, project entry lookup, cancellation and error formatting. Move also protects the skills root and preserves leading `CurDir` in rename titles: `./a` to `b` is a move, while `./a` to `./b` is a rename. Actual filesystem and authorization operations remain typed runtime dependencies.

**Application/UI logic.** Profile selection retains preview/confirm/dismiss behavior and original-profile restoration. Bookmarks retain shared buffer owners, weak workspace references, filtering and opening decisions. Prediction registration retains settings comparison, current user/organization checks, provider selection and telemetry inputs. Tabular dispatch implements the active-editor checks and current/adjacent-pane branches; parser tasks and subscriptions have concrete cancellation owners. Mermaid rendering retains theme configuration, measurement budgets/cache/error propagation, cancellation and atomic diagram IDs; native measurement and SVG rendering remain explicit adapters.

**Protocols and native resources.** Proxy handling preserves credential redaction, scheme selection, NO_PROXY matching, ASCII case folding and Rust whitespace behavior. GitLab performs the source's two avatar requests and link construction; its merge-request matcher uses the exact Unicode decimal-digit ranges from the pinned regex dependency before ASCII integer conversion. TCP proxy logic preserves startup selection priority, retries, buffered stdin, status framing, partial writes, flushes, disconnect handling and process kill/reap ordering. SQLite uses the native library for connection lifetime, execution, backup and schema queries.

ACP parsing preserves exact signed 64-bit request IDs, signed 32-bit error codes, absent/null distinctions, malformed-frame diagnostics and the first initialization exchange independently of backlog eviction. Its mutable option state is restored under the mutex; JSON trees and consumed message batches have explicit cleanup. DAP preserves serialization/sequence/pending/send/receive order, response decoding fallbacks and child proxy/TCP/stdio precedence. Pending shutdown is attempted even if the kill adapter fails, and failed sends release receivers. Message and log callbacks own native context leases representing the Rust captured closures.

## Integration boundaries and licenses

Missing sibling/native services have typed adapters or placeholders. Unavailable implementations return explicit errors or the source's defined absence result. Native hosts must connect GPUI rendering and entity callbacks, syntax and editor operations, filesystem/permission services, async executors, HTTP and DAP transports, and concrete JSON codecs. Consuming adapters must retain or release transferred task/callback owners according to their documented contract. Deterministic implementations in the tests exercise local decisions and lifecycle behavior. This result establishes the twenty translated modules and their combined executable; it does not establish a complete native Zed application.

`pathcore` and `proxyhandshake` inherit Apache-2.0. The other eighteen primary sources use GPL-3.0-or-later, including tabular preview under the upstream root license policy. GitLab's generated Unicode decimal table separately retains its `MIT OR Apache-2.0` notice, source URL and digest. SQLite's installed runtime is linked through a minimal ABI declaration header because development headers are not available in this environment.

## Reproduction and publication

For new validation work, refresh the unmodified compiler with `scripts/update_v.sh`, build the ownership-enabled executable, and set `V_COMPILER` to its absolute path. The full validator accepts a checkout of the pinned Rust source:

```sh
V_COMPILER="$PWD/build/toolchain/v/v_ownership" \
  python3 scripts/validate_top800_after400_batch6.py /path/to/zed \
  --sanitizers --output build/top800_after400_batch6_fresh.json
```

`record_top800_after400_batch6.py` records completed per-module gates. `finalize_top800_after400_batch6.py` verifies matching frozen receipts and executes the combined example freshly. A different compiler revision or changed module/dependency requires fresh receipts; historical receipts do not silently validate new files.

Completed ports and reviewed corrections were pushed incrementally to `main`, preserving concurrent work with non-forced, expected-head updates. The [publication proof](top800_after400_batch6_publication.json) checks complete committed module/dependency file sets and every recorded source/validation-input hash against an immutable published tree. Its recorded commit identifies the exact validated source snapshot; publication identity does not substitute for native integration testing.
