// SPDX-License-Identifier: GPL-3.0-or-later
// Original production comments retained from crates/snippet/src/snippet.rs.
module snippetcore

// As specified in the LSP spec (`Grammar` section),

// backslashes can escape some characters:

// https://microsoft.github.io/language-server-protocol/specifications/lsp/3.17/specification/#snippet_syntax

// All escapable characters are 1 byte long:
