// SPDX-License-Identifier: GPL-3.0-or-later
module extensionmanifest

// Complete original production comment archive. Implementation comments use V names.
// Rust source line 22
// /// This is the old version of the extension manifest, from when it was `extension.json`.
// Rust source line 43
// /// The schema version of the [`ExtensionManifest`].
// Rust source line 55
// /// The latest schema version supported by Zed.
// Rust source line 63
// // TODO: We should change this to just always be a Vec<PathBuf> once we bump the
// Rust source line 64
// // extension.toml schema version to 2
// Rust source line 130
// /// Returns the set of features provided by the extension.
// Rust source line 251
// /// Deprecated in favor of `languages`.
// Rust source line 254
// /// The list of languages this language server should work with.
// Rust source line 261
// /// Languages (from `languages`) for which this language server is not started
// Rust source line 262
// /// unless the user explicitly lists it in their `language_servers` setting.
// Rust source line 268
// /// Returns the list of languages for the language server.
// Rust source line 269
// ///
// Rust source line 270
// /// Prefer this over accessing the `language` or `languages` fields directly,
// Rust source line 271
// /// as we currently support both.
// Rust source line 272
// ///
// Rust source line 273
// /// We can replace this with just field access for the `languages` field once
// Rust source line 274
// /// we have removed `language`.
// Rust source line 284
// /// Returns the languages for which the language server is disabled by default.
// Rust source line 289
// /// Returns whether the language server should only be started for the given
// Rust source line 290
// /// language when the user explicitly enables it.
// Rust source line 313
// /// Manifest entry for a language model provider.
// Rust source line 316
// /// Display name for the provider.
// Rust source line 318
// /// Path to an SVG icon file relative to the extension root (e.g., "icons/provider.svg").
// Rust source line 353
// /// Fills in the parts of the manifest that are derived from the extension's
// Rust source line 354
// /// directory layout (languages, themes, icon themes, snippets, library kind).
// Rust source line 360
// // For legacy extensions on the v0 schema (aka, using `extension.json`), clear out any existing
// Rust source line 361
// // contents of the computed fields, since we don't care what the existing values are.
// Rust source line 439
// // For legacy extensions on the v0 schema (aka, using `extension.json`), we want to populate the grammars in
// Rust source line 440
// // the manifest using the contents of the `grammars` directory.
// Rust source line 710
// /// Requirements for the manifest format of the next schema version.
// Rust source line 711
// ///
// Rust source line 712
// /// These are skipped while [`SchemaVersion::CURRENT`] is below
// Rust source line 713
// /// `NEXT_SCHEMA_VERSION` and fail once it is bumped, until the manifest
// Rust source line 714
// /// format has been migrated.
