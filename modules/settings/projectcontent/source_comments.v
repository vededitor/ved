// SPDX-License-Identifier: GPL-3.0-or-later
// Generated from pinned project.rs by generate_types.py.
module projectcontent

// Source documentation and logic comments, in original source order.
/// Configuration for language servers.
///
/// The following settings can be overridden for specific language servers:
/// - initialization_options
///
/// To override settings for a language, add an entry for that language server's
/// name to the lsp value.
/// Default: null
/// Configuration for Debugger-related features
/// Settings for context servers used for AI-related features.
/// Default timeout in seconds for context server tool calls.
/// Can be overridden per-server in context_servers configuration.
///
/// Default: 60
/// Configuration for how direnv configuration should be loaded
/// The list of custom Git hosting providers.
/// Whether to disable all AI features in Zed.
///
/// Default: false
/// When to scan content of linked directories.
/// Always scan symlinked directories
/// Only scan symlinked directories when they've been expanded in the workspace
/// Whether to prevent this project from being shared in public channels.
///
/// Default: false
/// Exclude files matching these glob patterns from file scans, file searches,
/// and the project file tree. Takes precedence over `file_scan_inclusions`.
///
/// Default:
///
/// ```json
/// {
///   "file_scan_exclusions": [
///     "**/.git",
///     "**/.svn",
///     "**/.hg",
///     "**/.jj",
///     "**/.sl",
///     "**/.repo",
///     "**/CVS",
///     "**/.DS_Store",
///     "**/Thumbs.db",
///     "**/.classpath",
///     "**/.settings"
///   ]
/// }
/// ```
///
/// Use `"..."` to add patterns without repeating Zed's defaults. In project
/// settings, it extends the user or parent configuration value. Omit
/// `"..."` to replace the inherited list.
///
/// ```json
/// {
///   "file_scan_exclusions": ["**/node_modules", "..."]
/// }
/// ```
///
/// Inherited patterns are inserted at `"..."`, and duplicates keep their first
/// occurrence.
/// Include files matching these glob patterns when scanning, even if ignored
/// by Git. Note that broad patterns can slow file scanning.
/// `file_scan_exclusions` takes precedence.
///
/// Default:
///
/// ```json
/// {
///   "file_scan_inclusions": [".env*"]
/// }
/// ```
///
/// Use `"..."` to add patterns without repeating Zed's defaults. In project
/// settings, it extends the user or parent configuration value. Omit
/// `"..."` to replace the inherited list.
///
/// ```json
/// {
///   "file_scan_inclusions": ["**/build/**", "..."]
/// }
/// ```
///
/// Inherited patterns are inserted at `"..."`, and duplicates keep their first
/// occurrence.
/// When to scan content of linked directories.
///
/// Default: expanded
/// Maximum directory depth to eagerly index outside of git repositories;
/// contents of directories at this depth or deeper are indexed on demand.
/// Repositories rooted shallower than this depth are always indexed fully.
/// In projects that are not rooted at a git repository, repositories directly
/// inside a root folder activate their git features immediately; deeper ones
/// activate on first use.
/// `0` means no limit and activates all git repositories immediately.
///
/// Default: 5
/// Treat the files matching these globs as `.env` files.
/// Default: ["**/.env*", "**/*.pem", "**/*.key", "**/*.cert", "**/*.crt", "**/secrets.yml"]
/// Treat files and folders matching these glob patterns as hidden, including
/// files inside matching folders. To hide these entries, run
/// `project panel: toggle hide hidden` from the command palette or set
/// `project_panel.hide_hidden` to `true`.
///
/// Default:
///
/// ```json
/// {
///   "hidden_files": ["**/.*"]
/// }
/// ```
///
/// Use `"..."` to add patterns without repeating Zed's defaults. In project
/// settings, it extends the user or parent configuration value. Omit
/// `"..."` to replace the inherited list.
///
/// ```json
/// {
///   "hidden_files": ["**/*.log", "..."],
///   "project_panel": {
///     "hide_hidden": true
///   }
/// }
/// ```
///
/// Inherited patterns are inserted at `"..."`, and duplicates keep their first
/// occurrence.
/// Treat files matching these glob patterns as read-only when opened. You can
/// view but not edit them, which is useful for build outputs, external
/// dependencies, or generated files.
///
/// Default:
///
/// ```json
/// {
///   "read_only_files": []
/// }
/// ```
///
/// Use `"..."` to add patterns without repeating Zed's defaults. In project
/// settings, it extends the user or parent configuration value. Omit
/// `"..."` to replace the inherited list.
///
/// ```json
/// {
///   "read_only_files": ["**/build/**", "..."]
/// }
/// ```
///
/// Inherited patterns are inserted at `"..."`, and duplicates keep their first
/// occurrence.
/// Options passed to the language server at startup.
///
/// Ref: https://microsoft.github.io/language-server-protocol/specifications/lsp/3.17/specification/#initialize
///
/// Consult the documentation for the specific language server to see which settings are supported.
/// Language server settings.
///
/// Ref: https://microsoft.github.io/language-server-protocol/specifications/lsp/3.17/specification/#workspace_configuration
///
/// Consult the documentation for the specific language server to see which settings are supported.
/// If the server supports sending tasks over LSP extensions,
/// this setting can be used to enable or disable them in Zed.
/// Default: true
// Whether to consider pre-releases for fetching
/// Common language server settings.
/// Whether to show the LSP servers button in the status bar.
///
/// Default: `true`
/// The maximum amount of time to wait for responses from language servers, in seconds.
/// A value of `0` will result in no timeout being applied (causing all LSP responses to wait indefinitely until completed).
///
/// Default: `120`
/// The maximum line length a buffer may contain before language server features are disabled for the entire buffer.
///
/// Default: `20000`
/// Settings for language server notifications
/// Rules for rendering LSP semantic tokens.
/// Timeout in milliseconds for automatically dismissing language server notifications.
/// Set to 0 to disable auto-dismiss.
///
/// Default: 5000
/// Custom rules for rendering LSP semantic tokens.
/// Whether or not to restore unsaved buffers on restart.
///
/// If this is true, user won't be prompted whether to save/discard
/// dirty files when closing the application.
///
/// Default: true
/// Whether or not to skip worktree trust checks.
/// When trusted, project settings are synchronized automatically,
/// language and MCP servers are downloaded and started automatically.
///
/// Default: false
/// Whether the context server is enabled.
/// Whether to run the context server on the remote server when using remote development.
///
/// If this is false, the context server will always run on the local machine.
///
/// Default: false
/// Whether the context server is enabled.
/// The URL of the remote context server.
/// Optional headers to send.
/// Timeout for tool calls in seconds. Defaults to global context_server_timeout if not specified.
/// Pre-registered OAuth client credentials for authorization servers that
/// require out-of-band client registration.
/// Whether the context server is enabled.
/// Whether to run the context server on the remote server when using remote development.
///
/// If this is false, the context server will always run on the local machine.
///
/// Default: false
/// The settings for this context server specified by the extension.
///
/// Consult the documentation for the context server to see what settings
/// are supported.
/// Pre-registered OAuth client credentials for MCP servers that don't support
/// Dynamic Client Registration.
/// The OAuth client ID obtained from out-of-band registration with the
/// authorization server.
/// The OAuth client secret, if this is a confidential client. For security,
/// prefer providing this interactively; we will prompt and store it in
/// the system keychain.
/// Timeout for tool calls in seconds. Defaults to 60 if not specified.
/// Format for absolute Git dates: "locale", "iso", or a strftime format
/// such as "%Y-%m-%d %H:%M" or "%b %d, %Y". Invalid formats fall back to "locale".
///
/// Default: locale
/// Whether or not to enable git integration.
///
/// Default: true
/// Whether or not to show the git gutter.
///
/// Default: tracked_files
/// Sets the debounce threshold (in milliseconds) after which changes are reflected in the git gutter.
///
/// Default: 0
/// Whether or not to show git blame data inline in
/// the currently focused line.
///
/// Default: on
/// Git blame settings.
/// Which information to show in the branch picker.
///
/// Default: on
/// Stash picker settings.
/// Commit view settings.
/// File diff settings.
/// How hunks are displayed visually in the editor.
///
/// Default: staged_hollow
/// Which base git features (gutter, file colors, git::Diff) diff against.
///
/// Default: head
/// How file paths are displayed in the git gutter.
///
/// Default: file_name_first
/// Whether to show the stage and restore buttons on diff hunks.
///
/// Default: true
/// Directory where git worktrees are created, relative to the repository
/// working directory.
///
/// When the resolved directory is outside the project root, the
/// project's directory name is automatically appended so that
/// sibling repos don't collide. For example, with the default
/// `"../worktrees"` and a project at `~/code/zed`, worktrees are
/// created under `~/code/worktrees/zed/`.
///
/// When the resolved directory is inside the project root, no
/// extra component is added (it's already project-scoped).
///
/// Examples:
/// - `"../worktrees"` — `~/code/worktrees/<project>/` (default)
/// - `".git/zed-worktrees"` — `<project>/.git/zed-worktrees/`
/// - `"my-worktrees"` — `<project>/my-worktrees/`
///
/// Trailing slashes are ignored.
///
/// Default: ../worktrees
/// Settings for automatically fetching the default branch's remote and the current branch's upstream remote.
/// Whether to automatically fetch in the background.
///
/// Default: false
/// How long to wait between automatic fetches, in seconds.
/// Only used when `enabled` is true. (min: 15)
///
/// Default: 60
/// Show git gutter in tracked files.
/// Hide git gutter
/// Show git blame inline at the current line.
/// Show git blame in the status bar at the bottom of the window.
/// Whether to show relative or absolute dates.
///
/// Default: relative
/// Whether or not to show git blame data inline in
/// the currently focused line.
///
/// Default: true
/// Whether to only show the inline blame information
/// after a delay once the cursor stops moving.
///
/// Default: 0
/// Where to render the blame information when enabled.
///
/// Default: inline
/// The amount of padding between the end of the source line and the start
/// of the inline blame in units of columns.
///
/// Default: 7
/// The minimum column number to show the inline blame information at
///
/// Default: 0
/// Whether to show commit summary as part of the inline blame.
///
/// Default: false
/// Whether to show relative or absolute dates in the blame gutter.
///
/// Default: relative
/// Whether to show the avatar of the author of the commit.
///
/// Default: true
/// Whether to show relative or absolute dates.
///
/// Default: relative
/// Whether to show author name as part of the commit information.
///
/// Default: true
/// Whether to show relative or absolute dates.
///
/// Default: relative
/// Whether newly opened commit views show the full commit description.
///
/// Default: false
/// Whether newly opened commit views expand every changed file.
///
/// Default: true
/// Whether newly opened file diffs show the full file instead of changes only.
///
/// Default: true
/// Show unstaged hunks with a filled background and staged hunks hollow.
/// Show unstaged hunks hollow and staged hunks with a filled background.
/// Diff against HEAD: show working (uncommitted) changes.
/// Diff against the merge base between HEAD and the repository's
/// default branch: show all changes on the branch.
///
/// Repositories where no default branch can be resolved fall back
/// to `head` behavior.
/// Show file name first, then path
/// Show full path first
/// Whether to show the project diagnostics button in the status bar.
/// Whether or not to include warning diagnostics.
///
/// Default: true
/// Settings for using LSP pull diagnostics mechanism in Zed.
/// Settings for showing inline diagnostics.
/// Whether to pull for diagnostics or not.
///
/// Default: true
/// Minimum time to wait before pulling diagnostics from the language server(s).
/// 0 turns the debounce off.
///
/// Default: 50
/// Whether or not to show inline diagnostics
///
/// Default: false
/// Whether to only show the inline diagnostics after a delay after the
/// last editor event.
///
/// Default: 150
/// The amount of padding between the end of the source line and the start
/// of the inline diagnostic in units of columns.
///
/// Default: 4
/// The minimum column to display inline diagnostics. This setting can be
/// used to horizontally align inline diagnostics at some position. Lines
/// longer than this value will still push diagnostics further to the right.
///
/// Default: 0
/// The path to the Node binary.
/// The path to the npm binary Zed should use (defaults to `.path/../npm`).
/// If enabled, Zed will download its own copy of Node.
/// Load direnv configuration through a shell hook
/// Load direnv configuration directly using `direnv export json`
/// Do not load direnv configuration
// No diagnostics are shown.
/// A custom Git hosting provider.
/// The type of the provider.
///
/// Must be one of `github`, `gitlab`, `bitbucket`, `gitea`, `forgejo`, `gerrit`, `sourcehut`, `tangled`, or `gitiles`.
/// The base URL for the provider (e.g., "https://code.corp.big.com").
/// The display name for the provider (e.g., "BigCorp GitHub").
