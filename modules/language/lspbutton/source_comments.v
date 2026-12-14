// SPDX-License-Identifier: GPL-3.0-or-later
module lspbutton

// Complete comment ledger for the production source; wording is preserved.
// Rust L37: / Toggles the language server tool menu.
// Rust L511:  Check if this server is associated with this path
// Rust L777: / Drop all id-keyed state for a server that has been removed (stopped or
// Rust L778: / reaching end-of-life via restart). `binary_statuses` is intentionally
// Rust L779: / preserved — it is keyed by name and shared across restart cycles to
// Rust L780: / drive the "Downloading… → Starting…" status UX.
// Rust L967:  TODO `LspStore` is global and reports status from all language servers, even from the other windows.
