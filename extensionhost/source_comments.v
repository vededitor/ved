// SPDX-License-Identifier: GPL-3.0-or-later
module extensionhost

// Source comment ledger: crates/extension_host/src/extension_host.rs.
// V adaptation notes accompany the corresponding ownership/executor code.

// Rust source line 105
// Extensions that should no longer be loaded or downloaded.

// Rust source line 106
//

// Rust source line 107
// These snippets should no longer be downloaded or loaded, because their

// Rust source line 108
// functionality has been integrated into the core editor.

// Rust source line 116
// ACP

// Rust source line 129
// Returns the [`SchemaVersion`] range that is compatible with this version of Zed.

// Rust source line 134
// Returns whether the given extension version is compatible with this version of Zed.

// Rust source line 315
// Reloads all installed extensions.

// Rust source line 416
// The extensions store maintains an index file, which contains a complete

// Rust source line 417
// list of the installed extensions and the resources that they provide.

// Rust source line 418
// This index is loaded synchronously on startup.

// Rust source line 428
// Normally, there is no need to rebuild the index. But if the index file

// Rust source line 429
// is invalid or is out-of-date according to the filesystem mtimes, then

// Rust source line 430
// it must be asynchronously rebuilt.

// Rust source line 447
// Immediately load all of the extensions in the initial manifest. If the

// Rust source line 448
// index needs to be rebuild, then enqueue

// Rust source line 472
// Perform all extension loading in a single task to ensure that we

// Rust source line 473
// never attempt to simultaneously load/unload extensions from multiple

// Rust source line 474
// parallel tasks.

// Rust source line 511
// Watch the installed extensions directory for changes. Whenever changes are

// Rust source line 512
// detected, rebuild the extension index, and load/unload any extensions that

// Rust source line 513
// have been added, removed, or modified.

// Rust source line 569
// Returns the status of the extension, where outstanding operations take

// Rust source line 570
// precedence over the installed state.

// Rust source line 604
// Returns the names of themes provided by extensions.

// Rust source line 615
// Returns the path to the theme file within an extension, if there is an

// Rust source line 616
// extension that provides the theme.

// Rust source line 627
// Returns the names of icon themes provided by extensions.

// Rust source line 644
// Returns the path to the icon theme file within an extension, if there is

// Rust source line 645
// an extension that provides the icon theme.

// Rust source line 742
// Installs any extensions that should be included with Zed by default.

// Rust source line 743
//

// Rust source line 744
// This can be used to make certain functionality provided by extensions

// Rust source line 745
// available out-of-the-box.

// Rust source line 1079
// There's a race between wasm extension fully stopping and the directory removal.

// Rust source line 1080
// On Windows, it's impossible to remove a directory that has a process running in it.

// Rust source line 1256
// Updates the set of installed extensions.

// Rust source line 1257
//

// Rust source line 1258
// First, this unloads any themes, languages, or grammars that are

// Rust source line 1259
// no longer in the manifest, or whose files have changed on disk.

// Rust source line 1260
// Then it loads any themes, languages, or grammars that are newly

// Rust source line 1261
// added to the manifest, or whose files have changed on disk.

// Rust source line 1277
// Determine which extensions need to be loaded and unloaded, based

// Rust source line 1278
// on the changes to the manifest and the extensions that we know have been

// Rust source line 1279
// modified.

// Rust source line 1560
// Rejected re-additions are shadowed by a native language whose rules must survive.

// Rust source line 1629
// Load semantic token rules if present in the language directory.

// Rust source line 1648
// Register semantic token rules for newly loaded extension languages.

// Rust source line 1813
// TODO: distinguish dev extensions more explicitly, by the absence

// Rust source line 1814
// of a checksum file that we'll create when downloading normal extensions.
