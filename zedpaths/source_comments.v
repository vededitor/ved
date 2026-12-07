module zedpaths

// Exact production comments retained from crates/paths/src/paths.rs.
// Rust line 1
// //! Paths to locations used by Zed.
// Rust line 11
// /// A default editorconfig file name to use when resolving project settings.
// Rust line 14
// /// The application name, used to derive platform-specific data, config, cache,
// Rust line 15
// /// and state directory paths.
// Rust line 16
// ///
// Rust line 17
// /// Forks should change this to avoid colliding with Zed's user data.
// Rust line 20
// /// Lowercased form of [`APP_NAME`], for use in XDG-style paths on
// Rust line 21
// /// Linux/FreeBSD and the macOS `~/.config` fallback.
// Rust line 49
// /// A custom data directory override, set only by `set_custom_data_dir`.
// Rust line 50
// /// This is used to override the default data directory location.
// Rust line 51
// /// The directory will be created if it doesn't exist when set.
// Rust line 54
// /// The resolved data directory, combining custom override or platform defaults.
// Rust line 55
// /// This is set once and cached for subsequent calls.
// Rust line 56
// /// On macOS, this is `~/Library/Application Support/Zed`.
// Rust line 57
// /// On Linux/FreeBSD, this is `$XDG_DATA_HOME/zed`.
// Rust line 58
// /// On Windows, this is `%LOCALAPPDATA%\Zed`.
// Rust line 61
// /// The resolved config directory, combining custom override or platform defaults.
// Rust line 62
// /// This is set once and cached for subsequent calls.
// Rust line 63
// /// On macOS, this is `~/.config/zed`.
// Rust line 64
// /// On Linux/FreeBSD, this is `$XDG_CONFIG_HOME/zed`.
// Rust line 65
// /// On Windows, this is `%APPDATA%\Zed`.
// Rust line 68
// /// Returns the relative path to the zed_server directory on the ssh host.
// Rust line 75
// // Remove this once 223 goes stable
// Rust line 76
// /// Returns the relative path to the zed_wsl_server directory on the wsl host.
// Rust line 83
// /// Sets a custom directory for all user data, overriding the default data directory.
// Rust line 84
// /// This function must be called before any other path operations that depend on the data directory.
// Rust line 85
// /// The directory's path will be canonicalized to an absolute path by a blocking FS operation.
// Rust line 86
// /// The directory will be created if it doesn't exist.
// Rust line 87
// ///
// Rust line 88
// /// # Arguments
// Rust line 89
// ///
// Rust line 90
// /// * `dir` - The path to use as the custom data directory. This will be used as the base
// Rust line 91
// ///   directory for all user data, including databases, extensions, and logs.
// Rust line 92
// ///
// Rust line 93
// /// # Returns
// Rust line 94
// ///
// Rust line 95
// /// A reference to the static `PathBuf` containing the custom data directory path.
// Rust line 96
// ///
// Rust line 97
// /// # Panics
// Rust line 98
// ///
// Rust line 99
// /// Panics if:
// Rust line 100
// /// * Called after the data directory has been initialized (e.g., via `data_dir` or `config_dir`)
// Rust line 101
// /// * The directory's path cannot be canonicalized to an absolute path
// Rust line 102
// /// * The directory cannot be created
// Rust line 113
// // On Windows, `canonicalize` produces extended-length paths prefixed
// Rust line 114
// // with `\\?\`. Strip that prefix so downstream consumers (e.g.
// Rust line 115
// // Node.js language servers) that receive derived paths as arguments
// Rust line 116
// // don't choke on the verbatim syntax.
// Rust line 121
// /// Returns the path to the configuration directory used by Zed.
// Rust line 143
// /// Returns the path to the data directory used by Zed.
// Rust line 164
// // Fallback
// Rust line 184
// // Windows
// Rust line 192
// /// Returns the path to the temp directory used by Zed.
// Rust line 221
// /// Returns the path to the hang traces directory.
// Rust line 227
// /// Returns the path to the logs directory.
// Rust line 239
// /// Returns the path to the Zed server directory on this SSH host.
// Rust line 245
// /// Returns the path to the `Zed.log` file.
// Rust line 251
// /// Returns the path to the `Zed.log.old` file.
// Rust line 257
// /// Returns the path to the database directory.
// Rust line 263
// /// Returns the path to the `settings.json` file.
// Rust line 269
// /// Returns the path to the global settings file.
// Rust line 275
// /// Returns the path to the `settings_backup.json` file.
// Rust line 281
// /// Returns the path to the `keymap.json` file.
// Rust line 287
// /// Returns the path to the `keymap_backup.json` file.
// Rust line 293
// /// Returns the path to the `tasks.json` file.
// Rust line 299
// /// Returns the path to the `debug.json` file.
// Rust line 305
// /// Returns the path to the user-global `AGENTS.md` file.
// Rust line 306
// ///
// Rust line 307
// /// This file holds personal agent instructions that apply to every project the
// Rust line 308
// /// user opens, and is loaded into the native Zed agent's system prompt.
// Rust line 314
// /// User-facing display form of the user-global `AGENTS.md` file path —
// Rust line 315
// /// i.e. what a human should see in messages and prompts, with the
// Rust line 316
// /// platform's native path separator and home/config directory shorthand.
// Rust line 317
// ///
// Rust line 318
// /// Windows doesn't recognize `~` as the home directory, so the env-var
// Rust line 319
// /// form (`%APPDATA%`) is used there instead. Note that this is the
// Rust line 320
// /// *typical* location: a user with `XDG_CONFIG_HOME` set or running in a
// Rust line 321
// /// Flatpak sandbox would see a different `agents_file()` at runtime than
// Rust line 322
// /// this displays. The display string trades that precision for
// Rust line 323
// /// readability in announcement copy.
// Rust line 331
// /// Returns the path to the extensions directory.
// Rust line 332
// ///
// Rust line 333
// /// This is where installed extensions are stored.
// Rust line 339
// /// Returns the path to the extensions directory.
// Rust line 340
// ///
// Rust line 341
// /// This is where installed extensions are stored on a remote.
// Rust line 347
// /// Returns the path to the extensions directory.
// Rust line 348
// ///
// Rust line 349
// /// This is where installed extensions are stored on a remote.
// Rust line 355
// /// Returns the path to the themes directory.
// Rust line 356
// ///
// Rust line 357
// /// This is where themes that are not provided by extensions are stored.
// Rust line 363
// /// Returns the path to the snippets directory.
// Rust line 369
// /// Returns the path to the contexts directory.
// Rust line 370
// ///
// Rust line 371
// /// This is where the prompts for use with the Assistant are stored.
// Rust line 383
// /// Returns the path to the prompt templates directory.
// Rust line 384
// ///
// Rust line 385
// /// This is where the prompt templates for core features can be overridden with templates.
// Rust line 386
// ///
// Rust line 387
// /// # Arguments
// Rust line 388
// ///
// Rust line 389
// /// * `dev_mode` - If true, assumes the current working directory is the Zed repository.
// Rust line 410
// /// Returns the path to the languages directory.
// Rust line 411
// ///
// Rust line 412
// /// This is where language servers are downloaded to for languages built-in to Zed.
// Rust line 418
// /// Returns the path to the debug adapters directory
// Rust line 419
// ///
// Rust line 420
// /// This is where debug adapters are downloaded to for DAPs that are built-in to Zed.
// Rust line 426
// /// Returns the path to the external agents directory
// Rust line 427
// ///
// Rust line 428
// /// This is where agent servers are downloaded to
// Rust line 434
// /// Returns the path to the Copilot directory.
// Rust line 440
// /// Returns the path to the default Prettier directory.
// Rust line 446
// /// Returns the path to the remote server binaries directory.
// Rust line 452
// /// Returns the relative path to a `.zed` folder within a project.
// Rust line 457
// /// Returns the relative path to a `.vscode` folder within a project.
// Rust line 462
// /// Returns the relative path to a `settings.json` file within a project.
// Rust line 469
// /// Returns the relative path to a `tasks.json` file within a project.
// Rust line 476
// /// Returns the relative path to a `.vscode/tasks.json` file within a project.
// Rust line 491
// /// Returns the relative path to a `debug.json` file within a project.
// Rust line 492
// /// .zed/debug.json
// Rust line 499
// /// Returns the relative path to a `.vscode/launch.json` file within a project.
// Rust line 518
// /// Returns candidate paths for the vscode user settings file
// Rust line 527
// /// Returns candidate paths for the cursor user settings file
// Rust line 537
// // https://github.com/microsoft/vscode/blob/23e7148cdb6d8a27f0109ff77e5b1e019f8da051/src/vs/platform/environment/node/userDataPath.ts#L45
