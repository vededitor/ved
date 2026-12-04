# Project settings and settings observer translation

Source: `crates/project/src/project_settings.rs`, rank 197, commit `1ee5d079e0c70319134f3579db345be210b808bb`. The complete production file is covered. All 39 source functions and all source comments are listed in `projectsettings_translation.json`; comments also remain in the V `source_comments.v` ledger.

## Configuration behavior

The implementation retains Node defaults, global LSP defaults and zero-timeout behavior, all context-server variants and OAuth data, diagnostic severity conversions and inclusive range filtering, Git date-format selection/fallback, inline-blame delay, branch-picker defaults, settings-content conversion and the 15-second minimum auto-fetch interval. A `Duration` value explicitly separates seconds and nanoseconds. It supports the full Rust duration range instead of silently interpreting a scalar in the wrong unit. Context-server JSON parsing and serialization retain the source discriminator, enabled/remote defaults, optional HTTP headers and OAuth fields. Required settings content still fails explicitly when defaults have not been supplied.

Types imported from other Rust modules are represented by typed boundary values. LSP settings and semantic-token rules retain their JSON text; external Git/direnv enum values retain their serialized names. Nested content structures are the normalized, default-merged values supplied by the external SettingsStore. Custom strftime parsing and formatting use `DateHost`, preserving the source-local locale/ISO/custom dispatch and invalid-format fallback without silently substituting another strftime dialect.

Extension settings retain validated raw JSON, preserving integer precision, floating-point tokens and arbitrary keys without conversion through `f64`. The parser requires the HTTP URL and OAuth client ID, distinguishes missing defaults from invalid null/boolean values, and accepts JSON null as an extension settings payload.

## Observer behavior

The observer installs local/remote subscriptions, retains owned handles, replays pending settings when a worktree becomes trusted, handles external editorconfig events, deduplicates raw user-setting updates, sends initial sharing snapshots, unshares, dispatches inbound messages, discovers changed local configuration paths, invokes VSCode task/debug conversion adapters, and applies settings/tasks/debug updates with the original event/error distinctions. Trust is checked lazily once per update batch; editorconfig is exempt, collaboration updates are already trusted, and untrusted non-editorconfig contents remain queued. Only editorconfig accepts outside-worktree paths. Downstream forwarding follows local application even when a typed application error is emitted, matching the source.

Global task/debug watchers process their initial content and subsequent events through the same callback. Local filesystem reads preserve source ordering; executor and stream scheduling remain native integration work. `Host` isolates APIs in SettingsStore, TaskStore, WorktreeStore, TrustedWorktrees, GPUI, filesystem, paths/protobuf validation and VSCode conversions. `MissingHost` fails explicitly for missing operations. Watch registration hands the host a weak observer identity; it must dispatch only while that identity can be upgraded and its cancellation signal is false.

The small additional callback methods are translations of the closures inside Rust constructors and watchers. Configuration equality for outgoing user settings uses canonical JSON key ordering so harmless object-key reordering does not trigger a new message. Pending updates replace earlier entries for the same worktree/directory/kind and replay in directory order.

## Ownership and validation

Borrowed settings, paths and update records use `&`; mutation uses `mut`. Owned contents and outbound messages transfer by value, and copies use explicit `IClone`/`.clone()`. Entity, filesystem, client and compiled-format ownership uses `sync.arc.Arc`; watchers capture `arc.Weak`. `WatchHandle implements Drop` sets the cancellation signal and releases the atomic owner when its subscription lifetime ends. The native host retains another signal owner while it manages its subscription.

Initial validation used unmodified upstream V 0.5.2, source `94e0969dbedad6922644123ceaf18ee55919e719`, with `-ownership`. Detailed final results are in the translation JSON. Behavioral checks cover trust deferral and replay, editorconfig exemption, collaboration trust, invalid outside-worktree settings, path classification and removal, sharing snapshots, user-settings deduplication, context-server JSON, diagnostic severity filters, configuration defaults and auto-fetch interval clamping.

The final HTTP wire checks use raw fields followed by strict value decoding. Explicit null headers are rejected; missing headers default to an empty map. Timeout accepts only unsigned integer tokens or null/missing values, preserving `u64::MAX` exactly and rejecting float/exponent/quoted tokens. The final formatted production build and all seven behavior groups pass on unmodified V `23a9611d80cba890032708cc9743e115eca3b13e`; the same seven groups pass AddressSanitizer and UndefinedBehaviorSanitizer with leak detection disabled.
