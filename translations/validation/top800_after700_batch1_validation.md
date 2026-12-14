# Twenty ownership translations after rank 700

This batch translates **20 previously untranslated Rust sources**, selected strictly from ranks **701–800** of `top800.txt`. It covers **405 production functions**, **322 production comment tokens**, and **9,380 production-section Rust lines** from Zed revision `1ee5d079e0c70319134f3579db345be210b808bb`.

The [immutable selection proof](top800_after700_batch1_selection_proof.json) checks source identities, primary maps, completion claims, reservations and module directories at baseline `c10f721809a19e2c26f7684eef43b1924a592202`. All twenty were absent there. Ranks 729 and 731 were excluded when another session reserved them; ranks 704 and 720 fill those slots. The first 700 entries are excluded from this batch's selection.

## Sources and validation

| Rank | V module | Production functions | Source comments | Behavior groups | Rejected ownership fixtures |
|---:|---|---:|---:|---:|---:|
| 701 | [`kerneloptions`](../kerneloptions/) | 17 | 6 | 5 | 1 |
| 702 | [`iconbutton`](../iconbutton/) | 37 | 14 | 6 | 2 |
| 704 | [`exampleeditor`](../exampleeditor/) | 37 | 20 | 9 | 2 |
| 707 | [`xtaskgpui`](../xtaskgpui/) | 14 | 9 | 4 | 1 |
| 710 | [`aionboarding`](../aionboarding/) | 22 | 0 | 5 | 1 |
| 713 | [`mercuryprediction`](../mercuryprediction/) | 13 | 0 | 6 | 1 |
| 716 | [`autoupdatehelper`](../autoupdatehelper/) | 10 | 25 | 5 | 2 |
| 719 | [`themesettings`](../themesettings/) | 20 | 24 | 11 | 2 |
| 720 | [`terminaltooleval`](../terminaltooleval/) | 12 | 16 | 6 | 1 |
| 722 | [`projecttaskstore`](../projecttaskstore/) | 14 | 3 | 4 | 2 |
| 723 | [`datatableexample`](../datatableexample/) | 17 | 3 | 7 | 1 |
| 725 | [`extensionbump`](../extensionbump/) | 16 | 4 | 2 | 1 |
| 728 | [`creasemap`](../creasemap/) | 22 | 3 | 4 | 2 |
| 733 | [`pickerwindowcontrols`](../pickerwindowcontrols/) | 45 | 68 | 4 | 1 |
| 739 | [`terminalinlineassistant`](../terminalinlineassistant/) | 12 | 1 | 5 | 1 |
| 747 | [`contextlistener`](../contextlistener/) | 11 | 0 | 6 | 1 |
| 751 | [`httpproxy`](../httpproxy/) | 16 | 77 | 6 | 1 |
| 766 | [`acpsubmission`](../acpsubmission/) | 42 | 20 | 10 | 3 |
| 770 | [`nativekernel`](../nativekernel/) | 18 | 8 | 4 | 1 |
| 782 | [`helloweb`](../helloweb/) | 10 | 21 | 5 | 1 |
| **Total** | **20 modules** | **405** | **322** | **114** | **28** |

Each module also has one successful ownership control: **20 positive controls** in total. Per-module receipts record the pinned Rust source hash, all mapped functions and comments, exact tested V files, dependencies, compiler identity, commands, diagnostics and sanitizer outcomes. The [completed selection](top800_after700_batch1_selection.json) links every receipt.

The [collective receipt](top800_after700_batch1_validation.json) verifies those frozen module receipts and freshly compiles/runs the [twenty-module consumer](../examples/top800_after700_batch1/main.v). Its execution model distinguishes the completed module runs from the fresh combined run. The [publication verifier](../scripts/verify_top800_after700_batch1_publication.py) checks complete module/dependency file sets and SHA-256 fingerprints against an immutable Git tree; the [publication proof](top800_after700_batch1_publication.json) records the resulting source commit.

## Compiler and ownership

Validation uses unmodified upstream **V 0.5.3 6e6cd11**, revision `6e6cd114a0c0e26da3b296a75299bcf7b47a3fef`, through its direct `v3_ownership` executable. All module receipts use that same executable and revision. No compiler patch, old lifetime syntax, or ownership-disabled fallback is used.

Production builds use `-ownership -nocache -b c -cc gcc -gc none -no-parallel -W -no-skip-unused`. Every production declaration is compiled, including functions that the combined example does not call. Behavior suites and positive ownership controls also pass AddressSanitizer and UndefinedBehaviorSanitizer. Leak detection is disabled; these results do not establish global leak freedom.

Rust shared owners become actual `sync.arc.Arc` and `Weak` handles. Clones retain the same allocation. Move-only tasks, requests, callbacks and one-shot senders transfer ownership. Borrowed accessors use explicit apostrophe lifetimes. Shared credentials, text, queues and native services remain shared mutable state where the source requires it; snapshots are used where the source takes independent values.

Targeted lifetime tests caught and corrected concrete defects: copying an optional crease callback owner; retained runtime owners after cancellation; custom destructors requiring explicit field release; optional task snapshots retained after a return; and ACP mutable-option extraction that discarded receipt evidence. Regression tests check actual Arc counts, Weak expiration, timer/subscription cleanup, consumed one-shot sends, dropped task inputs, direct borrowed storage, unmatched receipt preservation and the disconnect/acceptance race.

The theme provider is stateless, so its accessors are V module functions. `ui_font['a](cx &'a App) &'a Font` and `buffer_font` retain the real application borrow. The negative fixture rejects a font escaping its application, rather than relying on an unrelated provider object's lifetime.

## Integration boundaries and limits

All source-local production functions and comments are represented. Missing native or sibling services have typed interfaces or explicit unavailable-adapter errors. GPUI windows, platform focus/input, native shaping, browser workers, HTTP/model providers, OS sockets/processes, ZeroMQ, transport/executor services and workflow sibling bindings require their host integrations. Each module's adjacent documentation identifies those boundaries; these builds do not establish complete native editor integration.

Three specific limits remain visible:

- `projecttaskstore` retains a compile-only probe for a generic borrowed aggregate that this unmodified V compiler accepts even though it escapes a local. It is stored under `compiler_limitations`, is not counted as a rejecting fixture, and is documented in [the module notes](projecttaskstore.md). The real API projected-borrow escape and consumed-location fixtures do reject.
- `exampleeditor` uses the compiler's Unicode 13.0.0 grapheme tables. Its cursor and UTF conversion algorithms are translated and tested, but segmentation parity for newer Unicode rules is not established. See [the editor notes](exampleeditor.md).
- `xtaskgpui` implements normal Cargo TOML edits while preserving comments. Dotted/inline layouts requiring the missing `toml_edit` adapter return a specific error. Workflow runner/action revision bindings also remain explicit sibling placeholders rather than invented versions.

## Reproduction

Refresh/build the managed compiler according to `AGENTS.md`. When the upstream launcher has not yet produced the ownership executable, build it with the unchanged compiler:

```sh
TMPDIR="$PWD/build/tmp" V_SKIP_VVMRC=1 build/toolchain/v/v -d ownership -gc none -prealloc -o build/toolchain/v/v3_ownership build/toolchain/v/cmd/v
```

With the pinned Rust sources materialized under `build/upstream`, run the full gates, or pass repeated `--module` arguments for a focused selection:

```sh
TMPDIR="$PWD/build/tmp" V_SKIP_VVMRC=1 V_COMPILER="$PWD/build/toolchain/v/v3_ownership" python3 scripts/validate_top800_after700_batch1.py build/upstream --sanitizers --output build/top800_after700_batch1_fresh.json
```

To verify frozen receipts and freshly execute the combined consumer:

```sh
V_COMPILER="$PWD/build/toolchain/v/v3_ownership" python3 scripts/finalize_top800_after700_batch1.py build/upstream
```

To verify publication identity at a chosen fetched commit:

```sh
python3 scripts/verify_top800_after700_batch1_publication.py --revision origin/main --output build/top800_after700_batch1_publication_check.json
```

Refreshing to a different upstream compiler requires fresh module receipts before collective finalization; historical receipts are not compiler pins. Ports and corrections were pushed incrementally to `main` using expected-head checks, preserving concurrent commits.
