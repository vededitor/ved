// SPDX-License-Identifier: GPL-3.0-or-later
module settingscontent

/// A non-negative size in pixels.
///
/// Valid range: 0.0 and up
/// Defines a settings override struct where each field is
/// `Option<Box<SettingsContent>>`, along with:
/// - `OVERRIDE_KEYS`: a `&[&str]` of the field names (the JSON keys)
/// - `get_by_key(&self, key) -> Option<&SettingsContent>`: accessor by key
///
/// The field list is the single source of truth for the override key strings.
/// The JSON override keys, derived from the field names on this struct.
/// Look up an override by its JSON key name.
/// Settings were parsed successfully
/// Settings file was not changed, so no parsing was performed
/// Settings failed to parse
/// Determines when the mouse cursor should be hidden in response to keyboard
/// input.
///
/// Default: on_typing_and_action
/// Never hide the mouse cursor
/// Hide only when typing
/// Hide on typing and on key bindings that resolve to an action
/// Determines whether to reduce non-essential motion in the UI, such as
/// loading spinners and pulsating labels, by rendering them in a static state.
///
/// Default: off
/// Always reduce motion
/// Never reduce motion
/// Settings related to the command palette.
/// Settings related to the file finder.
/// Configuration of audio in Zed.
/// Whether or not to automatically check for updates.
///
/// Default: true
/// This base keymap settings adjusts the default keybindings in Zed to be similar
/// to other common code editors. By default, Zed uses its own keymap, which
/// corresponds to the "Zed" setting.
///
/// Default: Zed
/// Configuration for the collab panel visual settings.
/// Configuration for Diagnostics-related features.
/// Configuration for Git-related features
/// Common language server settings.
/// The settings for the image viewer.
/// The settings for the markdown preview.
/// Whether or not to enable Helix mode.
///
/// Default: false
/// Determines when the mouse cursor should be hidden in response to
/// keyboard input. Applies globally across all input surfaces (editors,
/// terminals, palettes, etc.).
///
/// Default: on_typing_and_action
/// A map of log scopes to the desired log level.
/// Useful for filtering out noisy logs or enabling more verbose logging.
///
/// Example: {"log": {"client": "warn"}}
/// Configuration for Node-related features
/// Whether to reduce non-essential motion in the UI, such as loading
/// spinners and pulsating labels, by rendering them in a static state.
///
/// Default: off
/// The URL of the Zed server to connect to.
/// The URL used as the key for credential storage.
///
/// When set, credentials are stored under this URL instead of `server_url`.
/// This allows running multiple Zed instances side by side without them
/// overwriting each other's keychain entries.
/// Configuration for session-related features
/// Control what info is collected by Zed.
/// Configuration of the terminal in Zed.
/// Whether or not to enable Vim mode.
///
/// Default: false
// Settings related to calls in Zed
/// Settings for the which-key popup.
/// Settings related to Vim mode in Zed.
/// Number of lines to search for modelines at the beginning and end of files.
/// Modelines contain editor directives (e.g., vim/emacs settings) that configure
/// the editor behavior for specific files.
///
/// Default: 5
/// Local overrides for feature flags, keyed by flag name.
/// Settings for developer-oriented instrumentation tools (profilers,
/// tracers, etc.) that can be toggled at runtime.
/// Configuration for developer-oriented instrumentation tools that collect
/// diagnostic data about a running Zed instance.
/// Configuration for the performance profiler, accessed via the
/// `zed: open performance profiler` action.
/// Configuration for the performance profiler which collects timing data
/// for foreground and background executor tasks.
/// Whether to collect timing data for foreground and background executor
/// tasks. Enabling this may lead to increased memory usage, hence it's
/// disabled by default for regular builds.
///
/// Default: false
// A manual `JsonSchema` impl keeps this type's schema registered under a
// unique name. The derived impl on a `#[serde(transparent)]` newtype around
// `HashMap<String, String>` would inline to the map's own schema name (`Map_of_string`),
// which is shared with every other `HashMap<String, String>` setting field in
// `SettingsContent`. A named placeholder lets `json_schema_store` find and
// replace just this field's schema at runtime without clobbering the others.
// These impls are there to optimize builds by avoiding monomorphization downstream. Yes, they're repetitive, but using default impls
// break the optimization, for whatever reason.
// Explicit opt-in instead of blanket impl to avoid monomorphizing downstream. Just a hunch though.
/// Determines what settings a profile starts from before applying its overrides.
/// Apply profile settings on top of the user's current settings.
/// Apply profile settings on top of Zed's default settings, ignoring user customizations.
/// A named settings profile that can temporarily override settings.
/// What base settings to start from before applying this profile's overrides.
///
/// - `user`: Apply on top of user's settings (default)
/// - `default`: Apply on top of Zed's default settings, ignoring user customizations
/// The settings overrides for this profile.
/// Base key bindings scheme. Base keymaps can be overridden with user keymaps.
///
/// Default: Zed
/// Configuration of audio in Zed.
/// Select specific output audio device.
/// Select specific input audio device.
/// Control what info is collected by Zed.
/// Send debug info like crash reports.
///
/// Default: true
/// Send anonymized usage data like what languages you're using Zed with.
///
/// Default: true
/// Allow sending requests to Anthropic models that cannot be offered with
/// Zero Data Retention.
///
/// Default: false
/// Determines the stepping granularity.
///
/// Default: line
/// Whether the breakpoints should be reused across Zed sessions.
///
/// Default: true
/// Whether to show the debug button in the status bar.
///
/// Default: true
/// Time in milliseconds until timeout error when connecting to a TCP debug adapter
///
/// Default: 2000ms
/// Whether to log messages between active debug adapters and Zed
///
/// Default: true
/// Whether to format dap messages in when adding them to debug adapter logger
///
/// Default: true
/// The dock position of the debug panel
///
/// Default: Bottom
/// Default width of the debug panel in pixels when docked to the left or right.
///
/// Default: 300
/// Default height of the debug panel in pixels when docked to the bottom.
///
/// Default: 300
/// The granularity of one 'step' in the stepping requests `next`, `stepIn`, `stepOut`, and `stepBack`.
/// The step should allow the program to run until the current statement has finished executing.
/// The meaning of a statement is determined by the adapter and it may be considered equivalent to a line.
/// For example 'for(int i = 0; i < 10; i++)' could be considered to have 3 statements 'int i = 0', 'i < 10', and 'i++'.
/// The step should allow the program to run until the current source line has executed.
/// The step should allow one instruction to execute (e.g. one x86 instruction).
/// Configuration of voice calls in Zed.
/// Whether the microphone should be muted when joining a channel or a call.
///
/// Default: false
/// Whether your current project should be shared when joining an empty channel.
///
/// Default: false
/// Whether to show relative or absolute dates in commit history.
///
/// Default: relative
/// Whether to show the panel button in the status bar.
///
/// Default: true
/// Where to dock the panel.
///
/// Default: right (Agentic layout), left (Classic layout)
/// Default width of the panel in pixels.
///
/// Default: 360
/// How entry statuses are displayed.
///
/// Default: icon
/// Whether to show file icons in the git panel.
///
/// Default: false
/// What to show for directories in the git panel.
///
/// Default: icon
/// How and when the scrollbar should be displayed.
///
/// Default: inherits editor scrollbar settings
/// What the default branch name should be when
/// `init.defaultBranch` is not set in git
///
/// Default: main
/// How to sort entries in the git panel.
///
/// Default: path
/// How to group entries in the git panel.
///
/// Default: status
/// Whether to collapse untracked files in the diff panel.
///
/// Default: false
/// Whether to show entries with tree or flat view in the panel
///
/// Default: false
/// Whether to show the addition/deletion change count next to each file in the Git panel.
///
/// Default: true
/// Whether to show a badge on the git panel icon with the count of uncommitted changes.
///
/// Default: false
/// Whether the git panel should open on startup.
///
/// Default: false
/// Maximum length of the commit message title before a warning is shown.
/// Set to 0 to disable.
///
/// Default: 0
/// Default action when clicking a changed file in the Git panel.
///
/// Default: project_diff
/// Whether the commit message editor is shown in the Git panel by default.
///
/// Default: expanded
/// Whether to show relative or absolute dates in graph rows.
///
/// Default: absolute
/// Show the commit message editor.
/// Hide the commit message editor, leaving only the commit button row.
/// Open the project diff, showing all changed files.
/// Open a single-file diff view.
/// Open the file in the editor without a diff view.
/// Whether to show the panel button in the status bar.
///
/// Default: true
/// Where to dock the panel.
///
/// Default: right (Agentic layout), left (Classic layout)
/// Default width of the panel in pixels.
///
/// Default: 240
/// Whether to use command history ranking for sorting in the command palette.
///
/// Default: true
/// Whether to show file icons in the file finder.
///
/// Default: true
/// Determines how much space the file finder can take up in relation to the available window width.
///
/// Default: small
/// Determines whether the file finder should skip focus for the active file in search results.
///
/// Default: true
/// Whether to use gitignored files when searching.
/// Only the file Zed had indexed will be used, not necessary all the gitignored files.
///
/// Default: Smart
/// Whether to include text channels in file finder results.
///
/// Default: false
/// Whether to pre-fill the file finder's query with the text selected in the
/// focused item (e.g. an editor or a terminal) when it is opened.
///
/// Default: false
/// Use all gitignored files
/// Use only the files Zed had indexed
/// Be smart and search for ignored when called from a gitignored worktree
/// Determines how much space the call hierarchy picker can take up in relation to the available window width.
///
/// Default: medium
/// When enabled, the `:substitute` command replaces all matches in a line
/// by default. The 'g' flag then toggles this behavior.,
/// When enabled, edit predictions are shown in Vim normal mode.
/// By default, edit predictions are only shown in insert and replace modes.
/// Controls when to use system clipboard.
/// Don't use system clipboard.
/// Use system clipboard.
/// Use system clipboard for yank operations.
/// Cursor shape configuration for insert mode in Vim.
/// Inherit cursor shape from the editor's base cursor_shape setting.
/// Vertical bar cursor.
/// Block cursor that surrounds the character.
/// Underline cursor.
/// Hollow box cursor.
/// The settings for cursor shape.
/// Cursor shape for the normal mode.
///
/// Default: block
/// Cursor shape for the replace mode.
///
/// Default: underline
/// Cursor shape for the visual mode.
///
/// Default: block
/// Cursor shape for the insert mode.
///
/// The default value follows the primary cursor_shape.
/// Settings specific to journaling
/// The path of the directory where journal entries are stored.
///
/// Default: `~`
/// What format to display the hours in.
///
/// Default: hour12
/// Whether to show the outline panel button in the status bar.
///
/// Default: true
/// Customize default width (in pixels) taken by outline panel
///
/// Default: 240
/// The position of outline panel
///
/// Default: right (Agentic layout), left (Classic layout)
/// Whether to show file icons in the outline panel.
///
/// Default: true
/// What to show for directories in the outline panel.
///
/// Default: icon
/// Whether to show the git status in the outline panel.
///
/// Default: true
/// Amount of indentation (in pixels) for nested items.
///
/// Default: 20
/// Whether to reveal it in the outline panel automatically,
/// when a corresponding project entry becomes active.
/// Gitignored entries are never auto revealed.
///
/// Default: true
/// Whether to fold directories automatically
/// when directory has only one directory inside.
///
/// Default: true
/// Settings related to indent guides in the outline panel.
/// Scrollbar-related settings
/// Default depth to expand outline items in the current file.
/// The default depth to which outline entries are expanded on reveal.
/// - Set to 0 to collapse all items that have children
/// - Set to 1 or higher to collapse items at that depth or deeper
///
/// Default: 100
/// Whether to hide symbols, excerpts and search matches in the outline panel
/// when a multi-buffer view (e.g. a diff or search results) is active,
/// showing only files and directories.
/// Does not affect single-file views.
///
/// Default: false
/// When to show the scrollbar in the outline panel.
/// The settings for the markdown preview.
/// The name of a font to use for rendering in the markdown preview.
/// Falls back to the UI font if unset.
/// The name of a font to use for code (code blocks and inline code) in the
/// markdown preview. Falls back to the buffer font if unset.
/// The font size to use for rendering in the markdown preview.
/// Falls back to the UI font size if unset.
/// The theme to use for the markdown preview.
/// Falls back to the main editor theme if unset.
/// The weight of headings (H1 through H6) in the markdown preview, in CSS
/// units from 100 to 900. Also applies to rendered Markdown cells in
/// notebooks, which share the preview typography.
///
/// Default: 600
/// Whether to automatically open Markdown files in the preview.
///
/// Default: false
/// Whether to limit the width of the rendered markdown content. When
/// enabled, content is constrained to `max_width` and centered
/// horizontally within the preview pane, for optimal readability.
///
/// Default: true
/// The maximum width, in pixels, of the rendered markdown content when
/// `limit_content_width` is enabled.
///
/// Default: 800
/// The settings for the image viewer.
/// The unit to use for displaying image file sizes.
///
/// Default: "binary"
/// Displays file size in binary units (e.g., KiB, MiB).
/// Displays file size in decimal units (e.g., KB, MB).
/// Whether to build dev container images with BuildKit.
///
/// When unset, Zed auto-detects BuildKit by probing for the `buildx` CLI
/// plugin. Set to `false` to force the classic Docker builder, which is
/// required for Docker-compatible engines that lack an integrated BuildKit
/// (e.g. Apple Container via a Docker-API bridge), where BuildKit builds
/// cannot resolve locally-built images.
///
/// Default: null (auto-detect)
/// Name to use for this server in UI.
// By default Zed will download the binary to the host directly.
// If this is set to true, Zed will download the binary to your local machine,
// and then upload it over the SSH connection. Useful if your SSH server has
// limited outbound internet access.
/// Timeout in seconds for SSH connection and downloading the remote server binary.
/// Defaults to 10 seconds if not specified.
/// Settings for configuring REPL display and behavior.
/// Maximum number of lines to keep in REPL's scrollback buffer.
/// Clamped with [4, 256] range.
///
/// Default: 32
/// Maximum number of columns to keep in REPL's scrollback buffer.
/// Clamped with [20, 512] range.
///
/// Default: 128
/// Whether to show small single-line outputs inline instead of in a block.
///
/// Default: true
/// Maximum number of characters for an output to be shown inline.
/// Only applies when `inline_output` is true.
///
/// Default: 50
/// Maximum number of lines of output to display before scrolling.
/// Set to 0 to disable output height limits.
///
/// Default: 0
/// Settings for configuring the tab switcher behaviour.
/// When false, files are not shown while cycling through the tab switcher.
/// Only the confirmed file (when the modifier key is released) is shown and
/// recorded in the MRU history.
///
/// Default: true
/// Settings for configuring the which-key popup behaviour.
/// Whether to show the which-key popup when holding down key combinations.
/// When enabled, the pending keystrokes indicator remains visible, but its binding preview
/// popover is disabled.
///
/// Default: false
/// Delay in milliseconds before showing the which-key popup.
///
/// Default: 1000
// An ExtendingVec in the settings can only accumulate new values.
//
// This is useful for things like private files where you only want
// to allow new values to be added.
//
// Consider using a HashMap<String, bool> instead of this type
// (like auto_install_extensions) so that user settings files can both add
// and remove values from the set.
// A SplicingVec in the settings replaces the value it merges over, except that
// a `...` entry expands to that previous value.
//
// This lets a settings file add to a list without restating what it inherits,
// while omitting `...` still replaces the list outright. Unlike ExtendingVec,
// entries can be dropped by leaving `...` out and listing what to keep.
//
// Entries collapse to their first occurrence, so naming a value that `...`
// already covers keeps it at the position it was written in rather than
// repeating it.
// An ExtendingSet in the settings can only accumulate new values, and ignores
// values that are already present, so merging the same source more than once
// (e.g. re-importing VS Code settings) is idempotent.
//
// Insertion order is preserved, so it round-trips through the user's settings
// file without reordering their entries.
// A SaturatingBool in the settings can only ever be set to true,
// later attempts to set it to false will be ignored.
//
// Used by `disable_ai`.
