# Ranks 20, 22 and 24 translation validation

## Pinned source and coverage

All three translations use the existing depth-one Zed checkout at
`1ee5d079e0c70319134f3579db345be210b808bb` and the ranks already recorded in
`top50.txt`. The ranking file is unchanged.

| Rank | Rust source | V module | Production section | Function bodies | Preserved comments |
| --- | --- | --- | --- | ---: | ---: |
| 20 | `crates/workspace/src/pane.rs` | `workspacepane` | Lines 1–5112 | 165 | 148 |
| 22 | `crates/agent_servers/src/acp/v2.rs` | `acpv2` | Lines 1–2118 | 84 | 30 |
| 24 | `crates/git_ui/src/git_graph.rs` | `gitgraph` | Lines 1–5439 | 151 | 109 |

The batch accounts for **400 production function bodies and 287 comments**.
Seven Git graph test-only helpers and the three trailing inline test modules
are excluded. No tests were written, translated or run for this batch.

Each module has a pinned-source inventory, function/declaration map, exact
comment ledger and regeneration script. The shared coverage checker verifies
the new modules alongside all previously translated files. The pane records
36 actions and both local action-generating macros. ACP v2 records all nine
source struct field inventories. Git graph records all thirty constructor
fields, eight actions, four SQL migrations, the database registration and both
complete query statements.

## Translated behavior and review

`workspacepane` implements item ordering and activation, pinned and preview
tabs, navigation and tag histories, save/close decisions and continuations,
drag/drop, rendering decisions and callbacks. Histories preserve shared
identity and fork behavior. Native weak projections avoid keeping closed items
alive. The native operation drain preserves the ordering of requests, effects
and cancellation. Deferred and suspended work retains its originating window.

`acpv2` implements the v2 connection and session state machines, request scope
lifetimes, ordered response application, authentication, context/capability
checks, configuration defaults, receipt acceptance and cancellation. Native
project, thread and elicitation references have actual strong lease tokens.
Response gates stay held through foreground cancellation and cleanup
registration. Pending initialization cleanup checks the operation and thread
generation before removing an entry. The native SDK boundary identifies v2
schema types; its internal dispatch labels do not claim direct wire
compatibility.

`gitgraph` implements lane construction, commit lines and canvas geometry,
changed-file trees, selection/search continuations, reference menus, rendering
callbacks and persistence decisions. Graph dispatch validates entity identity.
Rendered frames retain captured focus, column, menu, Markdown and scrolling
resources. Persisted hidden-column masks keep the source's bit compatibility
and reject restoration of an all-hidden layout.

Independent source review covered pane save/close/history decisions and its
UI/deferred callbacks; ACP ownership, request publication, acknowledgement and
cleanup order; and Git graph lane, rendering, workspace integration and
persistence paths. The review led to the ownership and ordering corrections
described above.

## Build validation

All three whole modules passed the ownership compiler's `-check -shared`
phase. The final native-library and combined-program results are recorded in
[`ranks_20_22_24_build.json`](ranks_20_22_24_build.json):

| Validation | Exit code | Result |
| --- | ---: | --- |
| Source/function/comment coverage | 0 | All twenty source inventories accounted for |
| `libworkspacepane.so` native build | 0 | One existing `workspace/open.v` notice; no warnings or errors |
| `libacpv2.so` native build | 0 | No diagnostics |
| `libgitgraph.so` native build | 0 | No diagnostics |
| Combined native executable | 0 | Thirteen existing notices; no warnings or errors |
| Production example | 0 | Existing examples and all three new summaries completed |

The same **581 production V inputs** were hashed before the native builds and
after the combined build/example; none changed. Their ordered manifest SHA-256
is `969489bb0850f5223cfab56ee25b6a907ee4892bd2c0db42710c49358d3e0c5f`.
`top50.txt` retains SHA-256
`ee7ed9b68d196440d0c145301b0738acd1043d65781b1075c7260b0a7b6d9a5f`.

The initial combined compiler process was killed with signal 9 after reporting
the thirteen existing notices and no compiler errors. Source inspection found
that the pinned driver still ran its generic-instance checker alongside
transformation under `-no-parallel`. The retry used the scheduling-only
[`v-serial-instance-check.patch`](../scripts/toolchain/v-serial-instance-check.patch)
to join that same checker before transformation. All generic, library-instance
and ownership checks remain enabled; positive nonzero child exits are
propagated. The retry completed in 149.88 seconds. The unchanged, successful
standalone library builds were reused after verifying their binary and source
hashes.

The compiler is V 0.5.2 at
`7fc0a72b4dedc8855ccb539f41831ba0ecb49a76`, using the existing
[`v-prealloc-map-rehash.patch`](../scripts/toolchain/v-prealloc-map-rehash.patch).
The combined compiler also applies the serial scheduling patch above. Neither
patch changes ownership rules. Its successful bootstrap and unchanged compiler
inputs are recorded in
[`ranks_20_22_24_compiler_bootstrap.json`](ranks_20_22_24_compiler_bootstrap.json).
All final builds use:

```text
-ownership -enable-globals -nocache -no-parallel -message-limit 1000
```

The native commands build every production body in each new module, including
functions not reached by the combined example:

```sh
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -message-limit 1000 \
  -shared -o build/libworkspacepane.so workspacepane
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -message-limit 1000 \
  -shared -o build/libacpv2.so acpv2
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -message-limit 1000 \
  -shared -o build/libgitgraph.so gitgraph
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -message-limit 1000 -show-timings \
  -o build/zed_acp_thread .
./build/zed_acp_thread
```

The combined example retains the existing examples and calls each new
module's `example_summary()`. The new summaries use local production state;
they do not fabricate native completions. The build record includes exact
commands, exit codes, diagnostic counts, binary hashes, compiler/patch hashes,
the example output and a before/after production-source manifest.

## Integration boundaries

Missing GPUI, native SDK, Git, database, filesystem, process and sibling-module
services remain explicit typed adapters. Native requests require real replies
or produce the documented missing-adapter error. Queued effects require a host
to execute them. Source coverage and successful ownership/native compilation
do not establish complete runtime equivalence or a complete native Zed
application.

The module-specific contracts are
[`workspace_pane_adapters.md`](workspace_pane_adapters.md),
[`acpv2_adapters.md`](acpv2_adapters.md) and
[`git_graph_adapters.md`](git_graph_adapters.md).
