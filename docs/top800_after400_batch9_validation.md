# Ninth ownership batch beyond rank 400

## Completed scope

This batch translates **20 previously untranslated sources** from `top800.txt`,
at ranks 443–731, with ranks 1–400 excluded. The immutable starting commit is
`c99572cc1324b336e16bc4733421dc8344387e9a`. The
[selection proof](top800_after400_batch9_selection_proof.json) checks that each
selected source identity had no existing primary translation map, completion
claim or reservation at that commit. The selected module directories were also
absent. Concurrent work in another after-700 batch is preserved.

The pinned Rust revision is
`1ee5d079e0c70319134f3579db345be210b808bb`. Complete production maps cover
**295 functions/declarations**, **366 original production comment tokens**, and
**8,173 production-section Rust lines**. Original logic comments are preserved,
with complete comment inventories and source-line mappings in each module's
`source_comments.v` and translation map. The production inventory excludes Rust
test-only sections; executable V behavior suites cover the translated operations
and ownership boundaries.

| Rank | V module and notes | Rust source | Functions | Comments | Behavior groups |
|---:|---|---|---:|---:|---:|
| 443 | [vimincrement](vimincrement.md) | `crates/vim/src/normal/increment.rs` | 10 | 29 | 4 |
| 453 | [licensedetection](licensedetection.md) | `crates/edit_prediction/src/license_detection.rs` | 12 | 24 | 7 |
| 467 | [zlogfilter](zlogfilter.md) | `crates/zlog/src/filter.rs` | 11 | 25 | 7 |
| 478 | [bedrockcapabilities](bedrockcapabilities.md) | `crates/bedrock/src/capability_catalog.rs` | 22 | 46 | 5 |
| 512 | [clangdadapter](clangdadapter.md) | `crates/languages/src/c.rs` | 12 | 1 | 7 |
| 552 | [keptrate](keptrate.md) | `crates/edit_prediction_metrics/src/kept_rate.rs` | 11 | 19 | 7 |
| 577 | [lspdocumentsymbols](lspdocumentsymbols.md) | `crates/project/src/lsp_store/document_symbols.rs` | 8 | 12 | 6 |
| 605 | [editorpersistence](editorpersistence.md) | `crates/editor/src/persistence.rs` | 13 | 45 | 7 |
| 637 | [taskcore](taskcore.md) | `crates/task/src/task.rs` | 25 | 91 | 7 |
| 641 | [editorconfigstore](editorconfigstore.md) | `crates/settings/src/editorconfig_store.rs` | 11 | 3 | 4 |
| 643 | [languagetextdiff](languagetextdiff.md) | `crates/language/src/text_diff.rs` | 22 | 25 | 5 |
| 651 | [gpuitestingexample](gpuitestingexample.md) | `crates/gpui/examples/testing.rs` | 10 | 10 | 5 |
| 657 | [aidiscovery](aidiscovery.md) | `crates/docs_preprocessor/src/ai_discovery.rs` | 24 | 0 | 5 |
| 663 | [wgpuatlas](wgpuatlas.md) | `crates/gpui_wgpu/src/wgpu_atlas.rs` | 24 | 9 | 8 |
| 666 | [uidropdownmenu](uidropdownmenu.md) | `crates/ui/src/components/dropdown_menu.rs` | 20 | 21 | 4 |
| 672 | [gpuianimationexample](gpuianimationexample.md) | `crates/gpui/examples/animation.rs` | 6 | 0 | 5 |
| 685 | [sweepprompt](sweepprompt.md) | `crates/edit_prediction/src/sweep_prompt.rs` | 14 | 0 | 6 |
| 700 | [themepreview](themepreview.md) | `crates/workspace/src/theme_preview.rs` | 18 | 1 | 5 |
| 729 | [codelldbadapter](codelldbadapter.md) | `crates/dap_adapters/src/codelldb.rs` | 6 | 5 | 5 |
| 731 | [terminaltoolheader](terminaltoolheader.md) | `crates/agent_ui/src/ui/terminal_tool_header.rs` | 16 | 0 | 5 |
| **Total** | **20 sources** | | **295** | **366** | **114** |

## Compiler and execution evidence

All gates used unmodified **V 0.5.3 f0140dc**, source revision
`f0140dc66b0050276277e580f5a06c3cc7e2b730`, and the explicit upstream
`v_ownership` executable. The driver emitted `@VCURRENTHASH` to establish its
identity; the launcher version, compiler source cleanliness, and executable
SHA-256 were also checked. No compiler patches or older compiler were used.

The production and behavior compiler flags were:

```text
-ownership -nocache -b c -cc gcc -gc none -no-parallel -W -no-skip-unused
```

All twenty production modules compile with unused declarations included. The
**114 behavior groups** pass normally and with **AddressSanitizer and
UndefinedBehaviorSanitizer**. **23 negative ownership fixtures** fail at their
exact intended source line and ownership diagnostic; **21 imported positive
controls** compile and run in both modes. The
[combined example](../examples/top800_after400_batch9/main.v) imports all twenty
modules and passes a fresh normal build/run and a fresh sanitized build/run.

The [aggregate receipt](top800_after400_batch9_validation.json) records
`verified_module_gates_and_fresh_combined_execution`. Module gates were executed
in parallel worker groups. The collector verifies their current complete file
sets, dependency graphs, every source/map/validator hash, compiler identity,
flags, complete test/fixture lists and source-audit rows before accepting them.
It also binds the historical selection proof to the actual selected sources.
It then compiles and runs the combined example and rechecks all snapshots.
This accurately records the collected module executions separately from the
fresh combined execution. Per-module receipts are linked by the
[completed selection](top800_after400_batch9_selection.json).

Sanitizer runs use `ASAN_OPTIONS=detect_leaks=0`; global leak scanning is disabled.
Resource-release checks additionally use actual strong/weak owner counts,
native release callbacks, and SQLite's native allocation counter. The receipt
does not claim an exhaustive absence of every possible allocation leak.

## Ownership translation and review corrections

Owned strings, arrays, contexts, builders and tasks are consumed where Rust
transfers ownership. Shared reads use V references and explicit apostrophe
lifetimes. Shared owners use real `sync.arc.Arc`, `Weak` and `Atomic` values;
typed native-resource wrappers implement concrete cleanup. The source maps link
each Rust production function to its V implementation and explain missing
sibling or platform dependencies.

The final review produced observable ownership regressions and corrections:

- Logging configuration survives repeated refreshes, remains initialized once,
  and releases the scope map, atomic owners and native reader/writer lock after
  the final owner disappears. Direct environment storage avoids consuming an
  owning option or allocating an unnecessary promoted header.
- SQLite statements register deferred finalizers immediately after preparation.
  Successful and error exits release each statement and its connection lease.
  A dedicated mutex owner permits generated recursive state cleanup to release
  the native connection. Tests prove weak-owner expiration and restoration of
  SQLite's allocation count after an entire database lifetime.
- Counter subscriptions, cancelled tasks, detached tasks, completed queue items
  and temporarily upgraded owners release their retained references. Detaching
  consumes the task handle; a rejection fixture checks reuse after detachment.
- WGPU texture/view leases retain the correct native owners. Upload buffers move
  into the borrowed GPU-write descriptor and are explicitly released after use,
  including stale-texture paths. Tests check native releases, surviving views,
  generation reuse and concurrent cache misses.
- Editorconfig cache replay, language scope tokenization, Sweep outcomes and
  document-symbol tasks preserve shared owners across optional values and stale
  completions. Sanitized regressions cover those boundaries.

Source parity checks also preserve Rust's Unicode whitespace and newline rules,
license-pattern numeric bounds and matching behavior, single leading numeric
prefix removal, GPUI asset-registration/activation order, partial-alpha blending
and the pinned theme-contrast cutoff. The kept-rate implementation preserves
independent LCS tie breakers, byte accounting, deletion credit and bailout
conditions. SQLite source quirks, including selection chunk replacement and
numbered scroll-argument order, are documented and preserved.

## Missing dependencies and integration boundaries

Missing sibling/native functions are represented by typed adapters so every
module compiles. The adapters expose actual ownership and callback boundaries;
each module's linked notes identify what its host must supply. The relevant
boundaries include GPUI windows/rendering/assets, application executors,
filesystem and HTTP/download services, RPC/LSP services, debugger installation,
Editorconfig parsing and WGPU device operations. Editor persistence already
uses the existing native SQLite implementation.

Three algorithm-library boundaries deserve explicit attention:

- `languagetextdiff` has a `LineDiffAdapter` for the missing Histogram library.
  Its default deterministic LCS fallback can choose different edit ties; exact
  Histogram behavior requires the host adapter. `PatchEngine` supplies patch
  parsing and application.
- `wgpuatlas` isolates the unavailable etagere allocator behind a functional
  guillotine allocator adapter. Packing coordinates and fragmentation can differ
  from etagere; atlas cache, ownership and upload logic are translated.
- `keptrate` requires an injected sibling tokenizer. Its default explicitly
  reports the missing dependency; behavior tests supply a declared tokenizer.

These are documented integration contracts and are part of the requested
placeholder strategy. The module tests exercise the translated local behavior
and ownership, while platform integration uses the specified host interfaces.

## Reproduction and publication

To rerun every module gate and the combined executable in one sequential run,
point `V_COMPILER` at an explicitly built, unmodified upstream `v_ownership`:

```sh
V_COMPILER=/path/to/v/v_ownership \
  python3 scripts/validate_top800_after400_batch9.py /path/to/pinned/zed \
  --sanitizers --output build/top800_after400_batch9_fresh_validation.json
```

For parallel work, run that validator with repeated `--module` arguments and
separate output files. `scripts/collect_top800_after400_batch9.py` accepts those
files with repeated `--report` arguments and performs the strict collection and
fresh combined execution described above. It rejects changed or incomplete
evidence. Source mutations require new matching module gates.

Ports and reviewed corrections were pushed incrementally to `main`, preserving
concurrent work. The final validated source commit is
[`82d2fb4c27e29b6a1eed58bed03179be9ac8fe37`](https://github.com/vlang/zed.v/commit/82d2fb4c27e29b6a1eed58bed03179be9ac8fe37).
The [publication proof](top800_after400_batch9_publication.json) passes against
that immutable Git tree: **153 files across 21 module/dependency scopes** match
the validated file sets and SHA-256 values, including source, mapping, selection
proof and validation inputs.

The [top800 coverage snapshot](top800_after400_batch9_top800_coverage.json) accepts
all **20 batch sources**. At that source commit the repository records **571/800
completed sources (71.375%)**, including **399/400** in the unchanged first-400
range and **199/200** in the original first 200. The total includes accepted
concurrent work from the other session; this batch contributes exactly twenty.

Incremental main-branch commits for this batch were `c10f721` (reservation),
`abf8018`, `4a70827`, `790c825`, `71d312d`, `4106226` (reviewed native cleanup),
and `82d2fb4` (completed source set and collective evidence). Publication-proof
and coverage documentation is added after that validated source commit.

To check the committed source identity without rerunning native integration:

```sh
python3 scripts/verify_top800_after400_batch9_publication.py \
  --revision 82d2fb4c27e29b6a1eed58bed03179be9ac8fe37 \
  --output build/top800_after400_batch9_publication_check.json
```
