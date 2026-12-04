// SPDX-License-Identifier: GPL-3.0-or-later
// Complete production-comment ledger from the pinned source.
module vscodeimport

// Rust crates/settings/src/vscode_import.rs:105
// // If every placeholder is dropped during translation, keep Zed's

// Rust crates/settings/src/vscode_import.rs:106
// // default title behavior instead of importing a template that

// Rust crates/settings/src/vscode_import.rs:107
// // renders as nothing but whitespace.

// Rust crates/settings/src/vscode_import.rs:592
// // In VS Code, `editor.formatOnSaveMode` only applies when `editor.formatOnSave` is enabled.

// Rust crates/settings/src/vscode_import.rs:675
// // vscodes file association map is inverted from ours, so we flip the mapping before merging

// Rust crates/settings/src/vscode_import.rs:725
// // this just sets the binary name instead of a full path so it relies on path lookup

// Rust crates/settings/src/vscode_import.rs:726
// // resolving to the one you want

// Rust crates/settings/src/vscode_import.rs:753
// // note: we don't support envFile and type

// Rust crates/settings/src/vscode_import.rs:968
// // Older deprecated setting, might as well still support it:

// Rust crates/settings/src/vscode_import.rs:1005
// // zed does not support substitutions, so this can break env vars

// Rust crates/settings/src/vscode_import.rs:1011
// // TODO: handle arguments

// Rust crates/settings/src/vscode_import.rs:1084
// // workbench.editor.limit contains "enabled", "value", and "perEditorGroup"

// Rust crates/settings/src/vscode_import.rs:1085
// // our semantics match if those are set to true, some N, and true respectively.

// Rust crates/settings/src/vscode_import.rs:1086
// // we'll ignore "perEditorGroup" for now since we only support a global max

// Rust crates/settings/src/vscode_import.rs:1145
// // `files.watcherInclude` adds watch roots, not Git-ignore overrides

// Rust crates/settings/src/vscode_import.rs:1150
// // Zed cannot represent the writable exceptions in `files.readonlyExclude`

// Rust crates/settings/src/vscode_import.rs:1173
// // Zed reserves `...` for inheritance, not a literal path

// Rust crates/settings/src/vscode_import.rs:1193
// // Workspace owns the runtime template parser, so the VS Code importer keeps

// Rust crates/settings/src/vscode_import.rs:1194
// // its own small placeholder scan here instead of depending on that crate.

// Rust crates/settings/src/vscode_import.rs:1212
// // Keep VS Code alias support in the importer so native Zed settings

// Rust crates/settings/src/vscode_import.rs:1213
// // only expose the documented placeholder names.

// Rust crates/settings/src/vscode_import.rs:1219
// // VS Code's `${remoteName}` is a provider label such as `SSH`, while

// Rust crates/settings/src/vscode_import.rs:1220
// // Zed's `${remoteName}` resolves to the connection's name or host,

// Rust crates/settings/src/vscode_import.rs:1221
// // so the token is dropped rather than imported with mismatched

// Rust crates/settings/src/vscode_import.rs:1222
// // semantics.
