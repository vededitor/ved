// SPDX-License-Identifier: GPL-3.0-or-later
module useragentsmd

// //! User-global `AGENTS.md` support.
// //!
// //! Loads `~/.config/zed/AGENTS.md` (or the platform equivalent) into an
// //! in-memory global, watches the file for changes, and surfaces read errors
// //! through a caller-supplied notifier (so the host application can present
// //! them with the same UI it uses for settings/keymap errors).
// //!
// //! Empty or whitespace-only files are treated as "no user `AGENTS.md`".
// //! Read errors are also treated as "no user `AGENTS.md`" for the purpose of
// //! the system prompt, but the error itself is exposed via
// //! [`UserAgentsMdState::Error`] and forwarded to the notifier.
// //!
// //! The file is read in full, mirroring how project rules / repo `AGENTS.md`
// //! files are loaded by the native agent today.
// /// In-memory state of the user-global `AGENTS.md` file.
// /// The file is missing, empty, or whitespace-only.
// /// The file was loaded successfully; carries its trimmed contents.
// /// The file exists but could not be read; carries the error message.
// /// The trimmed `AGENTS.md` content, if the file was loaded successfully.
// /// The most recent read error, if the file exists but could not be read.
// /// Global wrapper that owns the current [`UserAgentsMdState`] plus the watcher
// /// task responsible for keeping it up to date.
// ///
// /// Holding the [`Task`] in a `_watcher` field (matching the
// /// `_settings_files_watcher` pattern in `SettingsStore`) ties the watcher's
// /// lifetime to the data it produces: replacing or removing the global cancels
// /// the watcher.
// /// Convenience accessor for the trimmed `AGENTS.md` content.
// /// Convenience accessor for the most recent read error.
// /// Initialize the user-global `AGENTS.md` watcher.
// ///
// /// Starts a background task that watches [`paths::agents_file`] for changes
// /// and updates the [`UserAgentsMd`] global accordingly. The `on_change`
// /// callback is invoked on the foreground thread whenever a new read completes,
// /// so callers can show or dismiss notifications matching the
// /// settings/keymap-error UI.
// ///
// /// Calling this more than once replaces the previous global, which drops the
// /// previous watcher task and cancels it.
// // Keep the file watcher task alive for as long as this task runs.
// // `watch_config_file` swallows file-open errors (it emits an empty
// // string when the file is missing or unreadable), so we probe the
// // path on each event to tell "missing / empty" apart from "exists but
// // failed to read". This mirrors how `settings.json` is watched, with
// // the extra probe being the only addition: settings.json doesn't need
// // to surface read errors because invalid JSON is reported separately,
// // but for AGENTS.md a raw read error is the only signal we get.
