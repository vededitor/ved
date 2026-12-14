# Twenty translations after rank 400 — batch 13

**Validation passed:** all twenty production modules, **160 behavior groups**,
**28 expected ownership rejections**, and **20 imported positive controls**.
Behavior groups and positive controls pass both normal and ASAN/UBSAN execution.
The combined twenty-module example also compiles and runs normally and under
sanitizers. The [aggregate report](top800_after400_batch13_validation.json) verifies
all current source, dependency, mapping, compiler and validation-script hashes.

## Scope and provenance

This batch implements exactly twenty previously untranslated entries of
`top800.txt`, all after rank 400. Ranks 1–400 are excluded from its translation
scope. Eligibility was checked against repository commit
`19495946967d9e007d3c4592586ad376bd101ace`, including prior primary mappings,
claims and reservations; the [selection proof](top800_after400_batch13_selection_proof.json)
records the immutable baseline and checks.

All source mappings use Zed revision
`1ee5d079e0c70319134f3579db345be210b808bb`. The production inventory contains
**481 Rust functions and 1,029 comment tokens**, plus the full **1,363-entry Vim
digraph table**. The data-only Vim source has zero Rust functions; its constant
table is audited separately, including entry order. Rust test-only blocks are
excluded from production counts, and production code after test blocks is included.

| Rank | Rust source | V module and adapter guide | Functions | Comments |
| ---: | --- | --- | ---: | ---: |
| 421 | `crates/tabular_data_preview/src/parser.rs` | [tabularparser](tabularparser_adapters.md) | 11 | 31 |
| 426 | `crates/theme/src/styles/colors.rs` | [themecolors](themecolors_adapters.md) | 5 | 182 |
| 430 | `crates/gpui/src/keymap/context.rs` | [keymapcontext](keymapcontext_adapters.md) | 32 | 73 |
| 432 | `crates/vim/src/digraph/default.rs` | [vimdigraph](vimdigraph_adapters.md) | 0 | 1 |
| 485 | `crates/path/src/rel_path.rs` | [relpath](relpath_adapters.md) | 61 | 51 |
| 489 | `crates/extension/src/extension_manifest.rs` | [extensionmanifest](extensionmanifest_adapters.md) | 16 | 34 |
| 493 | `crates/gpui/src/spring.rs` | [gpuispring](gpuispring_adapters.md) | 41 | 70 |
| 501 | `crates/remote/src/transport.rs` | [remotetransport](remotetransport_adapters.md) | 12 | 28 |
| 514 | `crates/language_model_core/src/request.rs` | [languagemodelrequest](languagemodelrequest_adapters.md) | 32 | 38 |
| 518 | `crates/dev_container/src/devcontainer_api.rs` | [devcontainerapi](devcontainerapi_adapters.md) | 12 | 20 |
| 533 | `crates/gpui/src/elements/svg.rs` | [gpuisvg](gpuisvg_adapters.md) | 41 | 64 |
| 549 | `crates/ui/src/components/button/button.rs` | [uibutton](uibutton_adapters.md) | 38 | 206 |
| 555 | `crates/settings_ui/src/components/input_field.rs` | [settingsinput](settingsinput_adapters.md) | 21 | 59 |
| 556 | `crates/theme_selector/src/theme_selector.rs` | [themeselector](themeselector_adapters.md) | 25 | 40 |
| 560 | `crates/agent/src/tools/context_server_registry.rs` | [contexttoolregistry](contexttoolregistry_adapters.md) | 23 | 10 |
| 567 | `crates/project/src/lsp_store/code_lens.rs` | [lspcodelens](lspcodelens_adapters.md) | 10 | 29 |
| 570 | `crates/project/src/lsp_store/document_links.rs` | [lspdocumentlinks](lspdocumentlinks_adapters.md) | 11 | 29 |
| 575 | `crates/ui/src/components/list/list_item.rs` | [uilistitem](uilistitem_adapters.md) | 36 | 29 |
| 596 | `crates/extension_host/src/wasm_host/wit/since_v0_1_0.rs` | [wasmhostv010](wasmhostv010_adapters.md) | 33 | 9 |
| 624 | `crates/settings_ui/src/pages/sandbox_settings.rs` | [sandboxsettingspage](sandboxsettingspage_adapters.md) | 21 | 26 |

## Ownership translation

Owned Rust strings, arrays, maps, messages and commands become owning V values.
Borrowed access uses reference parameters and named lifetimes; mutations use
mutable receivers. Independent snapshots explicitly clone their owned descendants.
Shared entity, callback, task, image, filesystem and native-resource handles use
upstream `sync.arc` ownership. Weak handles and generation checks prevent stale
completions from retaining or updating discarded views. Drop hooks preserve
native release and cancellation points. Validation keeps `-ownership` enabled and
uses `-gc none`.

The tests include behavior checks, imported positive ownership examples, and
negative fixtures that must fail at their marked source line with the expected
ownership diagnostic. Native-release and Arc-count regressions cover retained
callbacks, deferred saves, cancellation, streams and repeated optional reads.
The table-parser extension lookup is an `App` receiver method so V can bind its
returned reference to the actual storage owner.

The combined UI example keeps its complete rendered button owner and creates a
fresh list label from a clone of the button's rendered text. This checks the
theme-selection, button and list data flow using supported ownership operations.
Directly moving `button.base`, including through a consuming helper's return
projection, left a parent node destructor active in this compiler and caused
sanitizer-detected double destruction. The node has no clone API and the field is
immutable, so the example does not extract it or copy native leases/callbacks.
Native renderer adapters consume the complete `RenderedButton` owner instead.

The current unmodified V compiler still under-enforces some method-returned
borrowed-view loans. The [accepted reproducer and supported explicit-borrow
pattern](top800_after400_batch13_relpath_loan_limit.md) record that limitation.
`relpath` and language-model image-view callers must retain the owner through
all view accesses. The rejected fixtures test the enforced forms; acceptance of
the invalid implicit-loan reproducer is not reported as ownership safety.

The extension loader explicitly releases its consumed path-string payload and
filesystem owner on success and failure. The compiler-created string header box
is still conservatively retained; see its adapter guide. Similar explicit
payload cleanup is required for some heap-promoted temporary owners. Leak
detection is disabled in this batch, so no leak-free claim is made.

## Behavior and integration boundaries

The translations retain the local algorithms and state transitions, with typed
boundaries for native work:

- Delimited/JSONL parsing preserves byte spans, physical line numbers, quoting,
  duplicate-key behavior, raw numeric values and Unicode rules. Background jobs
  retain cooldown, cancellation and separately measured parse/UI timestamps.
- Theme colors and the Vim table preserve the full source data. Spring dynamics,
  key-context parsing and relative-path normalization execute locally.
- Extension manifests retain parsing, migration, defaults, capability decisions
  and filesystem behavior; requests retain legacy/current content formats, replay
  metadata, shared ownership and serialization order.
- Remote transport retains framing, stderr handling, completion/error ordering and
  build-command decisions. The MCP registry retains authorization order, loading,
  cancellation, replacement, removal and content conversion.
- LSP caches retain vector-clock ordering, version resets, shared pending work,
  stale completion checks and resolve behavior. Code actions keep opaque command
  payloads as well as display metadata.
- UI modules retain builders, styles, accessibility declarations, callback captures,
  selection/reversion and settings mutations. The versioned extension host retains
  conversion, HTTP status rules, trap/guest-error boundaries and resource ownership.

Native GPUI rendering and event loops, platform drawing, process/channel I/O, LSP
and MCP services, Wasmtime, HTTP/archive implementations and selected sibling
APIs use the typed adapter contracts linked in the table. Some adapters accept
real implementations or native release callbacks; others expose explicit pending
work or placeholder functions. This batch does not constitute a runnable native
Zed GUI. The table-parser logging hooks are explicitly documented no-op host
placeholders; its parsing and task state transitions execute in V.

## Compiler and validation

The [toolchain record](top800_after400_batch13_toolchain.md) records the exact
bootstrap attempts, successful production build command and executable hashes.
The accepted compiler is unmodified upstream **V 0.5.3**, revision
`de05a774137c75386d2bac3ea7ada2a53b23bea6`, using its documented direct ownership
entry point `build/toolchain/v/v_ownership`. The ordinary launcher bootstrap
exceeded this host's memory; no compiler patch, downgrade or fabricated
production marker was used, and the repository's production-compiler requirement
remains enabled.

Each module is compiled as a shared library with all declarations retained:

```text
-ownership -nocache -b c -cc gcc -cflags -pipe -gc none -no-parallel -W -no-skip-unused
```

Behavior suites and imported positive fixtures are compiled and executed normally
and with GCC AddressSanitizer plus UndefinedBehaviorSanitizer. Leak detection is
disabled; these checks do not claim exhaustive leak checking. Negative fixtures
must fail for their declared ownership reason, not an unrelated syntax error.

The final collector verifies the current source, dependency, mapping, validation
script and compiler fingerprints against each successful module gate. It then
freshly compiles and runs the [combined example](../examples/top800_after400_batch13/main.v)
normally and under sanitizers. The example imports all twenty ports and includes
cross-module theme/button/list, path/settings and spring/SVG flows. Combined
native compilation adds upstream `-parallel-cc` with `VJOBS=1` to reduce peak
memory while retaining all ownership and sanitizer checks.

The aggregate report distinguishes collected module execution from the fresh
combined execution; it does not imply that every module suite ran again during
collection. Per-module receipts retain the underlying source maps and execution
results.

The [committed-tree coverage audit](top800_after400_batch13_coverage.json) checks
source commit `4cf257f69d38bfb05ef62a0604cd1bc92b9763d3`. It accepts all twenty
selected sources and records **665 of 800** ranked sources as completed
repository-wide (**83.125%**), up from 645 at the selection baseline. These are
source-mapping coverage counts, not a claim that the complete native editor is
operational. No existing V source file was modified; all new V code is within
the twenty selected modules and their combined example.

## Reproduction

Refresh the compiler as required by `AGENTS.md`; the recorded revision is
provenance for this run, not a pin for future work. On this constrained host, use
the documented production direct-driver build if the ordinary bootstrap cannot
complete. Set `V_COMPILER` to the actual production ownership executable.

For a focused module gate:

```sh
V_COMPILER="$PWD/build/toolchain/v/v_ownership" \
  python3 scripts/validate_top800_after400_batch13.py /path/to/pinned/zed-source \
  --module tabularparser --sanitizers \
  --output build/batch13_tabularparser_gate.json
```

For source inventory and selection eligibility:

```sh
python3 scripts/audit_top800_after400_batch13.py /path/to/pinned/zed-source
python3 scripts/verify_top800_after400_batch13_selection.py \
  --output docs/top800_after400_batch13_selection_proof.json
```

Run independent module gates sequentially on memory-constrained hosts, then pass
all twenty successful gate files to
`scripts/collect_top800_after400_batch13.py` using repeated `--report` arguments.
The collector requires unchanged source/dependency/compiler fingerprints and a
successful eligibility proof.

## Attribution

The GPUI spring, SVG, key-context and relative-path ports retain Apache-2.0 SPDX
headers. The other selected Zed sources retain GPL-3.0-or-later attribution.
Original comments and the Vim data's source attribution are preserved. Each
module is a modified V translation of its pinned Zed source.
