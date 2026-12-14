# Sandbox settings page

This module translates rank **624**, `crates/settings_ui/src/pages/sandbox_settings.rs`, at Zed revision `1ee5d079e0c70319134f3579db345be210b808bb`. The pinned source has 552 lines, 21 production functions and 26 comment tokens. The source map is [sandboxsettings_translation.json](sandboxsettings_translation.json).

## Translated behavior

The page tree retains the source's ordering, nested containers, IDs, spacing, labels, descriptions, colors, borders, tooltips, action slots, scroll handle, tab indices, input clear/confirm behavior and captured callbacks. Its enable switch and documentation link remain visible when the sandbox is disabled; the validation banner and Network, File System and Escalation Prompts sections are conditional on the compiled **global** sandbox flag. Raw user settings supply row values, while compiled global settings supply switch states.

Host rows retain separate copies for editing and deletion. Confirmations handle absent input, whitespace, unchanged values, canonicalization results, error banners and notifications in the same order as Rust. Parser failures map to the four original user messages. Existing canonical hosts cause an update to leave the old row intact; updates replace only the first matching old host, while removals remove all matches.

Path rows preserve the requested OS path, including the raw spelling of dot and parent components. Resolved canonical grants never replace the row key. Only newly added or edited paths are normalized. Existing `utilpaths` code supplies Rust-compatible component comparisons, lexical normalization and lossy OS-string presentation, including Unix byte paths and Windows path styles. Subtree insertion retains existing ancestors, removes covered descendants and writes a grant without a resolved canonical. Optional absent path lists remain absent on edit/removal. Normalization failures enqueue no settings update. As in the source, this page does not add an absolute-path check beyond the existing normalization call; the description recommends absolute paths, and enforcement remains the settings/runtime layer's responsibility.

## Ownership and callback lifetime

`Element` owns its descendants and action slots. `Action` owns its captured host strings or path buffers. Renderers consume elements, while repeated event dispatch borrows actions. Moving a rendered row into a list makes that original row unavailable under `v -ownership`.

`PermissionsUpdate` is an owning, one-shot operation corresponding to the source's queued `FnOnce` settings-file closure. Setters enqueue it by value. Its `apply()` receiver consumes the operation and exclusively borrows the current user projection. The operation initializes omitted agent/permissions containers and modifies the latest list contents at execution time. Read operations borrow `Context`; raw-list snapshots clone their values as Rust does.

The native `WeakEntity<SettingsWindow>` seam is represented by a generation token. It never holds a pointer to a stack context. The adapter must dispatch against the correct context and advance its generation when replacing the entity. Host confirmations validate before attempting the weak update; an expired entity logs an error and prevents a host edit. Path confirmations enqueue their settings update before trying to notify the weak window. This ordering, including notifications following rejected normalization, is preserved.

## Integration boundaries

The module's `Adapters` record has explicitly failing defaults for `HostPattern::parse`, sandbox documentation URL lookup, `App::open_url`, user-settings persistence and native rendering. The source-local decisions and data flow are implemented; these defaults do not fabricate a successful filesystem write or UI render. A connected host supplies parser outcomes without translating domain validation into a weaker ad hoc check.

`UserSettings` is the relevant user-settings projection, with presence bits for omitted containers/lists and optional booleans. Native persistence must merge it into the actual JSON content and preserve unrelated keys. `flush_one()` is a provided deterministic executor: it applies one queued operation to a cloned current projection, invokes persistence and installs the new raw snapshot only after successful persistence. The compiled global snapshot remains supplied by the real SettingsStore/default-compilation layer. Native applications may instead consume queued operations and apply them inside their actual SettingsStore update callback.

The renderer consumes the complete ordered `Element` tree. It must map styles, children, action slots and events to their native GPUI equivalents. Input clear/confirm behavior is part of each control's style contract. No native window, browser, filesystem or sandbox operation is performed by the standalone port.

## Validation

`behavior_test.v` covers raw requested paths, option-presence rules, inverse enable flags, queued-update ordering, host deduplication and replacement, subtree component boundaries, normalization failures, canonicalization messages, enabled/disabled rendering, row captures, weak entity expiry, path-edit ordering, invalid OS-string display and explicit adapter failures. The checked-in ownership fixtures exercise actual public APIs: a consumed settings operation and a moved row must be rejected; the positive fixture transfers those values once and retains legal read borrows.

Run the batch validation harness with the current unmodified upstream compiler, following `AGENTS.md`. The batch receipt records the actual compiler revision and executed checks; source/comment coverage alone is not proof of native rendering or settings-file integration.
