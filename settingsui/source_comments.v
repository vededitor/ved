// SPDX-License-Identifier: GPL-3.0-or-later
module settingsui

// Exact production comments retained with their original source positions.

// settings_ui.rs:81
// /// Minimizes the settings UI window.

// settings_ui.rs:83
// /// Toggles focus between the navbar and the main content.

// settings_ui.rs:85
// /// Expands the navigation entry.

// settings_ui.rs:87
// /// Collapses the navigation entry.

// settings_ui.rs:89
// /// Focuses the next file in the file list.

// settings_ui.rs:91
// /// Focuses the previous file in the file list.

// settings_ui.rs:93
// /// Opens an editor for the current file

// settings_ui.rs:95
// /// Focuses the previous root navigation entry.

// settings_ui.rs:97
// /// Focuses the next root navigation entry.

// settings_ui.rs:99
// /// Focuses the first navigation entry.

// settings_ui.rs:101
// /// Focuses the last navigation entry.

// settings_ui.rs:103
// /// Focuses and opens the next navigation entry without moving focus to content.

// settings_ui.rs:105
// /// Focuses and opens the previous navigation entry without moving focus to content.

// settings_ui.rs:117
// /// Tells us whether the setting is overridden by the currently selected

// settings_ui.rs:118
// /// organization's settings. Takes the organization configuration and the

// settings_ui.rs:119
// /// resolved settings value, and returns `Some(...)` if the organization

// settings_ui.rs:120
// /// overrides the setting, otherwise `None`.

// settings_ui.rs:123
// /// A json-path-like string that gives a unique-ish string that identifies

// settings_ui.rs:124
// /// where in the JSON the setting is defined.

// settings_ui.rs:125
// ///

// settings_ui.rs:126
// /// The syntax is `jq`-like, but modified slightly to be URL-safe (and

// settings_ui.rs:127
// /// without the leading dot), e.g. `foo.bar`.

// settings_ui.rs:128
// ///

// settings_ui.rs:129
// /// They are URL-safe (this is important since links are the main use-case

// settings_ui.rs:130
// /// for these paths).

// settings_ui.rs:131
// ///

// settings_ui.rs:132
// /// There are a couple of special cases:

// settings_ui.rs:133
// /// - discrimminants are represented with a trailing `$`, for example

// settings_ui.rs:134
// /// `terminal.working_directory$`. This is to distinguish the discrimminant

// settings_ui.rs:135
// /// setting (i.e. the setting that changes whether the value is a string or

// settings_ui.rs:136
// /// an object) from the setting in the case that it is a string.

// settings_ui.rs:137
// /// - language-specific settings begin `languages.$(language)`. Links

// settings_ui.rs:138
// /// targeting these settings should take the form `languages/Rust/...`, for

// settings_ui.rs:139
// /// example, but are not currently supported.

// settings_ui.rs:149
// // manual impl because derive puts a Copy bound on T, which is inaccurate in our case

// settings_ui.rs:152
// /// Helper for unimplemented settings, used in combination with `SettingField::unimplemented`

// settings_ui.rs:153
// /// to keep the setting around in the UI with valid pick and write implementations, but don't actually try to render it.

// settings_ui.rs:154
// /// TODO(settings_ui): In non-dev builds (`#[cfg(not(debug_assertions))]`) make this render as edit-in-json

// settings_ui.rs:165
// /// Helper for settings with types that are not yet implemented.

// settings_ui.rs:180
// // Returns the file this value was set in and true, or File::Default and false to indicate it was not found in any file (missing default)

// settings_ui.rs:259
// // todo(settings_ui): Don't log err

// settings_ui.rs:683
// // please semicolon stay on next line

// settings_ui.rs:783
// /// Assumes a settings GUI window is already open

// settings_ui.rs:874
// // We have to defer this to get the workspace off the stack.

// settings_ui.rs:911
// // Do not make the settings window thinner than this,

// settings_ui.rs:912
// // otherwise, the space used to display the actual content

// settings_ui.rs:913
// // gets so small that certain sections grow too tall due

// settings_ui.rs:914
// // to intense text wrapping.

// settings_ui.rs:936
// /// The current sub page path that is selected.

// settings_ui.rs:937
// /// If this is empty the selected page is rendered,

// settings_ui.rs:938
// /// otherwise the last sub page gets rendered.

// settings_ui.rs:939
// ///

// settings_ui.rs:940
// /// Global so that `pick` and `write` callbacks can access it

// settings_ui.rs:941
// /// and use it to dynamically render sub pages (e.g. for language settings)

// settings_ui.rs:967
// /// Cached settings file buffers to avoid repeated disk I/O on each settings change

// settings_ui.rs:969
// /// Index into navbar_entries

// settings_ui.rs:973
// /// [page_index][page_item_index] will be false

// settings_ui.rs:974
// /// when the item is filtered out either by searches

// settings_ui.rs:975
// /// or by the current file

// settings_ui.rs:992
// /// Cached configuration views per provider, created lazily.

// settings_ui.rs:995
// /// The provider whose configuration sub-page is currently open, if any.

// settings_ui.rs:997
// /// Directory path of the skill whose share link was most recently copied,

// settings_ui.rs:998
// /// used to show a transient "copied" checkmark on its share button.

// settings_ui.rs:1000
// /// State for the active "add OpenAI/Anthropic-compatible provider" form sub-page, if open.

// settings_ui.rs:1002
// /// Stable focus handle for the LLM "Add Provider" button, so it can show a

// settings_ui.rs:1003
// /// focus ring when the page auto-focuses it on open (which happens via mouse,

// settings_ui.rs:1004
// /// where `focus_visible` styling would otherwise be suppressed).

// settings_ui.rs:1006
// /// State for the active "add/edit custom MCP server" form sub-page, if open.

// settings_ui.rs:1008
// /// Stable focus handle for the MCP "Add Server" button, so it can show a

// settings_ui.rs:1009
// /// focus ring when the page auto-focuses it on open (which happens via mouse,

// settings_ui.rs:1010
// /// where `focus_visible` styling would otherwise be suppressed).

// settings_ui.rs:1012
// /// State for the active "add/edit custom external agent" form sub-page, if open.

// settings_ui.rs:1014
// /// Stable focus handle for the external agents "Add Agent" button, so it can

// settings_ui.rs:1015
// /// show a focus ring when the page auto-focuses it on open (which happens via

// settings_ui.rs:1016
// /// mouse, where `focus_visible` styling would otherwise be suppressed).

// settings_ui.rs:1409
// /// Shared layout for both JSON-backed and non-JSON-backed setting items.

// settings_ui.rs:1410
// ///

// settings_ui.rs:1411
// /// Renders title + description on the left, control on the right, with

// settings_ui.rs:1412
// /// optional reset button and copy-link icon.

// settings_ui.rs:1424
// // Note: the row itself is intentionally not exposed as a labeled group.

// settings_ui.rs:1425
// // Each control names and describes itself (via the setting title and

// settings_ui.rs:1426
// // description), so adding a group with the same label here would make

// settings_ui.rs:1427
// // screen readers announce the setting name twice.

// settings_ui.rs:1687
// /// See [`SettingField.json_path`]

// settings_ui.rs:1689
// /// Whether or not the settings in this sub page are configurable in settings.json

// settings_ui.rs:1690
// /// Removes the "Edit in settings.json" button from the page.

// settings_ui.rs:1731
// // Uses all settings.

// settings_ui.rs:1732
// // Has a special name, and special set of settings

// settings_ui.rs:1733
// // Uses a special name, and the user settings

// settings_ui.rs:1823
// // Whenever settings are changed, it's possible that the changed

// settings_ui.rs:1824
// // settings affects the rendering of the `SettingsWindow`, like is

// settings_ui.rs:1825
// // the case with `ui_font_size`. When that happens, we need to

// settings_ui.rs:1826
// // instruct the `ListState` to re-measure the list items, as the

// settings_ui.rs:1827
// // list item heights may have changed depending on the new font

// settings_ui.rs:1828
// // size.

// settings_ui.rs:1958
// // We defer on the settings window (via `handle`) rather than using

// settings_ui.rs:1959
// // the workspace's window from observe_new. When window.defer() runs

// settings_ui.rs:1960
// // its callback, it calls handle.update() which temporarily removes

// settings_ui.rs:1961
// // that window from cx.windows. If we deferred on the workspace's

// settings_ui.rs:1962
// // window, then when fetch_files() tries to read ALL workspaces from

// settings_ui.rs:1963
// // the store (including the newly created one), it would fail with

// settings_ui.rs:1964
// // "window not found" because that workspace's window would be

// settings_ui.rs:1965
// // temporarily removed from cx.windows for the duration of our callback.

// settings_ui.rs:2087
// // We can only toggle root entries

// settings_ui.rs:2435
// // PERF: We are currently searching all items even in project files

// settings_ui.rs:2436
// // where many settings are filtered out, using the logic in filter_matches_to_file

// settings_ui.rs:2437
// // we could only search relevant items based on the current file

// settings_ui.rs:2541
// // Include the page title and a trailing spacer for scrolling final sections to the top.

// settings_ui.rs:2556
// // PERF: doesn't have to be rebuilt, can just be filled with true. pages is constant once it is built

// settings_ui.rs:2664
// // Navigating to another page dismisses the transient "copied share

// settings_ui.rs:2665
// // link" checkmark shown on a Skills page row.

// settings_ui.rs:2677
// // We only need to reset visible items when updating matches

// settings_ui.rs:2678
// // and selecting a new page

// settings_ui.rs:2774
// /// Changes the current settings file like [`Self::change_file`], but keeps

// settings_ui.rs:2775
// /// the currently open sub-page stack when every sub-page in it is

// settings_ui.rs:2776
// /// available in the new file's scope (e.g. switching a Skills sub-page

// settings_ui.rs:2777
// /// between the user scope and a project scope).

// settings_ui.rs:2805
// // The previously selected page may be filtered out in the new

// settings_ui.rs:2806
// // scope (e.g. after deep-linking into a sub-page). Re-anchor

// settings_ui.rs:2807
// // the navbar to the page containing the open sub-page, which

// settings_ui.rs:2808
// // is visible because its sub-page link supports this scope.

// settings_ui.rs:3003
// // TODO:

// settings_ui.rs:3004
// //  Reconsider this after preview launch

// settings_ui.rs:3005
// // fn file_location_str(&self) -> String {

// settings_ui.rs:3006
// //     match &self.current_file {

// settings_ui.rs:3007
// //         SettingsUiFile::User => "settings.json".to_string(),

// settings_ui.rs:3008
// //         SettingsUiFile::Project((worktree_id, path)) => self

// settings_ui.rs:3009
// //             .worktree_root_dirs

// settings_ui.rs:3010
// //             .get(&worktree_id)

// settings_ui.rs:3011
// //             .map(|directory_name| {

// settings_ui.rs:3012
// //                 let path_style = PathStyle::local();

// settings_ui.rs:3013
// //                 let file_path = path.join(paths::local_settings_file_relative_path());

// settings_ui.rs:3014
// //                 format!(

// settings_ui.rs:3015
// //                     "{}{}{}",

// settings_ui.rs:3016
// //                     directory_name,

// settings_ui.rs:3017
// //                     path_style.separator(),

// settings_ui.rs:3018
// //                     file_path.display(path_style)

// settings_ui.rs:3019
// //                 )

// settings_ui.rs:3020
// //             })

// settings_ui.rs:3021
// //             .expect("Current file should always be present in root dir map"),

// settings_ui.rs:3022
// //         SettingsUiFile::Server(file) => file.to_string(),

// settings_ui.rs:3023
// //     }

// settings_ui.rs:3024
// // }

// settings_ui.rs:3384
// // Page scroll handle updates the active item index

// settings_ui.rs:3385
// // in it's next paint call after using scroll_handle.scroll_to_top_of_item

// settings_ui.rs:3386
// // The call after that updates the offset of the scroll handle. So to

// settings_ui.rs:3387
// // ensure the scroll handle doesn't lag behind we need to render three frames

// settings_ui.rs:3388
// // back to back.

// settings_ui.rs:3485
// // Only offer scopes in which every sub-page in the stack is available.

// settings_ui.rs:4034
// // Close the settings window

// settings_ui.rs:4047
// // Keep Tab navigation within the sub-page content. Global

// settings_ui.rs:4048
// // `focus_next` would otherwise wrap past the last control to

// settings_ui.rs:4049
// // the navbar; instead, when focus leaves the content region we

// settings_ui.rs:4050
// // wrap back to the first content tab stop.

// settings_ui.rs:4062
// // for page header

// settings_ui.rs:4082
// // We need to render the next item to ensure it's focus handle is in the element tree

// settings_ui.rs:4106
// // for page header

// settings_ui.rs:4114
// // We need to render the next item to ensure it's focus handle is in the element tree

// settings_ui.rs:4166
// /// This function will create a new settings file if one doesn't exist

// settings_ui.rs:4167
// /// if the current file is a project settings with a valid worktree id

// settings_ui.rs:4168
// /// We do this because the settings ui allows initializing project settings

// settings_ui.rs:4243
// // TODO: move zed::open_local_file() APIs to this crate, and

// settings_ui.rs:4244
// // re-implement the "initial_contents" behavior

// settings_ui.rs:4283
// // Server files are not editable

// settings_ui.rs:4316
// // The list's first row is the page title, not a settings item.

// settings_ui.rs:4367
// /// Push a dynamically-created sub-page with a custom render function.

// settings_ui.rs:4368
// /// This is useful for nested sub-pages that aren't defined in the main pages list.

// settings_ui.rs:4404
// /// If the creator is already the active sub-page, the open mode is applied

// settings_ui.rs:4405
// /// to the existing form instead

// settings_ui.rs:4494
// /// Navigate to a sub-page by its json_path.

// settings_ui.rs:4495
// /// Returns true if the sub-page was found and pushed, false otherwise.

// settings_ui.rs:4523
// /// Navigate to a setting by its json_path.

// settings_ui.rs:4524
// /// Clears the sub-page stack and scrolls to the setting item.

// settings_ui.rs:4525
// /// Returns true if the setting was found, false otherwise.

// settings_ui.rs:4849
// // todo(settings_ui) error?

// settings_ui.rs:5008
// /// Derives a human-readable label for assistive technology from a setting's

// settings_ui.rs:5009
// /// JSON path, e.g. `"buffer_font_size"` becomes `"Buffer Font Size"`.

// settings_ui.rs:5060
// // The JSON path uniquely identifies the setting this field edits, making

// settings_ui.rs:5061
// // it a stable, collision-free element ID within the page.

// settings_ui.rs:5096
// // todo(settings_ui) don't log err

// settings_ui.rs:5137
// // todo(settings_ui) don't log err

// settings_ui.rs:5179
// // todo(settings_ui) don't log err

// settings_ui.rs:5222
// // todo(settings_ui) don't log err

// settings_ui.rs:5248
// /// Wires the Expand/Collapse accessibility actions on a picker trigger button to

// settings_ui.rs:5249
// /// the popover handle, so assistive technology can open and close the picker

// settings_ui.rs:5250
// /// (used by UIA on Windows and AX on macOS; Linux/AT-SPI uses the click action).

// settings_ui.rs:5311
// // todo(settings_ui) don't log err

// settings_ui.rs:5372
// // todo(settings_ui) don't log err

// settings_ui.rs:5433
// // todo(settings_ui) don't log err
