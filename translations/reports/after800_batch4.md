# Twenty more ownership translations from top1000

This batch translates **20 previously unclaimed sources**: **862, 863, 864, 865,
866, 867, 868, 869, 870, 871, 872, 873, 874, 875, 877, 878, 879, 880, 881, 882**.
The complete list was printed before translation began. Rank 876 was excluded
because the baseline already declares it as a supporting source for another port.

The source revision remains
`1ee5d079e0c70319134f3579db345be210b808bb`, as recorded in `top1000.txt`. The
ranking is unchanged. The [selection proof](after800_batch4_selection_proof.json)
checks the immutable baseline `aa69ab6ba1d75d9302b4ed242261098178544a74`, including
1,012 claim documents, 4,188 production V files, reservations, supporting sources,
full source-path references and reviewed basename matches.

## Source coverage

The maps account for **313 production functions/declarations, 329 production
comment tokens, and 6,232 production-section Rust lines**. The established ranking
policy excludes inline Rust test modules from translation; focused V behavior
suites cover the translated code. Every mapped function names an existing V
implementation, and every production comment is retained in production V source
or a compiled comment ledger.

| Rank | Pinned Rust source | V module | Functions | Comments | Behavior groups |
|---:|---|---|---:|---:|---:|
| 862 | [crates/ui/src/components/collab/update_button.rs](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/ui/src/components/collab/update_button.rs) | [uiupdatebutton](../uiupdatebutton) | 23 | 9 | 3 |
| 863 | [tooling/xtask/src/tasks/workflows/vars.rs](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/tooling/xtask/src/tasks/workflows/vars.rs) | [workflowvars](../workflowvars) | 30 | 3 | 2 |
| 864 | [crates/ui/src/components/label/label_like.rs](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/ui/src/components/label/label_like.rs) | [uilabellike](../uilabellike) | 36 | 40 | 3 |
| 865 | [crates/git_hosting_providers/src/providers/azure.rs](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/git_hosting_providers/src/providers/azure.rs) | [azureprovider](../azureprovider) | 13 | 5 | 3 |
| 866 | [crates/gpui_windows/src/direct_manipulation.rs](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/gpui_windows/src/direct_manipulation.rs) | [windowsmanipulation](../windowsmanipulation) | 13 | 11 | 3 |
| 867 | [crates/extension_suggest/src/extension_suggest.rs](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/extension_suggest/src/extension_suggest.rs) | [extensionsuggest](../extensionsuggest) | 3 | 3 | 3 |
| 868 | [crates/gpui_linux/src/linux/dispatcher.rs](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/gpui_linux/src/linux/dispatcher.rs) | [linuxdispatcher](../linuxdispatcher) | 16 | 17 | 3 |
| 869 | [crates/theme/src/registry.rs](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/theme/src/registry.rs) | [themeregistrycore](../themeregistrycore) | 23 | 42 | 5 |
| 870 | [crates/opencode/src/completion.rs](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/opencode/src/completion.rs) | [opencodecompletion](../opencodecompletion) | 2 | 13 | 4 |
| 871 | [crates/zed/src/zed/migrate.rs](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/zed/src/zed/migrate.rs) | [zedmigrate](../zedmigrate) | 12 | 0 | 6 |
| 872 | [crates/gpui/examples/window.rs](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/gpui/examples/window.rs) | [windowexample](../windowexample) | 6 | 1 | 3 |
| 873 | [crates/audio/src/audio_pipeline.rs](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/audio/src/audio_pipeline.rs) | [audiopipeline](../audiopipeline) | 15 | 11 | 5 |
| 874 | [crates/onboarding/src/theme_preview.rs](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/onboarding/src/theme_preview.rs) | [onboardingthemepreview](../onboardingthemepreview) | 17 | 2 | 3 |
| 875 | [crates/prompt_store/src/prompt_store.rs](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/prompt_store/src/prompt_store.rs) | [promptstorecore](../promptstorecore) | 21 | 12 | 10 |
| 877 | [crates/git_hosting_providers/src/providers/gitea.rs](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/git_hosting_providers/src/providers/gitea.rs) | [giteaprovider](../giteaprovider) | 13 | 3 | 4 |
| 878 | [crates/ui/src/utils/format_distance.rs](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/ui/src/utils/format_distance.rs) | [uidistance](../uidistance) | 10 | 21 | 4 |
| 879 | [crates/notifications/src/notification_store.rs](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/notifications/src/notification_store.rs) | [notificationstore](../notificationstore) | 19 | 1 | 5 |
| 880 | [crates/sandbox_linux/src/helper.rs](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/sandbox_linux/src/helper.rs) | [sandboxhelper](../sandboxhelper) | 11 | 61 | 4 |
| 881 | [crates/http_proxy/src/proxy/upstream.rs](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/http_proxy/src/proxy/upstream.rs) | [proxyupstream](../proxyupstream) | 9 | 72 | 4 |
| 882 | [crates/snippets_ui/src/snippets_ui.rs](https://github.com/zed-industries/zed/blob/1ee5d079e0c70319134f3579db345be210b808bb/crates/snippets_ui/src/snippets_ui.rs) | [snippetsui](../snippetsui) | 21 | 2 | 4 |

## Ownership and service boundaries

Owned strings, arrays, request records, builders and jobs use V ownership mode.
Read-only operations borrow their inputs; returned borrows use explicit named
lifetimes where appropriate. Shared Rust owners use `sync.arc` Arc/Weak handles.
Cloning either creates independent data or another shared owner according to the
source's operation. Consuming jobs, callback payloads and native resource leases
have explicit release paths and regression checks.

Some current V ownership patterns require storage adaptations. Private owning
arrays with destructive `pop()` avoid duplicated partial-field cleanup; ordinary
consuming helper functions ensure completed jobs release their owners. Custom
Drop implementations explicitly destroy their children. Unsafe borrowed config
escapes accepted by the current compiler are replaced by owned snapshots. These
choices are documented per module; the upstream compiler was not patched or
downgraded.

Missing services have typed attachment contracts and explicit placeholders:
GPUI rendering/scheduling, Windows COM, Linux dispatch/syscalls, audio backends,
LMDB/serialization, HTTP provider conversion and streaming. The selected files'
decisions, transformations and state transitions are implemented. The tests use
deterministic adapters, and the combined program exercises all twenty imports.
Full native desktop-service attachment remains separate integration work.

Each module's `docs/MODULE_adapters.md` explains its exact external boundary and
any representation changes. The corresponding `docs/MODULE_translation.json`
contains the complete function/comment map and pinned source identity.

## Validation

The authoritative final results are in
[after800_batch4_validation.json](after800_batch4_validation.json). The receipt
records compiler and source hashes, the complete local module dependency closure,
behavior counts, ownership diagnostics, sanitizer runs and the combined program.
The validator rejects source or dependency changes during the run.

The frozen suites contain **81 behavior groups**, **20 imported positive ownership
controls** and **22 expected ownership rejections**. Production builds compile
all declarations with `-ownership -gc none -no-skip-unused -W`. Behavior suites
run normally and under GCC AddressSanitizer/UBSan. The combined twenty-module
program runs in both configurations.

Sanitizer leak detection is disabled. Targeted final-release counters, Arc/Weak
expiry, allocation identity, cancellation and callback reentry checks cover the
resource lifetimes relevant to these ports; the validation does not establish a
general absence of leaks or full Rust borrow-checker equivalence.

Validation used unmodified **V 0.5.3 cd4d5e1**, source revision
`cd4d5e103842111e1f0c6f21e4f653c71c4e7b2d`. See the
[toolchain record](after800_batch4_toolchain.md). Earlier seven-, six- and
two-module receipts record the incremental publication gates. The final aggregate
receipt supersedes their source snapshots after independent review corrections.

Independent review corrected path component semantics, selective malformed-row
handling and legacy database-key identity, composed color alpha, native callback
reentry, consuming task cleanup and a temporary Arc owner. Each correction has a
focused behavior or resource-release regression.

## Reproduce

Use the latest unmodified upstream compiler, as required by `AGENTS.md`:

```sh
bash scripts/update_v.sh
export V_COMPILER="$PWD/build/toolchain/v/v"
export TMPDIR="$PWD/build/tmp"
python3 scripts/fetch_after800_batch4_sources.py
python3 scripts/verify_after800_batch4_selection.py
python3 scripts/assemble_after800_batch4_example.py
python3 scripts/validate_after800_batch4.py --sanitizers \
  --output build/after800_batch4_revalidation.json
```

The selection verifier needs the recorded baseline Git object. A shallow checkout
can fetch it with `git fetch origin aa69ab6ba1d75d9302b4ed242261098178544a74`.
The source fetcher verifies each selected Rust file's Git blob, SHA-256, byte
count and line count. The compiler updater follows upstream; a future revision
may produce different results, so its actual version is recorded on each run.

The [combined program](../examples/after800_batch4/main.v) is generated from the
twenty imported positive controls without removing their assertions. It can also
be built directly:

```sh
"$V_COMPILER" -ownership -gc none -no-skip-unused -W \
  -o build/after800_batch4_demo examples/after800_batch4/main.v
./build/after800_batch4_demo
```

## Publication

Work was published incrementally to `main`, beginning with the selection
reservation and then seven, six and two completed modules. The remaining five
modules, review corrections, reproducible scripts, combined program and final
validation receipt are included in the final batch publication. The
[publication record](after800_batch4_publication.json) identifies the source
commit and verifies the published files against the tested bytes.
