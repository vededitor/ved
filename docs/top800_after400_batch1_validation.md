# Ten ownership translations from the expanded top800 ranking

## Result

All ten selected sources are translated and validated. The pinned Rust revision is `1ee5d079e0c70319134f3579db345be210b808bb`. The new `top800.txt` contains exactly 800 entries; the complete previous `top400.txt`, including its header, is an identical byte prefix. Sorting and source exclusions are unchanged. Every selected source is at rank 400 or higher and had no primary map or reservation at selection time.

The source inventory covers **67 production functions**, **90 original production comment tokens**, and **1,343 production-section Rust lines**. The full source files contain 5,491 lines, including inline test modules excluded from the production inventory. Focused V behavior tests replace those test harness dependencies.

| Rank | Rust source | V module | Production Rust lines | Functions | Comments | Behavior groups |
|---:|---|---|---:|---:|---:|---:|
| 420 | `crates/terminal_view/src/terminal_path_like_target.rs` | `terminalpathtarget` | 157 | 4 | 0 | 9 |
| 569 | `crates/languages/src/cpp.rs` | `cppconfig` | 10 | 1 | 0 | 2 |
| 610 | `crates/task/src/vscode_format.rs` | `vscodetasks` | 175 | 4 | 6 | 10 |
| 699 | `tooling/xtask/src/tasks/gpui/crate_graph.rs` | `gpuicrategraph` | 84 | 5 | 3 | 7 |
| 726 | `crates/gpui/src/platform_scheduler.rs` | `platformscheduler` | 191 | 14 | 8 | 11 |
| 730 | `crates/agent_servers/src/acp/terminal_updates.rs` | `terminalupdates` | 110 | 3 | 6 | 11 |
| 735 | `crates/gpui/src/tab_stop.rs` | `tabstop` | 183 | 14 | 13 | 10 |
| 738 | `crates/agent/src/pattern_extraction.rs` | `patternextraction` | 192 | 15 | 28 | 7 |
| 757 | `crates/agent/src/templates.rs` | `agenttemplates` | 96 | 3 | 18 | 6 |
| 790 | `crates/util/src/archive.rs` | `utilarchive` | 145 | 4 | 8 | 15 |

## Validation

The collective gate used unmodified **V 0.5.3 9631b42**, revision `9631b42b5dff41be739e6666d33bdee515bc45b1`, with the explicitly built `v_ownership` executable. The compiler was refreshed through `scripts/update_v.sh`; no historical compiler patch or pin was applied. The receipt records both compiler binary hashes, source/input fingerprints, and the normalized environment.

```text
-ownership -nocache -b c -cc gcc -gc none -no-parallel -W -no-skip-unused
```

All ten complete production modules compiled with every declaration enabled. **88 behavior groups** passed normally and under ASAN/UBSAN. **22 negative ownership fixtures** failed at their exact marked source line with the intended diagnostic. **10 imported positive controls** compiled and ran normally and sanitized. The combined ten-module executable also compiled and ran in both modes.

LeakSanitizer process-wide leak scanning is disabled because the V runtime and imported library allocation policies are outside this batch. Targeted native allocation/release counters, Arc strong counts, Weak expiry, cancellation, and failure-path cleanup assertions remain active. The validator rejects V double-string-free diagnostics even when a process exits with status zero.

## Ownership and source review

- Terminal path tasks preserve hover-before-spawn resolution, deferred open resolution, weak terminal updates, error propagation and cancellation. Owned task interfaces retain their captures. Native path/working-directory bytes, Entry/position payloads, directory state and hovered-word identity survive forwarding. Private result storage enforces the source Option zero-or-one invariant.
- Semantic rules borrow validated UTF-8 asset bytes and preserve the three distinct failure paths. Agent templates use shared Arc ownership, an explicit borrowed project lifetime, complete prompt serialization and exact-once native engine release after shared-owner scope exit or rendering failure.
- Crate graph queries preserve development-edge filtering, workspace/fork selection, reverse explanations, graph lifetimes and URL path normalization. Permission patterns preserve escaping, ordered deduplication, fail-closed shell parsing and typed path/URL/Unicode boundaries.
- Tab stops preserve group ordering, insertion ties, latest duplicate-ID lookup, wrapping, replay, clearing and derived cloning. Public navigation returns owned Arc-backed focus handles.
- The platform scheduler preserves session wrapping, exclusive pinned-future polling, timed waits, weak scheduling callbacks, timer completion/cancellation and dedicated execution. UTC seconds/nanoseconds are distinct from the documented monotonic nanosecond clock. Native guards and pending callback captures have explicit cleanup.
- VS Code task conversion preserves flattened fields, generated labels, dependsOn precedence, conversion-error filtering, cwd overrides and exact variable-substitution boundaries. Unicode whitespace, empty env substitutions and Rust-derived TaskTemplate defaults have regression coverage.
- ACP terminal updates preserve undefined/null/value states, strict canonical base64, session checks, sanitized parser errors and event-scoped metadata. ZIP extraction preserves stream/seekable control flow, unsafe-path rejection, component-based parent paths, drive-relative joins, permissions and contextual errors. Readers, temporary files, entry readers and output files have exact release checks on success, failure and cancellation.

Current V ownership inference does not reject every projected-reference or retained-string-borrow misuse. The public boundaries avoid those unchecked cases through independent owned copies or retained owners; the source private focus helper is used only for immediate reads or owned cloning. Negative fixtures test relationships that the unmodified compiler actually enforces. The individual source maps document module-specific adaptations.

## External integration boundary

Missing grammar/settings, template, shell parser, path/URL, Cargo/Guppy, GPUI, ACP and ZIP/filesystem services are explicit typed adapters. Unconnected native operations fail explicitly, or a typed optional lookup reports absence as documented. In-scope Rust production algorithms are translated; native application integration still requires implementing or connecting those external services. This validation does not establish a complete running Zed editor or revalidate older primary translations.

## Reproduce

Use a Rust checkout at the pinned revision and a current unmodified upstream compiler:

```sh
mkdir -p build/tmp
TMPDIR="$PWD/build/tmp" bash scripts/update_v.sh
(
  cd build/toolchain/v
  TMPDIR="$PWD/../../tmp" ./v -d ownership -o v_ownership cmd/v
)
V_COMPILER="$PWD/build/toolchain/v/v_ownership" \
  python3 scripts/validate_top800_after400_batch1.py ../zed-source \
  --sanitizers --output build/top800_after400_batch1_validation.json
```

Ranking, coverage and LOC commands:

```sh
python3 scripts/rank_rust_sources.py ../zed-source \
  --revision 1ee5d079e0c70319134f3579db345be210b808bb --limit 800
python3 scripts/audit_top400_coverage.py --revision HEAD --ranking-limit 800 \
  --selection docs/top800_after400_batch1_selection.json --output build/top800_coverage.json
python3 scripts/measure_translation_progress.py ../zed-source \
  --target-revision HEAD --ranking-limit 800 --output build/top800_progress.json
python3 scripts/verify_top800_after400_batch1_publication.py \
  --revision HEAD --output build/top800_publication.json
```

## Evidence

- [Pinned ranking provenance](top800_ranking.json)
- [Completed source selection](top800_after400_batch1_selection.json)
- [Collective validation receipt](top800_after400_batch1_validation.json)
- [Published-file fingerprint proof](top800_after400_batch1_publication.json)
- [Committed primary coverage](top800_after400_batch1_coverage.json)
- [Whole-project Rust/V LOC and coverage](top800_after400_batch1_progress_after.md)
- [Combined example](../examples/top800_after400_batch1/main.v)
