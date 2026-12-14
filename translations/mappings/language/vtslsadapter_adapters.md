# VTSLS ownership translation

All production methods are implemented: binary arguments, Yarn-vs-node_modules TSDK selection, rejection of TypeScript installations without tsserver.js, exact two-pass diagnostic rewriting, installation/version/cache paths, completion-kind highlighting, complete workspace defaults and recursive JSON overrides, language IDs and update-import preference handling.

The adapter retains real Arc owners for Node runtime and filesystem services. Deferred `InstallTask`, `VersionCheckTask`, `ConfigurationTask` and `SettingsUpdate` values own their captures and consume themselves when run. Dropping an unrun task releases its captures. Returned binary paths, argument vectors and environments are independent owning values; getters borrow adapter state.

Node runtime operations are typed callbacks that report an unavailable adapter by default. Filesystem discovery uses the native OS implementation by default. Delegate inputs contain the worktree path, resolved shell environment, installed executable and resolved settings supplied by the sibling delegate. `Version` carries the semver text already validated by the Node runtime. `CodeLabel` records the arguments to the sibling filtered-label constructor, including filter text and highlight range.

Native asynchronous scheduling is a host boundary: the event loop schedules each owned task's `run()`. The settings host atomically reads and updates `project.lsp["vtsls"].settings`; `SettingsUpdate.merge_settings`/`run` preserve the deep merge behavior. Missing settings persistence returns an explicit error. Cached-binary absence and runtime-path errors return `none`, as in the source; external logging is a host concern.

The `Highlight` boundary record explicitly implements `Owned, IClone`. It represents `(Range<usize>, HighlightId)`; Rust ranges can be cloned but are not Copy, even when both endpoints are scalar. Moving a highlight therefore invalidates the prior value, and independent copies require `.clone()`.

Focused coverage: seven behavior groups, two ownership rejection fixtures (task and highlight moves), and one positive imported control including an explicit highlight clone. Validation uses unmodified V `f9a823fc87d0aaeb822ae0cb6bbb0303c3b9b770` with `-ownership -nocache -b c -cc gcc -gc none -no-parallel -W -no-skip-unused`.
