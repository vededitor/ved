# Ranks 17, 19 and 21: combined validation

The three ports were implemented in parallel against Zed commit `1ee5d079e0c70319134f3579db345be210b808bb` and integrated on top of `b0df530f25c19c8e686019cf6968df9526bbffc0`, preserving the concurrently published rank-18 application port and the subsequent ranks 20, 22 and 24 commit. The initial nineteen-module build had already passed when that second update advanced `main`; the final build includes all twenty-two modules.

## Verified scope

| Rank | Rust source | V module | Production bodies | Interface declarations | Preserved comments | Passing native regressions |
| --- | --- | --- | ---: | ---: | ---: | ---: |
| 17 | `crates/agent/src/thread.rs` | `agentthread` | 271 | 20 | 569 | 107 |
| 19 | `crates/markdown/src/markdown.rs` | `markdownview` | 210 | 0 | 176 | 25 |
| 21 | `crates/search/src/project_search.rs` | `projectsearch` | 127 | 0 | 63 | 29 |
| Total | | | **608** | **20** | **808** | **161** |

The source byte counts, line counts and SHA-256 hashes were checked against the exact pinned Rust files. The whole-repository source checker passed all twenty-three source inventories and their indexed comment checks. Inline Rust tests and test-support helpers remain outside the scope defined by `top50.txt`; the V regressions test the translated production behavior and native integration contracts.

The individual records contain the complete test names, coverage and limitations:

- [Agent thread validation](agent_thread_validation.md) and [machine record](agent_thread_validation.json).
- [Markdown validation](markdown_validation.md) and [machine record](markdown_validation.json).
- [Project search validation](project_search_validation.md) and [machine record](project_search_validation.json).

All three standalone native shared libraries built successfully. Each regression suite was compiled directly with ownership checking and executed successfully. The bundled V test driver was not used because that driver's own code does not pass this pinned compiler's ownership checks.

## Combined build and execution

The complete twenty-two-module application compiled and ran with exit code zero:

```sh
v_ownership_serial -ownership -enable-globals -nocache -no-parallel \
  -o build/zed_acp_thread .
./build/zed_acp_thread
python3 scripts/check_translation.py
```

The final combined build used V 0.5.2 at commit `7fc0a72b4dedc8855ccb539f41831ba0ecb49a76`, with the repository's allocator patch and its incoming serial generic-instance scheduling patch. The new compiler SHA-256 is `7a5efaf82558095f70e5fb1f99acf04a4adfabbee7f5ff6b70fbacd977bbf987`; the [bootstrap record](parallel_ports_compiler_bootstrap.json) records its exact source, patches, build command and empty diagnostics. The scheduling patch joins the same generic check before transformation and preserves all ownership checks. The 161 standalone regressions used the allocator-only compiler recorded in the individual reports, SHA-256 `fdd32a2e9ce09e36acc3b0a51393fe018256788a572c5e9614ea258a95b6eacd`. No further compiler patch or ownership bypass was introduced by this integration.

The final combined build produced **zero errors and zero warnings**. It retained **13 compiler notices in existing modules** concerning immutable references, shadowing and unused parameters/functions; none originated in the three new ports. The new standalone builds and regression executables reported no diagnostics.

All **633 production input files** were hashed before and after compilation; no input changed during the final build. Their hashes were checked again before publication. The [machine-readable combined record](parallel_ports_validation.json) contains the input digest, the new port file hashes, executable size/hash, compiler notices, full source-check output and full example output.

The new example paths confirmed that title generation and Markdown parsing remain pending until an actual native result is supplied, and exercised Unicode smart case, glob splitting and owned project-search view state. All prior examples, including ranks 18, 20, 22 and 24, also ran successfully in the same executable. Earlier ports' behavioral suites were not rerun.

## Corrections covered by the final gates

The native tests and independent cross-review checked asynchronous state transitions and ownership behavior beyond declaration coverage. Corrected cases include failed compaction followed by late stream data, local empty-summary errors, tool results arriving out of start order, simultaneous authorization/settings changes, stale weak thread generations, cached optional state, title callbacks and completed shared summaries, native Markdown prepaint ordering, Unicode path filters and exact tab-title truncation.

The combined build also exposed the pinned compiler's imported embed-file default expansion. `agentthread/prompts.v` keeps those conversions inside the defining module and preserves the exact upstream prompt files. A focused importing-module build and the final combined application both passed with the corrected defaults.

## Native integration scope

Missing model providers, tools, GPUI services, Markdown parsers/renderers, search engines, filesystem-policy algorithms and other sibling modules have typed adapter contracts. Asynchronous work remains pending until a real completion arrives; unavailable synchronous adapters return explicit errors. These validations cover the V implementation and supplied native fixtures, not a running Zed GUI or live external providers. See the three adapter guides for the host obligations.
