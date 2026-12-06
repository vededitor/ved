# Eleventh ten-file ownership batch within ranks 1–300

**Completed, validated and published.** Ten previously untranslated primary
Rust sources now have V implementations using `-ownership`. Complete maps cover
**449 production functions**, **921 original
production comment tokens**, and **15,869 production-section lines**.

Rust revision: `1ee5d079e0c70319134f3579db345be210b808bb`.
Selection baseline: `86f937b4a1d70446a19a1b153fd29bba46e32a04`.
Source publication: [`e60695e5058c`](https://github.com/vlang/zed.v/commit/e60695e5058cf06fcbcc30f5c79d9bb5702e5674).

| Rank | Rust source | V module | Functions | Comments | Behavior groups | Ownership rejections |
|---:|---|---|---:|---:|---:|---:|
| 211 | `crates/extensions_ui/src/extensions_ui.rs` | [extensionsui](../extensionsui) | 48 | 29 | 14 | 2 |
| 212 | `crates/remote_server/src/server.rs` | [remoteservercore](../remoteservercore) | 40 | 20 | 14 | 2 |
| 215 | `crates/debugger_ui/src/new_process_modal.rs` | [debuggernewprocess](../debuggernewprocess) | 40 | 4 | 11 | 3 |
| 224 | `crates/search/src/text_finder/delegate.rs` | [textfinderdelegate](../textfinderdelegate) | 52 | 103 | 14 | 2 |
| 227 | `crates/debugger_ui/src/session/running/variable_list.rs` | [debuggervariablelist](../debuggervariablelist) | 47 | 13 | 8 | 3 |
| 228 | `crates/editor/src/completions.rs` | [editorcompletions](../editorcompletions) | 36 | 53 | 35 | 2 |
| 241 | `crates/remote_server/src/headless_project.rs` | [headlessproject](../headlessproject) | 29 | 25 | 13 | 2 |
| 268 | `crates/workspace/src/pane_group.rs` | [panegroup](../panegroup) | 69 | 36 | 23 | 6 |
| 272 | `crates/sandbox_linux/src/net.rs` | [sandboxnet](../sandboxnet) | 54 | 173 | 13 | 2 |
| 281 | `crates/settings_content/src/settings_content.rs` | [settingscontent](../settingscontent) | 34 | 465 | 12 | 2 |

All selected ranks are at most 300. Previously implemented or separately
reserved ranks 219, 223, 226, 236 and 250 were excluded. The audit verifies each
pinned Git blob, byte count, ranking entry, complete production ranges,
receiver-qualified V targets and every inventoried source comment. Inline Rust
test modules are outside the production inventory; V regressions test the ports.

## Logic and ownership

The batch implements extension search/install/rebuild/UI workflows; remote
server startup, IO, logging and settings; debugger configuration, processes and
variables; text-finder search, navigation and rendering; editor completion,
snippet, transaction and formatting flows; headless project/file/search/kernel
operations; pane trees, layout and dragging; sandbox networking; and settings
parsing, serialization, schema and merge behavior. Per-module source maps record
every translated function and its typed external-service boundaries.

Owned values move, borrowed APIs carry explicit apostrophe lifetimes, shared
native captures use actual Arc/Weak owners, and unique task/callback destructors
release resources. Custom Drop bodies also release collection elements, backing
allocations, strings and concrete interface/error payloads. Native lifetime
regressions cover cancellation, weak expiry, detached work and retained UI owners.

Current V does not reject every owner move through an aggregate borrow. Pane
lists retain stable tree snapshots; structural edits copy the tree while a
snapshot remains live. Render contexts retain native guards and follower/call
data, while workspaces remain weak. Private provenance references preserve
checked loans but are never used for operational access. Consuming
`into_decorator()` conversions handle temporaries explicitly. Valid retained
owner controls are counted separately from actual compiler rejections.

Fidelity regressions cover ASCII case conversion, server version ordering,
settings collection merges, search batching, UTF-8 completion prefixes, formatting
cursor pinning, pane collapse/snapshot behavior, half-open bounds, saved-flex
validation, distinct keyboard/drag normalization, pixel NaN ordering and borders.

## Validation

The toolchain was refreshed through `scripts/update_v.sh`: **V 0.5.3 d2e47e4**,
upstream revision `d2e47e499b4ebf28bb09d06db79230c9e8dd38ac`. It remained unmodified.

- Ten full production builds with `-ownership -gc none -no-skip-unused
  -no-parallel -cc gcc -nocache`.
- **157 behavior groups** passed normally and under
  **AddressSanitizer and UndefinedBehaviorSanitizer**.
- **26 ownership fixtures** produced their intended
  compiler diagnostics; none was executed.
- **11 positive controls** ran normally and sanitized.
- **74 named lifetime groups** check native release,
  weak expiry, cancellation and retained callback/resource owners.
- The [combined executable](../examples/top400_batch11/main.v) imports all ten
  modules, links all production declarations, and runs pure behavior checks
  normally and under both sanitizers.
- Final aggregation rechecks exact module, map, dependency, validation-support
  and compiler identities from frozen per-module gates.
- The [publication proof](top400_batch11_publication.json) checks
  **209 committed files** and exact module/dependency file sets.

Process-wide leak detection is disabled. Targeted release counters, weak-expiry
assertions and concrete payload-destruction checks remain enabled. Typed
placeholders define missing native and sibling services; the tests use supplied
adapters. Running the complete editor requires those integration boundaries.

## Coverage and reproduction

The immutable [top400 audit](top400_batch11_coverage.json) increases accepted
primary-source coverage from **375/400** to
**385/400 (96.25%)**. All ten selected
sources are absent from the baseline's completed set and present in the published
set. A [top800 snapshot](top400_batch11_top800_coverage.json) records concurrent work.

Refresh V for new work. Historical reproduction requires the recorded compiler
identity; the finalizer rejects a mismatch.

```sh
V_COMPILER="$PWD/build/toolchain/v/v" python3 scripts/validate_top400_batch11.py --require-complete --sanitizers --jobs 1
V_COMPILER="$PWD/build/toolchain/v/v" python3 scripts/finalize_top400_batch11.py
python3 scripts/report_top400_batch11.py e60695e5058cf06fcbcc30f5c79d9bb5702e5674
```

See the [aggregate receipt](top400_batch11_validation.json), per-module receipts,
source maps, [selection](top400_batch11_selection.json) and compiler report for
machine-readable evidence. Completed ports and review corrections were pushed
incrementally to `main` with expected-parent updates preserving concurrent work.
