# Eighth source validation

## Source and coverage

The translated source is `crates/agent_ui/src/agent_panel.rs` at Zed commit `1ee5d079e0c70319134f3579db345be210b808bb`, from the existing depth-one checkout. It is rank 8 by on-disk bytes in `top50.txt`: 582,478 bytes and 15,254 lines. The prefix before the trailing test module ends at line 7,113 and occupies 272,232 bytes.

The inventory and translation map contain 238 production functions and 14 excluded test-only helpers. All 233 source-prefix comment entries are preserved in the indexed V ledgers. The module contains 32 V files. `python3 scripts/check_translation.py` verified every source entry appears once, every mapped V symbol exists, and every recorded comment is present. It also passed for the existing seven source translations. This is a source/declaration audit, not a behavioral test suite.

## Compilation

The compiler is V 0.5.2 at `7fc0a72b4dedc8855ccb539f41831ba0ecb49a76`, as recorded in `toolchain.json`. The complete new module was built as a native shared library with:

```sh
v -ownership -enable-globals -nocache -message-limit 1000 \
  -shared -o build/libagentpanel.so agentpanel
```

The combined executable, importing all seven modules for the eight source translations, was also built successfully with ownership checking enabled:

```sh
v -ownership -enable-globals -nocache -message-limit 1000 \
  -o build/zed_acp_thread .
```

Both builds completed with exit status 0. They emitted notices for unused host callback parameters/helpers and mutable references obtained from shared heap handles, with no compile errors. No ownership checks were removed, and `agentpanel` contains no `unsafe` blocks.

One combined-build attempt crashed inside the compiler's parallel `ownership_collect_synthetic_drop_types` preparation, while rehashing a compiler map. A sequential retry of the same source succeeded. The build script now adds the compiler's supported `-no-parallel` flag for the agent-panel library and combined executable to avoid that parallel generation path. Ownership checking remains enabled. The final combined executable also completed successfully with this serialized generation mode:

```sh
v -ownership -enable-globals -nocache -no-parallel -message-limit 1000 \
  -o build/zed_acp_thread_serial .
./build/zed_acp_thread_serial
```

The compile and example execution both returned exit status 0. The example output was unchanged.

The new imports also exposed two ownership-sensitive reads in the existing conversation implementation. `thread_controls_plans.v` now borrows/clones the in-progress plan entry before reusing the statistics. `thread_entries_subagents.v` reads a stop button's session ID directly from the shared child view instead of consuming an optional temporary. Their behavior and source maps are unchanged.

## Example execution

The combined example completed with exit status 0. In addition to the earlier transcript, conversation, ThreadView, workspace, LSP, Git-panel, and editor-element output, it reported:

```text
Agent panel: Zed Agent; layout: with_rem_size; retained threads: 0
Pending agent panel host operations: 21
```

The example constructs a project/workspace snapshot, registers panel actions, creates the panel, initializes its draft, and renders its element tree. Pending effects remain explicit; it does not claim to open native windows, spawn a terminal, connect an agent, or write a database.

## Source review and integration

Manual review covered restoration precedence, archived/missing metadata, native agent wire identity, collaboration restrictions, UUID compatibility, 64-bit serialized path ordering, loading-session preservation, draft promotion/reclamation, retention limits, callback delivery and cancellation, model selection, sibling worktree completion, terminal startup/handshakes, title changes, notification visibility, clipboard sequencing, font persistence, and weak versus retained UI captures.

The concurrent seventh-source commit `37f4edeaa45c1e5c230b375b0a7915aa2bbb0b1c` was incorporated by fast-forward before the final integration builds. Its files and existing test records were preserved. `top50.txt` remains unchanged, including the existing expansion to 100 ranked entries.

**No tests were written, ported, or run for this eighth-source work.** The trailing Rust test module and 14 test-only helpers are excluded. The existing test suites from earlier ports were not invoked. Compilation, source/comment inventory checks, source review, and the example execution do not prove full runtime equivalence to Zed. External host contracts are documented in `agent_panel_adapters.md`.
