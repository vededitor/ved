module zedcli

// Original Rust comments preserved verbatim.
// source:68
/// Wait for all of the given paths to be opened/closed before exiting.
// source:69
///
// source:70
/// When opening a directory, waits until the created window is closed.
// source:73
/// Add files to the currently open workspace
// source:76
/// Create a new workspace
// source:79
/// Reuse an existing window, replacing its workspace
// source:82
/// Open in existing Zed window
// source:85
/// Use the classic open behavior: new window for directories, reuse for files
// source:88
/// Sets a custom directory for all user data (e.g., database, extensions, logs).
// source:89
/// This overrides the default platform-specific data directory location:
// source:98
/// The paths to open in Zed (space-separated).
// source:99
///
// source:100
/// Use `path:line:column` syntax to open a file at the given line and column.
// source:103
/// Print Zed's version and the app path.
// source:106
/// Run zed in the foreground (useful for debugging)
// source:109
/// Custom path to Zed.app or the zed binary
// source:112
/// Run zed in dev-server mode
// source:115
/// The username and WSL distribution to use when opening paths. If not specified,
// source:116
/// Zed will attempt to open the paths directly.
// source:117
///
// source:118
/// The username is optional, and if not specified, the default user for the distribution
// source:119
/// will be used.
// source:120
///
// source:121
/// Example: `me@Ubuntu` or `Ubuntu`.
// source:122
///
// source:123
/// WARN: You should not fill in this field by hand.
// source:127
/// Not supported in Zed CLI, only supported on Zed binary
// source:128
/// Will attempt to give the correct command to run
// source:131
/// Print a JSON snapshot of the running Zed's GPUI and platform state
// source:132
/// (windows, displays, frame scheduling, cursor), for debugging.
// source:135
/// Open the project in a dev container.
// source:136
///
// source:137
/// Automatically triggers "Reopen in Dev Container" if a `.devcontainer/`
// source:138
/// configuration is found in the project directory.
// source:141
/// Pairs of file paths to diff. Can be specified multiple times.
// source:142
/// When directories are provided, recurses into them and shows all changed files in a single multi-diff view.
// source:145
/// Generate shell completions for Zed
// source:148
/// Uninstall Zed from user system
// source:156
/// Used for SSH/Git password authentication, to remove the need for netcat as a dependency,
// source:157
/// by having Zed act like netcat communicating over a Unix socket.
// source:162
/// Returns whether a `--diff` argument refers to an existing path, allowing a
// source:163
/// trailing `:line:column` suffix (parsed later by the Zed side, matching how
// source:164
/// regular `zed path:line:column` arguments are handled).
// source:448
// Exit flatpak sandbox if needed
// source:455
// Intercept version designators
// source:458
// When the first argument is a name of a release channel, we're going to spawn off the CLI of that version, with trailing args passed along.
// source:466
// Must happen before clap — SSH invokes cli.exe directly as SSH_ASKPASS
// source:467
// and passes the socket path via env var to avoid argument parsing.
// source:475
// `zed --askpass` Makes zed operate in nc/netcat mode for use with askpass
// source:481
// Set custom data directory before any path operations
// source:567
// On Linux, the desktop entry uses `cli` to spawn `zed`.
// source:568
// We need to handle env vars correctly since std::env::vars() may not contain
// source:569
// project-specific vars (e.g. those set by direnv).
// source:570
// By setting env to None here, the LSP will use worktree env vars instead,
// source:571
// which is what we want.
// source:581
// On Windows, by default, a child process inherits a copy of the environment block of the parent process.
// source:582
// So we don't need to pass env vars explicitly.
// source:601
// Check if any diff paths are directories to determine diff_all mode
// source:621
// Prevent automatic cleanup of temp directories containing empty stub files
// source:622
// for directory diffs. The CLI process may exit before Zed has read these
// source:623
// files (e.g., when RPC-ing into an already-running instance). The files
// source:624
// live in the OS temp directory and will be cleaned up on reboot.
// source:802
// not implemented for bsd, windows. Could be, but isn't yet
// source:807
/// Shows an interactive prompt asking the user to choose the default open
// source:808
/// behavior for `zed <path>`. Returns `None` if the prompt cannot be shown
// source:809
/// (e.g. stdin is not a terminal) or the user cancels.
// source:873
// libexec is the standard, lib/zed is for Arch (and other non-libexec distros),
// source:874
// ./zed is for the target directory in development builds.
// source:969
// if exec succeeded, we never get here.
// source:1007
// Positional paths consume all following arguments, so launcher options must precede them.
// source:1016
/// Adds bundled libraries to LD_LIBRARY_PATH if running under flatpak
// source:1031
/// Restarts outside of the sandbox if currently running within it
// source:1241
// ../Zed.exe is the standard, lib/zed is for MSYS2, ./zed.exe is for the target
// source:1242
// directory in development builds.
// source:1360
// equivalent to: open zed-cli:... -a /Applications/Zed\ Preview.app
