# Rank 21: Project search validation

Validated on **2026-11-29**. [project_search_validation.json](project_search_validation.json) records the source hash, compiler hash, commands, native artifact hashes, all test names, and hashes of the V files.

## Result

- **127 production functions** are mapped to executable V declarations. Both test-support helpers and the inline Rust test module are excluded under the established source scope.
- All **63 production-scope comments** survive exactly in the indexed V comment ledger, with adapted comments beside the translated logic.
- The five action declarations, 15 workspace registrations, constructors, asynchronous continuations and retained rendering callbacks have a separate [coverage audit](project_search_action_constructor_audit.json).
- The module passes ownership checking and compiles as a native shared library with **zero errors, warnings, or notices**.
- All **29 native V regression tests** compile with ownership checking and pass.
- All **678 Unicode Uppercase ranges** were compared directly against the ranges decoded from Rust 1.100.0's Unicode 18 table; every range matches.

The pinned Rust input is 370,962 bytes, 9,727 lines, with SHA-256:

```text
e0200809091c9f50d1ccaf3138dc4a1c817ca5073d5e524b4748914cd353f431
```

The production scope is lines 1–3547, totaling 132,773 bytes. The excluded inline test module occupies lines 3548–9727. Exact repository, commit, blob, crate license and imported Unicode attribution are in [project_search_upstream.json](project_search_upstream.json).

## Compiler and commands

The compiler is V **0.5.2**, pinned to commit `7fc0a72b4dedc8855ccb539f41831ba0ecb49a76`, with the repository's existing preallocation map-rehash patch. Compiler SHA-256:

```text
fdd32a2e9ce09e36acc3b0a51393fe018256788a572c5e9614ea258a95b6eacd
```

Every production check, library build and test executable uses:

```text
-ownership -enable-globals -nocache -no-parallel
```

Reproduce with the pinned ownership compiler:

```sh
python3 scripts/check_translation.py

/absolute/path/to/v_ownership -ownership -enable-globals -nocache -no-parallel \
  -check -shared projectsearch
/absolute/path/to/v_ownership -ownership -enable-globals -nocache -no-parallel \
  -shared -o build/libprojectsearch.so projectsearch

V_COMPILER=/absolute/path/to/v_ownership ./scripts/test_projectsearch.sh
```

The test script compiles the actual `_test.v` executable directly. It avoids the pinned compiler's `v test` driver, which does not pass its own ownership check. No compiler source or allocator patch was changed for this translation.

## Behavior covered

The 29 tests cover these concrete risks:

| Area | Verified behavior |
| --- | --- |
| Query syntax and Unicode | Nested/escaped comma splitting, empty patterns, Unicode smartcase including Other_Uppercase, titlecase exclusion, NBSP/EM SPACE trimming, regex seed escaping, all-panel validation, read-only invalid-glob fallback, sorted/deduplicated opened-buffer signatures and multi-worktree path policy |
| Search timing and prompts | 250 ms debounce, same-input suppression, Enter refresh, smartcase updates, empty-query clearing, dirty-editor suppression, Save/Don't Save/Cancel control flow, waiting for save completion, and logging a save error while continuing the search |
| Streaming reuse | Previous suffix preservation, unchanged anchor retention, path pruning, duplicate/out-of-order replacement, one warning, activity updates, limit/no-results distinction, and a foreground turn stopping at 64 prepared buffers |
| Cancellation and failures | Whole-batch validation before acquiring leases, late reply rejection, generation replacement, discarded terminal captures, real native failure reporting and preservation of earlier results |
| Ordered anchoring and handoff | Handoff waits for its whole chunk; non-reuse completions apply in request order even when replies arrive in reverse order; an already-closed transferred receiver completes after reattachment |
| Lifetimes and cloning | Independent cloned models, no copied live task, weak callback/language cancellation, strong captures surviving queue draining, query-held open buffers, editor-held multibuffers and their buffers, and cancellation of an unclaimed external receiver |
| Replacement and navigation | An actual fixture editor transaction changes `hello hello` to `bye bye`, match vectors are restored after replace-all, wrap guards emit the no-more-matches effect, and pending replacement differs for typing versus confirmed searches |
| History and UI actions | Draft restoration, editor history guards, field focus cycling, rendered button dispatch into the live entity, deferred toggles, modal propagation and active-pane search deployment |
| Pinned UI imports and standalone behavior | Exact imported placeholder text, 24-character Unicode title truncation, landing rendering and explicit unavailable-native errors |

The tests found and drove fixes for consuming an owned optional path limit inside a pruning loop, premature buffer retention on partially invalid input, leaked terminal stream captures, native queue-drain retention, closed-receiver reattachment, source query/editor strong leases and outer task completion after logged save errors. The implementation uses ordinary checked ownership, explicit clones, IDs and typed adapters. It has no `unsafe` ownership bypass.

## Coverage and integration limits

The function map proves complete source-entry coverage; the comment ledger independently verifies exact preservation. The tests exercise the translated control flow and ownership using typed native fixtures. They do not run a live Zed project, its filesystem search engine, GPUI renderer, or native editor. Those sibling dependencies are the explicit result-bearing boundaries in [project_search_adapters.md](project_search_adapters.md). Source-local decisions and continuations remain executable V; an absent native dependency is never silently replaced by successful empty output.

The repository root owns the combined multi-module build and publication. This module's validation record covers its standalone production library and native tests; the combined result is recorded by the root integration workflow.

Regenerate the source artifacts only from the byte-exact pinned file:

```sh
python3 scripts/record_project_search_translation.py \
  /path/to/zed/crates/search/src/project_search.rs
```
