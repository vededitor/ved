# Ten ownership translations after rank 150

All ten modules below are published on `main`. The final code and combined native check were validated at [`a25adea`](https://github.com/vlang/zed.v/commit/a25adea5b346707a125f22a0ecd369e07189f504). The pinned Rust revision is `1ee5d079e0c70319134f3579db345be210b808bb`.

The source audit covers **209 production functions and 742 production comment lines**. Inline Rust test modules are excluded according to `top 200.txt`; the translations include **67 focused V behavior groups**.

| Rank | Rust source | V module and adapter guide | Functions | Comment lines | Behavior groups |
| ---: | --- | --- | ---: | ---: | ---: |
| 156 | `crates/gpui/src/profiler/hang.rs` | [`hangdetector`](hangdetector_adapters.md) | 14 | 178 | 6 |
| 159 | `crates/editor/src/bracket_colorization.rs` | [`bracketcolorization`](bracketcolorization_adapters.md) | 11 | 3 | 4 |
| 167 | `crates/copilot_chat/src/model.rs` | [`copilotmodel`](copilotmodel_adapters.md) | 15 | 14 | 8 |
| 177 | `crates/markdown/src/mermaid.rs` | [`mermaid`](mermaid_adapters.md) | 26 | 72 | 5 |
| 184 | `crates/language_model_core/src/chat_completion.rs` | [`chatcompletion`](chatcompletion_adapters.md) | 17 | 99 | 14 |
| 186 | `crates/language_tools/src/lsp_button.rs` | [`lspbutton`](lspbutton_adapters.md) | 24 | 7 | 6 |
| 190 | `crates/git_ui_core/src/worktree_service.rs` | [`worktreeservice`](worktreeservice_adapters.md) | 31 | 99 | 9 |
| 197 | `crates/project/src/project_settings.rs` | [`projectsettings`](projectsettings_adapters.md) | 39 | 212 | 7 |
| 198 | `crates/which_key/src/pending_keystrokes_indicator.rs` | [`pendingkeystrokes`](pendingkeystrokes_adapters.md) | 14 | 8 | 2 |
| 200 | `crates/edit_prediction_cli/src/format_prompt.rs` | [`promptformat`](promptformat_adapters.md) | 18 | 50 | 6 |

Each adapter guide links to the implementation contract. The sibling `<module>_translation.json` files map every production function and source comment. The [validation record](top200_after150_validation.json) also records tests, compiler revisions, source identities and SHA-256 hashes for the published V files.

## Validation results

The final production and behavior gates use **unmodified V 0.5.2**, source `23a9611d80cba890032708cc9743e115eca3b13e`. Every module passes a native shared-library build with every production declaration enabled:

```text
-ownership -nocache -W -gc none -enable-globals -cc gcc
-no-parallel -no-skip-unused -shared
```

All **67 behavior groups pass**. The [combined example](../examples/top200_after150/main.v) imports all ten modules, compiles every imported production body into one native executable and prints `Combined ownership integration passed.` It exercises dependency-free behavior from every module.

AddressSanitizer passes **61 behavior groups across eight modules**. UndefinedBehaviorSanitizer also passes the 27 groups in hang detection, chat completion and project settings. The sanitizer compiler is recorded per module: Mermaid, the LSP button, worktree service and project settings use the final compiler; hang detection, Copilot, chat completion and prompt formatting were sanitized on the earlier unmodified `94e0969` compiler. Bracket colorization and pending keystrokes have normal ownership builds/runtime tests and exact retained-owner checks. Leak detection is disabled in sanitizer runs; these results do not claim global leak freedom.

Three negative compile checks require the ownership compiler to reject using a consumed JSON value, using a consumed bracket result and returning a borrowed payload after its Arc owner dies. The checker verifies the intended ownership diagnostics and rejects unrelated compiler failures.

The source audit verifies the exact ranking, revision, Git blob, function mappings, V target symbols and complete comment maps. It runs against the published manifests and code.

## Ownership and integration

Owned strings, collections, requests, results and queued jobs move by value. Read-only access uses borrowed references; escaping views carry explicit apostrophe lifetimes. Retained shared data uses real `sync.arc.Arc` and `Weak` owners. Tasks, subscriptions, cancellation signals and native resources have explicit destruction contracts. Snapshot clones preserve independent data or intentionally retain shared owners.

The LSP, Mermaid and worktree state cells keep ordinary owned payloads behind private lifetime-bound mutex guards. This is necessary because current V skips recursive destruction of payloads placed in `shared` fields. Enabled before/after regressions verify that nested Arc counts return to their original values; the LSP suite also verifies all twelve fixture entity owners and exactly one native System release. Guards end with `drop_owned` before returns or external callbacks because current V can omit lexical block cleanup. Guard and mutex destructors are idempotent.

The combined build exposed an additional code-generation ambiguity for unqualified LSP Resource generic arguments. The module consistently spells those arguments as `arc.Arc[lspbutton.Resource]` and `arc.Weak[lspbutton.Resource]`. The public type identity and API are unchanged. No compiler source patch or downgrade is used. Fresh compilation with `-nocache` avoids malformed cached generic Arc headers; the build script prepares the ownership compiler once.

Behavioral regressions cover large JSON integer preservation, float/exponent index and timeout rejection, ambiguous streamed tool calls, reasoning accumulation, rollback and cancellation, component-equivalent worktree paths, active-tab ordering, cache lifetimes and reentrant menu actions. Native GPUI, OS/process, filesystem, provider and missing sibling operations are typed host adapters. Their contracts are documented per module; the focused tests provide deterministic implementations of those external services.

## Reproduce

From the repository root:

```sh
bash scripts/build_top200_after150.sh
python3 scripts/audit_top200_after150.py /path/to/pinned/zed
```

The build script refreshes upstream V when `V_COMPILER` is unset, builds the ownership-enabled compiler once, then runs all production builds, focused suites, the combined executable and ownership rejection checks. It accepts module names for a focused run. A previously refreshed ownership-enabled compiler can be reused:

```sh
V_COMPILER=/absolute/path/to/v_ownership \
  bash scripts/build_top200_after150.sh lspbutton worktreeservice
```

The recorded revisions describe these validation runs; they are not compiler pins for future work.

## Concurrent work and publication

This batch skips ranks 1–150. Concurrent translations for ranks 161, 173, 174, 178, 192 and 193 were retained, and those overlapping selections were replaced. Rank 200 was first published here as `promptformat`; a later concurrent `formatprompt` translation is also retained. The [repository coverage snapshot](top200_after150_coverage.json) counts that Rust source once and records 141 unique ranked sources at the reviewed commit. Validation in this report is limited to the ten modules above.

Commits were pushed incrementally to `main`, preserving concurrent commits with expected-head checks:

- [`95ec531`](https://github.com/vlang/zed.v/commit/95ec531b79b7642d2348c4dca4eba47215fcf922) — Rank 159 bracket colorization.
- [`8f934b9`](https://github.com/vlang/zed.v/commit/8f934b94bdf24808a0e84e44be821bbfa8f6a32d) — Ranks 184 and 198 chat completion and pending keystrokes.
- [`b82be55`](https://github.com/vlang/zed.v/commit/b82be552afbddec838a4b9efa0ac5a3a67a94c9e) — Rank 200 prompt formatting.
- [`67be48e`](https://github.com/vlang/zed.v/commit/67be48e3b34ed7ebf2dca7e5608d3d9b9f817e5c) — Ranks 156 and 177 hang detection and Mermaid.
- [`f830033`](https://github.com/vlang/zed.v/commit/f830033321023dd8dd4247c8743593815d832ced) — Ranks 167 and 197 Copilot model and project settings.
- [`a88c406`](https://github.com/vlang/zed.v/commit/a88c406dbeceb874be9c85d4411c1576c6ecb31c) — Exact JSON numbers and strict context-server decoding.
- [`aec5b93`](https://github.com/vlang/zed.v/commit/aec5b93f658479f09748f4e2c57eb4af0a39c63e) — Rank 190 worktree service.
- [`2d9ca1f`](https://github.com/vlang/zed.v/commit/2d9ca1f82100783d808bf6f8247871e95720a718) — Nested Mermaid and worktree owner release.
- [`056fe53`](https://github.com/vlang/zed.v/commit/056fe5342f1d997b0dcefad832772f43755a3118) — Strict HTTP context-server headers and timeout tokens.
- [`54e3d9a`](https://github.com/vlang/zed.v/commit/54e3d9ac49d96efab01669e64dddda8dd69e79e8) — Rank 186 language-server button.
- [`a25adea`](https://github.com/vlang/zed.v/commit/a25adea5b346707a125f22a0ecd369e07189f504) — Qualified LSP owner types for combined native compilation.
