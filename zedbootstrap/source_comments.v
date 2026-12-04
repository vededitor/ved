// SPDX-License-Identifier: GPL-3.0-or-later
module zedbootstrap

// Production source comments, indexed against the pinned Rust source.
// Rust source line 1
// Disable command line from opening on release mode
// Rust source line 8
// Ensure the binary name stays in sync with APP_NAME so that the paths used
// Rust source line 9
// at runtime (data dir, config dir, etc.) match what the binary is called.
// Rust source line 109
// for non-unix platforms
// Rust source line 174
// Maybe unify this with gpui::platform::linux::platform::ResultExt::notify_err(..)?
// Rust source line 212
// If this process was re-executed as a Linux sandbox helper, run that mode
// Rust source line 213
// without returning. Must run before argument parsing: the wrapped command's
// Rust source line 214
// args are appended verbatim and would otherwise be misinterpreted as Zed's
// Rust source line 215
// own arguments.
// Rust source line 225
// `zed --askpass` Makes zed operate in nc/netcat mode for use with askpass
// Rust source line 232
// `zed --crash-handler` Makes zed operate in minidump crash handler mode
// Rust source line 261
// `zed --printenv` Outputs environment variables as JSON to stdout
// Rust source line 405
// strip the build and channel information from the version string, we send them separately
// Rust source line 548
// TODO: Expose this setting
// Rust source line 639
// We should rename these in the future to `first app open`, `first app open for release channel`, and `app open`
// Rust source line 903
// Check if any diff paths are directories to determine diff_all mode
// Rust source line 1003
// On a macOS cold launch, `zed <path>` arrives here after startup already
// Rust source line 1004
// began restoring the session, so wait for a restored window to exist before
// Rust source line 1005
// matching. Otherwise this open sees no windows and spawns a redundant one (#61346).
// Rust source line 1646
// zed://settings/languages/$(language)/tab_size  - DONT SUPPORT
// Rust source line 1647
// zed://settings/languages/Rust/tab_size  - SUPPORT
// Rust source line 1648
// languages.$(language).tab_size
// Rust source line 1649
// [ languages $(language) tab_size]
// Rust source line 1808
// we continue even if connection fails as join_channel/ open channel notes will
// Rust source line 1809
// show a visible error message.
// Rust source line 1897
// Migrate legacy key to new key
// Rust source line 1952
// Each saved window must retain its own project roots,
// Rust source line 1953
// even when some roots also appear in another window.
// Rust source line 1982
// Try to find an active workspace to show the toast
// Rust source line 1985
// If we couldn't show a toast (no windows opened successfully),
// Rust source line 1986
// open a fallback empty workspace and show the error there
// Rust source line 2006
// If the user cancelled a failed remote connection at startup,
// Rust source line 2007
// open_remote_project returns Ok but removes the window, so error_count
// Rust source line 2008
// stays 0 and the toast fallback above does not trigger. Without this
// Rust source line 2009
// check, Zed would exit silently.
// Rust source line 2119
// Since last_session_window_order returns the windows ordered front-to-back
// Rust source line 2120
// we need to open the window that was frontmost last.
// Rust source line 2167
/// A sequence of space-separated paths or urls that you want to open.
// Rust source line 2168
///
// Rust source line 2169
/// Use `path:line:row` syntax to open a file at a specific location.
// Rust source line 2170
/// Non-existing paths and directories will ignore `:line:row` suffix.
// Rust source line 2171
///
// Rust source line 2172
/// URLs can either be `file://` or `zed://` scheme, or relative to <https://zed.dev>.
// Rust source line 2175
/// Pairs of file paths to diff. Can be specified multiple times.
// Rust source line 2176
/// When directories are provided, recurses into them and shows all changed files in a single multi-diff view.
// Rust source line 2180
/// Sets a custom directory for all user data (e.g., database, extensions, logs).
// Rust source line 2181
///
// Rust source line 2182
/// This overrides the default platform-specific data directory location.
// Rust source line 2183
/// On macOS, the default is `~/Library/Application Support/Zed`.
// Rust source line 2184
/// On Linux/FreeBSD, the default is `$XDG_DATA_HOME/zed`.
// Rust source line 2185
/// On Windows, the default is `%LOCALAPPDATA%\Zed`.
// Rust source line 2189
/// The username and WSL distribution to use when opening paths. If not specified,
// Rust source line 2190
/// Zed will attempt to open the paths directly.
// Rust source line 2191
///
// Rust source line 2192
/// The username is optional, and if not specified, the default user for the distribution
// Rust source line 2193
/// will be used.
// Rust source line 2194
///
// Rust source line 2195
/// Example: `me@Ubuntu` or `Ubuntu`.
// Rust source line 2196
///
// Rust source line 2197
/// WARN: You should not fill in this field by hand.
// Rust source line 2202
/// Open the project in a dev container.
// Rust source line 2203
///
// Rust source line 2204
/// Automatically triggers "Reopen in Dev Container" if a `.devcontainer/`
// Rust source line 2205
/// configuration is found in the project directory.
// Rust source line 2209
/// Instructs zed to run as a dev server on this machine. (not implemented)
// Rust source line 2213
/// Prints system specs.
// Rust source line 2214
///
// Rust source line 2215
/// Useful for submitting issues on GitHub when encountering a bug that
// Rust source line 2216
/// prevents Zed from starting, so you can't run `zed: copy system specs to
// Rust source line 2217
/// clipboard`
// Rust source line 2221
/// Used for recording minidumps on crashes by having Zed run a separate
// Rust source line 2222
/// process communicating over a socket.
// Rust source line 2226
/// Run zed in the foreground, only used on Windows, to match the behavior on macOS.
// Rust source line 2232
/// The dock action to perform. This is used on Windows only.
// Rust source line 2238
/// Used for SSH/Git password authentication, to remove the need for netcat as a dependency,
// Rust source line 2239
/// by having Zed act like netcat communicating over a Unix socket.
// Rust source line 2248
/// Output current environment variables as JSON to stdout
// Rust source line 2252
/// Record an ETW trace. Must be run as administrator.
// Rust source line 2257
/// The PID of the Zed process to trace for heap analysis.
// Rust source line 2262
/// Unix socket path for IPC with the parent Zed process.
// Rust source line 2368
/// Spawns a background task to load the user themes from the themes directory.
// Rust source line 2420
/// Spawns a background task to watch the themes directory for changes.
// Rust source line 2466
// add subdirectories since fs.watch is not recursive on Linux
