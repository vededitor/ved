module settingsfacade

// Source comments: crates/settings/src/settings.rs @ 1ee5d079e0c70319134f3579db345be210b808bb
// L134: Dev builds read the checkout's files at runtime instead of embedding them;
// L135: see the `assets` crate for the rationale.
// L177: Specific keybinding overrides. Loaded after the base keymap so they win over
// L178: conflicting base-keymap (and default `Editor`) bindings for the same chords,
// L179: while still allowing user keymaps (loaded last) to override them. Shared
// L180: across features - prefer adding a context block here over creating another
// L181: override keymap file.
