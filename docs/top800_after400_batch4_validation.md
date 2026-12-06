# Twenty ownership translations after rank 400

All **20 previously untranslated sources** in the [selection](top800_after400_batch4_selection.json) are complete. The first 400 entries of `top800.txt` were excluded. The selection was reserved against repository snapshot `a3e64a2703831b0062c2832575b849dd1a50e6e4`; source files are pinned to Zed revision `1ee5d079e0c70319134f3579db345be210b808bb`. Work was split across parallel agents and published incrementally to `main`, preserving concurrent changes.

The exact source audit accounts for **395 production functions or required declarations**, **542 production comment tokens**, and **7,835 production-section Rust lines**. Every mapped function points to real V declarations in its translated module. Production comments are retained in implementation files or indexed source-comment files. Upstream test-only sections are outside this production inventory; the V suites below exercise translated behavior and ownership.

## Sources and checks

| Rank | Rust source | V module | Functions | Comments | Behavior groups | Ownership rejections |
|---:|---|---|---:|---:|---:|---:|
| 660 | `crates/github_releases/src/github_releases.rs` | [`githubreleases`](../githubreleases/) | 17 | 5 | 3 | 2 |
| 664 | `crates/task/src/debug_format.rs` | [`taskdebugformat`](../taskdebugformat/) | 11 | 42 | 8 | 4 |
| 670 | `crates/path/src/path_component.rs` | [`pathcomponents`](../pathcomponents/) | 31 | 57 | 7 | 2 |
| 678 | `crates/http_proxy/src/allowlist.rs` | [`proxyallowlist`](../proxyallowlist/) | 13 | 100 | 3 | 2 |
| 688 | `crates/gpui/src/subscription.rs` | [`gpuisubscription`](../gpuisubscription/) | 18 | 25 | 16 | 4 |
| 709 | `crates/edit_prediction_metrics/src/summary.rs` | [`predictionmetrics`](../predictionmetrics/) | 23 | 5 | 6 | 2 |
| 712 | `crates/language/src/outline.rs` | [`languageoutline`](../languageoutline/) | 10 | 40 | 10 | 5 |
| 746 | `crates/gpui/src/action.rs` | [`gpuiactions`](../gpuiactions/) | 28 | 136 | 8 | 3 |
| 748 | `crates/language_models/src/provider/x_ai.rs` | [`xaiprovider`](../xaiprovider/) | 26 | 4 | 4 | 2 |
| 754 | `crates/language_models/src/provider/openai_subscribed.rs` | [`openaisubscribedprovider`](../openaisubscribedprovider/) | 19 | 3 | 4 | 2 |
| 763 | `crates/language_models/src/provider/anthropic_compatible.rs` | [`anthropiccompatible`](../anthropiccompatible/) | 19 | 6 | 3 | 2 |
| 774 | `crates/sum_tree/src/tree_map.rs` | [`sumtreemap`](../sumtreemap/) | 42 | 2 | 7 | 4 |
| 777 | `crates/language/src/available_languages.rs` | [`availablelanguages`](../availablelanguages/) | 18 | 11 | 5 | 1 |
| 785 | `crates/http_client/src/http_client.rs` | [`httpclientcore`](../httpclientcore/) | 42 | 21 | 3 | 2 |
| 789 | `crates/ui/src/components/ai/ai_setting_item.rs` | [`aisettingitem`](../aisettingitem/) | 14 | 1 | 4 | 1 |
| 791 | `crates/languages/src/lib.rs` | [`languagesinit`](../languagesinit/) | 3 | 18 | 7 | 3 |
| 792 | `crates/languages/src/vtsls.rs` | [`vtslsadapter`](../vtslsadapter/) | 17 | 1 | 7 | 2 |
| 795 | `tooling/compliance/src/report.rs` | [`compliancereport`](../compliancereport/) | 22 | 0 | 6 | 3 |
| 799 | `crates/language/src/diagnostic.rs` | [`languagediagnostic`](../languagediagnostic/) | 20 | 43 | 12 | 3 |
| 800 | `crates/theme/src/icon_theme.rs` | [`icontheme`](../icontheme/) | 2 | 22 | 3 | 1 |

Each module has `docs/<module>_translation.json`, `docs/<module>_adapters.md`, behavior tests, ownership fixtures, and a completed module receipt. The selection links the exact receipt for each source.

## Validation result

The [aggregate receipt](top800_after400_batch4_validation.json) verifies every completed module receipt against the final source bytes, fixture file sets, source maps, dependency hashes, validation scripts, and compiler identity. It then freshly compiles and executes the [combined twenty-module example](../examples/top800_after400_batch4/main.v) normally and under AddressSanitizer/UndefinedBehaviorSanitizer.

- All **20 complete production modules** compile, including declarations unused by their examples.
- **126 behavior groups** pass normally and under ASAN/UBSAN.
- **50 negative ownership fixtures** fail at their exact intended diagnostic lines.
- **20 imported positive controls** compile and run normally and under ASAN/UBSAN.
- The combined executable imports and exercises **all 20 modules** and passes both normal and sanitized execution.
- Validation rejects assertion failures and memory diagnostics even if the generated test runner returns exit code zero.

Compiler: **V 0.5.3 f9a823f**, upstream revision `f9a823fc87d0aaeb822ae0cb6bbb0303c3b9b770`. The compiler sources are unmodified. The explicit `v_ownership` executable's embedded revision and SHA-256 are recorded and rechecked. All production, test, and positive-control builds use:

```text
-ownership -nocache -b c -cc gcc -gc none -no-parallel -W -no-skip-unused
```

Ambient compiler/test filters are cleared. ASAN/UBSAN are enabled with `ASAN_OPTIONS=detect_leaks=0` and `UBSAN_OPTIONS=halt_on_error=1:print_stacktrace=1`. Process-wide leak scanning is disabled; targeted Weak-expiry and exact-once resource counters test the translated cleanup paths. Linux is the validated native platform.

## Ownership decisions

Owned inputs move into constructors, requests, callbacks, and deferred tasks. Read methods borrow; source non-Copy scalar records use explicit ownership markers. Cloning shared data retains actual `sync.arc` allocations. Public borrowed getters carry explicit receiver-bound lifetimes.

Some current compiler paths accept projected references through returned aggregates. Path components, outline match views, action metadata, and metric inputs therefore retain immutable owners rather than depending on those unchecked shapes. This adds snapshots at the documented boundaries while keeping references valid after the original producer is destroyed.

Generic cleanup also needs explicit dispatch on this compiler. The map and subscription implementations retain concrete shared owners with typed private release operations. Regression tests verify final-owner release for nested `Arc[string]` values and exactly-once custom payload destruction, including minimal API use. Map replacement destroys the previous optional value. No compiler patch or garbage collector is used.

Subscriptions preserve pending activation, reentrant insertion/cancellation, detach/join order, shared identity, and lazy removal. The removed iterator checks activation/cancellation when consumed. Language JSON providers and settings observers retain the same live registry allocation; callbacks cannot outlive a scalar registry identifier alone. Diagnostic/debug JSON tests preserve the distinction among absent, null, zero, false, and empty values.

## Integration boundaries

Typed adapters represent missing native/editor/sibling services. Source-local algorithms and state transitions execute in V; unconnected service operations report explicit unavailable errors. The per-module adapter documents identify each boundary.

Notable boundaries include native GPUI rendering and executor scheduling, provider authentication and streaming, syntax/highlight and fuzzy-matching services, protobuf/task schemas, archive codecs, and asynchronous HTTP bodies. The ordered-map storage adapter uses an immutable sorted vector, with binary-search reads and linear writes. Native download hashing uses OpenSSL/libcrypto; IDNA conversion uses libidn2, whose Unicode-version compatibility is documented. These checks build the translated modules and their combined example; wiring the complete native editor remains separate work.

## Reproducing checks

Use a Zed source checkout at the pinned revision above, with all selected source files available. Refresh and build the unmodified compiler using the repository script, then build its explicit ownership entry point:

```sh
./scripts/update_v.sh
TMPDIR="$PWD/build/tmp" build/toolchain/v/v -d ownership -gc none -prealloc \
  -o build/toolchain/v/v_ownership build/toolchain/v/cmd/v
export V_COMPILER="$PWD/build/toolchain/v/v_ownership"
python3 scripts/validate_top800_after400_batch4.py /path/to/pinned/zed \
  --sanitizers --output build/top800_after400_batch4_fresh_validation.json
```

That command freshly runs every module and the combined example. The committed aggregation workflow uses `record_top800_after400_batch4.py` for completed per-module gates, then `finalize_top800_after400_batch4.py` to verify frozen receipts and freshly run the combined executable. [Published-file verification](top800_after400_batch4_publication.json) compares complete module/dependency file sets and all validated hashes against an immutable Git commit; it is distinct from rerunning native integration.

## Attribution

These are modified V translations of Zed, copyright its contributors, at the pinned source revision. The upstream crates for `githubreleases`, `pathcomponents`, `gpuisubscription`, `gpuiactions`, `sumtreemap`, and `httpclientcore` declare **Apache-2.0**. Their production files carry Apache SPDX headers, and the exact upstream license and notice are retained in [LICENSES/Apache-2.0.txt](../LICENSES/Apache-2.0.txt). The remaining fourteen source crates declare **GPL-3.0-or-later**, retained in [LICENSE](../LICENSE).

The path-component source's Rust-standard-library provenance, including `std::path::Components` and revision `315ecf4a9`, remains in its indexed source comments. No source-specific notice was removed.
