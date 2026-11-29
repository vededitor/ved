# Rank 20 translation validation

## Pinned source coverage

| Property | Recorded value |
| --- | --- |
| Upstream commit | `1ee5d079e0c70319134f3579db345be210b808bb` |
| Source | `crates/workspace/src/pane.rs` |
| Complete source | 377,300 bytes; 9,963 lines |
| SHA-256 | `bca4935e0395d072debf5937dc69e297d210818790683e5cab5e670e236ab750` |
| Production section | Lines 1–5112; 198,276 bytes |
| Named production bodies | 165, all mapped to declared V functions |
| Original production comments | 148, preserved verbatim in the indexed V ledger |
| Production macro mappings | 23, including action/split macros and inline expansions |
| Action declarations | 36: 18 unit actions, 6 split actions and 12 explicit action types |
| Inline tests | Excluded; none ported, created or run |

The recording script verifies the exact complete-source hash and expected
production section/counts before writing the inventory, function/macro map,
comment map and upstream metadata. It completed successfully after the final
production edits. The common repository coverage checker also reported all 165
bodies, all 148 comments and all 23 macro mappings present.

## Ownership and formatting

The final production module passed the configured V 0.5.2 ownership checker
(`v_settings_mapfix`, revision
`7fc0a72b4dedc8855ccb539f41831ba0ecb49a76`), with exit code **0**:

```sh
TMPDIR=/workspace/scratch/274e2c6428f8/toolchains/tmp \
  /workspace/scratch/274e2c6428f8/toolchains/v/v_settings_mapfix \
  -ownership -enable-globals -nocache -no-parallel -message-limit 1000 \
  -check -shared workspacepane
```

The only diagnostic was the pre-existing unused `cx` parameter notice in
`workspace/open.v`. There were no `workspacepane` diagnostics. The production
files were formatted with the supplied normal V formatter; the ownership
compiler was not used to bootstrap the formatter.

Native C compilation and the combined repository build are handled by the
central integration task after the module is frozen. This module task ran no
native C build and no tests.

## Independent source-review corrections

The save/close review checked active-last sorting, batch versus individual
cancellation, reload-error distinctions, modal guard removal, explicit-save
dirty behavior, conflict handling, and save-as/deleted-file early returns.

The history review checked shared versus forked identities, shared timestamp
clocks, empty-clear behavior, disabled-mode notifications, preview-close
suppression, row-based deduplication, forward-stack clearing, bounded stacks and
tag-cursor adjustment when entries are removed.

The native-lifetime review removed an owning weak-item registry and added real
native weak upgrades, weak canonical self identities, explicit release
observers and source-strong lease captures. Immediate operations share one
sequence and can be drained as a single ordered stream. Synchronous item
deactivation callbacks capture both history mode and preview status.

The independent UI/deferred review found and corrected a window-routing gap.
Save, close and drop continuations consume replies only for their captured
window. Window-deferred and next-frame callbacks retain their window ID and
stay queued when another window is processed; App-only history deferrals remain
independent of window lifetime. Native UI action effects carry the captured
window ID, including Rename, read-only menu operations, permalinks and custom
item actions.

## Production integration

The public example entry point is:

```v
println(workspacepane.example_summary())
```

It exercises the production local navigation-history operations and reports
their actual resulting state plus the action-definition count. It does not
create a native request, provide a fabricated native completion or perform a
test assertion.

Actual window integration requires the typed external GPUI/item/workspace
adapters documented in `workspace_pane_adapters.md`. Those boundaries remain
explicit; native prompts, file operations, saves, cloning and path opening are
not assumed to have completed merely because a request was queued.

## Final integration result

The native shared library, the combined ownership-enabled executable and its
production example all completed with exit code 0. Source hashes were unchanged
throughout the final build. See the [batch validation](ranks_20_22_24_validation.md)
and [machine-readable build record](ranks_20_22_24_build.json), including the
combined compiler scheduling patch. No tests were run.
