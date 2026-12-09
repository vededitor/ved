# Twenty ownership translations: ranks 907–926

This parallel batch implements the twenty numbers printed before translation began:
**907, 908, 909, 910, 911, 912, 913, 914, 915, 916, 917, 918, 919, 920, 921,
922, 923, 924, 925 and 926** from `top1000.txt`.

The [selection proof](after800_batch6_selection_proof.json) checks immutable baseline
`3ff7d02109f690df7980b3936aa716ed4fcdd65d`, including 1,054 claim/reservation
metadata files and 4,239 production V files. All twenty source paths and module
directories were previously unclaimed. Basename matches for `commit.rs` and
`json.rs` refer to different source files; those exceptions are recorded explicitly.

## Source coverage

The pinned Rust revision is `1ee5d079e0c70319134f3579db345be210b808bb`.
The maps cover **230 production functions/declarations**, **563 original production
comment tokens**, and **5,542 production-section Rust lines**. The fetcher checks
Git blob identity, SHA-256, byte count and line count. The audit independently
inventories functions, comments and production sections using the ranking policy.
Inline Rust test modules and test-only functions are excluded; focused V tests
exercise the translated behavior.

Rank 917, `_accessibility.rs`, is a documentation-only source: it contributes
**zero production functions and 293 comment tokens**. Its guide is preserved and
its teaching examples are translated into executable V. The examples are not
counted as original production functions.

| Rank | Pinned source | V module | Functions | Comments |
|---:|---|---|---:|---:|
| 907 | [crates/zlog/src/sink.rs](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/zlog/src/sink.rs) | [zlogsink](../zlogsink) | 10 | 26 |
| 908 | [crates/gpui_windows/src/keyboard.rs](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/gpui_windows/src/keyboard.rs) | [windowskeyboard](../windowskeyboard) | 14 | 4 |
| 909 | [crates/zlog/src/zlog.rs](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/zlog/src/zlog.rs) | [zlogcore](../zlogcore) | 20 | 16 |
| 910 | [crates/git/src/commit.rs](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/git/src/commit.rs) | [gitcommit](../gitcommit) | 7 | 4 |
| 911 | [crates/syntax_theme/src/syntax_theme.rs](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/syntax_theme/src/syntax_theme.rs) | [syntaxtheme](../syntaxtheme) | 12 | 2 |
| 912 | [crates/file_icons/src/file_icons.rs](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/file_icons/src/file_icons.rs) | [fileicons](../fileicons) | 12 | 19 |
| 913 | [crates/repl/src/outputs/json.rs](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/repl/src/outputs/json.rs) | [repljson](../repljson) | 11 | 5 |
| 914 | [crates/agent_ui/src/mode_selector.rs](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/agent_ui/src/mode_selector.rs) | [agentmodeselector](../agentmodeselector) | 7 | 0 |
| 915 | [crates/ui/src/components/tree_view_item.rs](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/ui/src/components/tree_view_item.rs) | [uitreeviewitem](../uitreeviewitem) | 18 | 4 |
| 916 | [tooling/xtask/src/tasks/web_examples.rs](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/tooling/xtask/src/tasks/web_examples.rs) | [xtaskwebexamples](../xtaskwebexamples) | 5 | 5 |
| 917 | [crates/gpui/src/_accessibility.rs](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/gpui/src/_accessibility.rs) | [gpuiaccessibility](../gpuiaccessibility) | 0 | 293 |
| 918 | [crates/gpui_web/src/viewport.rs](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/gpui_web/src/viewport.rs) | [webviewport](../webviewport) | 10 | 47 |
| 919 | [crates/language_model/src/fake_provider.rs](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/language_model/src/fake_provider.rs) | [fakelanguagemodel](../fakelanguagemodel) | 34 | 21 |
| 920 | [crates/watch/src/watch.rs](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/watch/src/watch.rs) | [watchchannel](../watchchannel) | 11 | 42 |
| 921 | [tooling/xtask/src/tasks/workflows/bump_zed_version.rs](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/tooling/xtask/src/tasks/workflows/bump_zed_version.rs) | [xtaskbumpversion](../xtaskbumpversion) | 9 | 0 |
| 922 | [crates/language_models/src/provider/api_compatible.rs](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/language_models/src/provider/api_compatible.rs) | [apicompatibleprovider](../apicompatibleprovider) | 12 | 1 |
| 923 | [crates/ui/src/components/sticky_items.rs](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/ui/src/components/sticky_items.rs) | [uistickyitems](../uistickyitems) | 11 | 7 |
| 924 | [crates/dap_adapters/src/gdb.rs](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/dap_adapters/src/gdb.rs) | [gdbadapter](../gdbadapter) | 5 | 4 |
| 925 | [crates/project/src/lsp_command/signature_help.rs](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/project/src/lsp_command/signature_help.rs) | [lspsignaturehelp](../lspsignaturehelp) | 6 | 0 |
| 926 | [crates/settings_content/src/action.rs](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/settings_content/src/action.rs) | [settingsaction](../settingsaction) | 16 | 63 |

## Ownership and external contracts

Validation uses the unmodified, refreshed upstream **V 0.5.3 17f9799** compiler.
See the [toolchain record](after800_batch6_toolchain.md) for the full revision,
executable hash, upstream ownership-guide hash and build details. No compiler
patch or historical downgrade was used.

Owned inputs move into records, builders, tasks and channels. Borrowed accessors
use explicit references and named lifetimes where required. Shared state and
native resource lifetimes use Arc/Weak handles, explicit clones and destructors.
Negative imported programs verify actual moved-value and escaping-borrow
rejections; positive programs also execute.

Some current compiler behavior requires an ownership representation change.
Commit-diff entries retain an immutable input snapshot, while borrowed accessors
refer to stable owned fields. Logger scope views own a padded four-slot snapshot.
Watch guards and futures retain their state and receiver cursor instead of relying
on generic nested borrows that this compiler did not enforce. Receiver clones
still have independent version cursors; an atomic lease prevents overlapping
mutable receiver operations. These are safe lifetime extensions, documented as
such, rather than claims of identical Rust static borrowing rules.

Watch `scoped_channel` and `Receiver.read` provide explicit cleanup. Callers
keeping channel handles, guards, futures or wakers defer their idempotent `drop`
methods as shown in the fixtures. Wakers own an explicit typed callback context;
tests verify its final release after send, close, cancellation and registration
replacement. Private optional metadata and explicit-cloning getters avoid known
unsafe owning field projections in the current compiler. Each affected module's
adapter guide records the exact API and cleanup contract.

Missing sibling functions and native facilities use typed placeholders or adapter
interfaces. The selected files' decisions and transformations execute locally in
V. External attachment points include GPUI rendering and accessibility, Windows
keyboard APIs, browser viewport events, process and filesystem operations, Git
hosting providers, executors and credential services. Unattached operations are
identified in each contract; native desktop integration is outside this batch's
compile and behavior checks.

The web-examples port retains its build orchestration and exact HTML template
content; single-pass substitutions preserve braces in inserted example names.
The version-bump port constructs the workflow, including its original embedded
Bash, as owned data. Translating this tooling does not run or install a release
workflow.

Every module has a `docs/MODULE_translation.json` source map and a
`docs/MODULE_adapters.md` contract. Reviews added regressions for Unicode folder
names and commit-message whitespace, Windows path prefixes, remote metadata
ownership, timer scope padding, raw-diff object lifetimes and callback cleanup.

## Validation

All **20 production modules** compile with:

```text
-ownership -nocache -cc gcc -cflags -pipe -gc none -no-parallel -no-skip-unused -W
```

The frozen receipts contain **84 behavior groups**, **22 imported
positive ownership controls**, and **29 expected ownership rejections**.
Every behavior group and positive control executes normally. The **46
behavior groups in 10 resource modules** also execute under GCC
AddressSanitizer and UndefinedBehaviorSanitizer:
`zlogsink`, `zlogcore`, `gitcommit`, `fileicons`, `agentmodeselector`, `webviewport`, `fakelanguagemodel`, `watchchannel`, `uistickyitems`, `lspsignaturehelp`.

[The final report](after800_batch6_validation.json) accepts an individual receipt
only when the compiler, module file set, complete local production dependency
closure and validation inputs still match the tested hashes. It independently
checks production ranges against the pinned Rust inventory. It then freshly
compiles and executes [all 22 positive controls together](../examples/after800_batch6/main.v),
with all twenty imports, both normally and under ASAN/UBSan. All input hashes are
checked again after that run.

Sanitizer leak detection is disabled. Explicit payload/callback destruction
counters, native handle checks and Arc lifetime checks cover the selected final
release paths. Passing these checks does not establish general leak freedom or
full Rust borrow-checker equivalence.

## Reproduce

```sh
CFLAGS=-pipe bash scripts/update_v.sh
export V_COMPILER="$PWD/build/toolchain/v/v"
export TMPDIR="$PWD/build/tmp"
python3 scripts/fetch_after800_batch6_sources.py
python3 scripts/verify_after800_batch6_selection.py
python3 scripts/assemble_after800_batch6_example.py
python3 scripts/validate_after800_batch6.py --sanitizers \
  --output build/after800_batch6_revalidation.json
```

A shallow checkout may first need
`git fetch origin 3ff7d02109f690df7980b3936aa716ed4fcdd65d` for the immutable
selection proof. The updater follows upstream; each validation records the actual
compiler revision used. The command above freshly validates all modules and the
combined example, with sanitizers enabled for every module in that new run.

To recheck the committed independent receipts and freshly run the combined gate
with the exact recorded compiler and inputs, use:

```sh
python3 scripts/collect_after800_batch6.py
```

## Publication

The work is pushed incrementally to `main`. After fetching `origin/main`, the
[publication verifier](../scripts/verify_after800_batch6_publication.py) checks the
published module file sets and independently recomputes their production dependency
file sets from the immutable Git tree. It compares all tested bytes, validator
inputs and the combined example with the successful final report.

The [publication proof](after800_batch6_publication.json) identifies the tested
source commit on `main`. The proof is committed afterward to avoid a circular
self-hash. Repository URLs requested as `vlang/zed.v` resolve to `vededitor/ved`.
