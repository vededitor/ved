# Twenty incomplete ranked sources: V ownership translation

This batch completes the 20 source numbers announced before translation: **620, 674, 779, 815, 818, 822, 823, 824, 826, 830, 832, 835, 836, 837, 839, 841, 876, 884, 886, and 959**. Work was split across four parallel workers.

The source revision is [`1ee5d079e0c70319134f3579db345be210b808bb`](https://github.com/zed-industries/zed/tree/1ee5d079e0c70319134f3579db345be210b808bb). The [selection manifest](top1000_gaps20_selection.json) records exact source paths, Git blobs, SHA-256 hashes, byte and line counts, and production inventories. Source test-only sections are excluded by the ranking inventory; new V behavior tests cover the translated production logic.

## Why these files were selected

The baseline was `731936e8e362ae2e9bed668de310f6349ddd2d8c`. Thirteen sources had old reservations without a primary module or source map. Seven had supporting fragments elsewhere, but lacked a complete primary translation: ranks 815, 818, 826, 876, 884, 886, and 959. They are recorded as completions of incomplete sources, rather than described as untouched files. Already complete primary translations, including ranks 981–1000, were excluded.

The [selection proof](top1000_gaps20_selection_proof.json) verifies the absent primary module/map paths against the baseline Git tree and identifies 21 baseline blobs containing the seven sources' supporting fragments. Each entry explains the missing production behavior. The [immutable gate selection](top1000_gaps20_gate_selection.json) preserves the exact selection bytes used by the individual validation reports; the final manifest changes only completion status fields.

## Source coverage

The maps account for **344 production function or trait declarations** and **482 original production comment tokens**. Rank 832 defines macros rather than ordinary functions; all **19 macro arms** are represented by typed V query descriptors and execution helpers. Original comment text is preserved in each module's `source_comments.v` ledger, including source line references in its map.

| Rank | V module and source map | Functions / declarations | Comments | Behavior groups |
| ---: | --- | ---: | ---: | ---: |
| 620 | [`remotemock`](remotemock_translation.json) | 31 | 71 | 6 |
| 674 | [`bedrockcatalog`](bedrockcatalog_translation.json) | 12 | 28 | 3 |
| 779 | [`utilprocess`](utilprocess_translation.json) | 13 | 43 | 4 |
| 815 | [`highlightcache`](highlightcache_translation.json) | 19 | 1 | 5 |
| 818 | [`cloudllmclient`](cloudllmclient_translation.json) | 4 | 47 | 9 |
| 822 | [`predictionloadproject`](predictionloadproject_translation.json) | 5 | 13 | 5 |
| 823 | [`editorconfig`](editorconfig_translation.json) | 44 | 12 | 4 |
| 824 | [`windowsclipboard`](windowsclipboard_translation.json) | 23 | 9 | 4 |
| 826 | [`gitcore`](gitcore_translation.json) | 22 | 63 | 3 |
| 830 | [`appdatabase`](appdatabase_translation.json) | 16 | 30 | 4 |
| 832 | [`dbquery`](dbquery_translation.json) | 0 | 0 | 3 |
| 835 | [`acpruntime`](acpruntime_translation.json) | 11 | 4 | 4 |
| 836 | [`collabcontacts`](collabcontacts_translation.json) | 7 | 17 | 3 |
| 837 | [`svgpreviewview`](svgpreviewview_translation.json) | 21 | 2 | 5 |
| 839 | [`keycontextview`](keycontextview_translation.json) | 12 | 0 | 3 |
| 841 | [`mentioncrease`](mentioncrease_translation.json) | 15 | 18 | 5 |
| 876 | [`scapcapture`](scapcapture_translation.json) | 15 | 24 | 5 |
| 884 | [`assetcache`](assetcache_translation.json) | 9 | 11 | 4 |
| 886 | [`editpredictiontypes`](editpredictiontypes_translation.json) | 62 | 25 | 7 |
| 959 | [`controlcharacters`](controlcharacters_translation.json) | 3 | 64 | 3 |

## Ownership and UI2 decisions

The compiler is the unmodified upstream **V 0.5.3 c5e0272**, revision `c5e0272babe8d4f2fba14b627c2c889b7be4d6da`. It was built by `scripts/update_v.sh` with `-prod -d ownership -prealloc -parallel-cc`. The [toolchain record](top1000_gaps20_toolchain.json) includes its executable hash, ownership-document hash, and the installed UI2 revision. Neither compiler sources nor checking rules were changed.

| Rust ownership or lifetime behavior | V representation |
| --- | --- |
| Consuming builders, event extractors, task handles, and process owners | Consuming V parameters and explicit owned values; reuse is checked by imported rejection fixtures. |
| Shared resources and callback captures | Real `sync.arc.Arc`, explicit cloning, and resource-specific release functions. |
| Weak workspace, cache, grammar, and subscription relationships | Real `sync.arc.Weak` upgrades; cancellation and completion retain only the owners their operations need. |
| Scoped borrows | Borrowed parameters and named apostrophe lifetimes where returning a borrow is supported. |
| `Drop` and cancellation | Required release/cancel callbacks and explicit owned-field cleanup inside custom destructors. Tests check actual release counts and Weak expiry. |
| Borrowed aggregate results that the current compiler cannot safely enforce | Retained immutable owners or independent owned snapshots. Control-character output shares its unchanged input through Arc; OID bytes are an independent snapshot. |
| Async/sibling facilities not yet translated | Typed host contracts that consume or retain owned inputs. ACP shared cleanup uses the executor's shared-future primitive; it does not hold a mutex across a cooperative await. |

The UI translations describe UI2 state and behavior through typed host contracts. They preserve rendering data, focus/scroll ownership, subscriptions, keymap matching, mouse-event deferral, mention routing, SVG refreshes and cancellation, and pane reuse. Missing services have explicit adapter methods instead of invented successful native operations. No translated module imports Rust UI or GPUI.

Current ownership-compiler limitations affect returned aggregate loans, some method-local cleanup, generic payload destruction, and projections from owned containers. These translations use owned snapshots, Arc retention, thin method wrappers with free-function bodies, explicit releases where required, and borrowed helper functions. The combined check caught and fixed an indexed highlight-source projection that individual compilation had accepted. The SVG tests bind rendered frames in named scopes so image ownership is consumed and checked. These adaptations are documented rather than presented as compiler guarantees.

## Validation

Every selected production module compiles with:

```text
-ownership -nocache -cc gcc -cflags -pipe -gc none -no-parallel -no-skip-unused -W
```

`-no-skip-unused` checks declarations beyond those reached by a small example. The source auditor matches all production function declarations and comment tokens against the pinned Rust blobs, then verifies their V target symbols. It also fingerprints module files, local dependencies, the compiler executable and revision, mapping files, and validation scripts.

The [aggregate report](top1000_gaps20_validation.json) verifies and reuses the passing individual reports only when those exact inputs still match. It then compiles and runs the [combined public-API example](../examples/top1000_gaps20/main.v), which imports all 20 modules. Its in-memory hosts exercise ownership across module boundaries without depending on native windows, external accounts, databases, or a capture device.

Validated coverage:

- **20** production modules.
- **89** behavior groups.
- **21** accepted imported ownership programs.
- **28** rejected ownership programs with the expected move, borrow, or lifetime diagnostic.
- **132** individual recorded checks, plus combined compilation and execution.
- Resource lifecycle assertions cover task replacement, callback capture release, cache abandonment, generic payload destruction, process/clipboard guards, repo-lock and stdin ordering, weak subscriptions, and shared cleanup.

The published batch gate uses ordinary ownership builds. Additional ACP and project-loader debugging runs used AddressSanitizer with leak detection disabled; those exploratory runs are not counted as an all-module sanitizer result. The validation does not claim a leak-proof compiler or a completed native editor integration.

## Reproducing the checks

Use an unmodified production build of the recorded V revision and a Zed source checkout at the recorded Rust revision. The source root must contain the `crates/` paths from the selection manifest. A different upstream compiler revision requires fresh validation and new evidence; old receipts are not silently attributed to it.

```sh
V_COMPILER="$PWD/build/toolchain/v/v" python3 scripts/validate_top1000_gaps20.py \
  --source-root /absolute/path/to/pinned/zed \
  --output build/top1000_gaps20_full_replay.json
```

To replay one module, add `--module MODULE`. Keep replay output separate from the committed historical receipts. The collector can verify the original matching receipts and run the combined example with `python3 scripts/collect_top1000_gaps20_validation.py --source-root /absolute/path/to/pinned/zed`. Optional `--sanitizers` adds ASAN/UBSAN to the combined run; it is not required for the recorded ordinary gate.

## External adapter boundaries

The translated source algorithms are implemented. The following operations still require the surrounding native/sibling implementation that the user asked to represent with placeholders:

- UI2 focus, event subscriptions, scheduling, file icons, keymap predicate evaluation, native panes/editors, and SVG rasterization.
- AWS Bedrock control-plane requests and model-profile enumeration.
- Native subprocess/Win32 job operations, Windows clipboard handles, and Scap capture streams.
- Sqlez/database connections, background transactions, and project/git/editor integration.
- ACP native executors and transport, shared futures, and sibling prediction delegates.

Each module has a `<module>_adapters.md` document describing its precise contracts and ownership rules. Tests supply explicit in-memory hosts. A missing native adapter reports its absence; passing tests do not mean those external integrations are installed.

## Attribution and publication

These are modified V translations of Zed sources. The [license record](top1000_gaps20_licenses.json) identifies the exact pinned Cargo manifests. Apache-2.0 headers are retained for cloud LLM, GPUI clipboard/capture/assets, and utility process code; separately derived hashing code retains its own Apache provenance. Other modules retain their applicable GPL headers. License texts remain in the repository.

The requested repository URL redirects to `vededitor/ved`. Updates are published directly to `main` in incremental commits. The recreated branch preserves the concurrent upstream editor changes from `a32b5ae24aaab0b5da67211bdacbdbcdc6f04e84`; the source-selection baseline remains the earlier commit recorded above.
