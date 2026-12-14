// SPDX-License-Identifier: GPL-3.0-or-later
module languagecore

// Original source commentary, retained with coordinates for the translation map.
// Rust line 1: //! The `language` crate provides a large chunk of Zed's language-related
// Rust line 2: //! features (the other big contributors being project and lsp crates that revolve around LSP features).
// Rust line 3: //! Namely, this crate:
// Rust line 4: //! - Provides [`Language`], [`Grammar`] and [`LanguageRegistry`] types that
// Rust line 5: //!   use Tree-sitter to provide syntax highlighting to the editor; note though that `language` doesn't perform the highlighting by itself. It only maps ranges in a buffer to colors. Treesitter is also used for buffer outlines (lists of symbols in a buffer)
// Rust line 6: //! - Exposes [`LanguageConfig`] that describes how constructs (like brackets or line comments) should be handled by the editor for a source file of a particular language.
// Rust line 7: //!
// Rust line 8: //! Notably we do *not* assign a single language to a single file; in real world a single file can consist of multiple programming languages - HTML is a good example of that - and `language` crate tends to reflect that status quo in its API.
// Rust line 150: // Tree-sitter auto-resets the parser at the end of a successful parse,
// Rust line 151: // but the cancellation paths (progress callback returning `Break`,
// Rust line 152: // cancelled balancing) leave outstanding state on the parser. The next
// Rust line 153: // call to `parse_with_options` would then *resume* that cancelled parse
// Rust line 154: // instead of starting fresh.
// Rust line 174: /// A shared grammar for plain text, exposed for reuse by downstream crates.
// Rust line 299: /// Commands that the client (editor) handles locally rather than forwarding
// Rust line 300: /// to the language server. Servers embed these in code lens and code action
// Rust line 301: /// responses when they want the editor to perform a well-known UI action.
// Rust line 304: /// Open a location list (references panel / peek view).
// Rust line 306: /// Schedule a task from an LSP command's arguments.
// Rust line 316: /// Context provided to LSP adapters when a user responds to a ShowMessageRequest prompt.
// Rust line 317: /// This allows adapters to intercept preference selections (like "Always" or "Never")
// Rust line 318: /// and potentially persist them to Zed's settings.
// Rust line 321: /// The original message shown to the user
// Rust line 323: /// The action (button) the user selected
// Rust line 336: /// Represents a Language Server, with certain cached sync properties.
// Rust line 337: /// Uses [`LspAdapter`] under the hood, but calls all 'static' methods
// Rust line 338: /// once at startup, and caches the results.
// Rust line 386: /// Returns whether the language server only starts for the given language
// Rust line 387: /// when it is explicitly listed in the `language_servers` setting.
// Rust line 497: /// [`LspAdapterDelegate`] allows [`LspAdapter]` implementations to interface with the application
// Rust line 498: // e.g. to display a notification or fetch data from the web.
// Rust line 528: /// When processing new `lsp::PublishDiagnosticsParams` diagnostics, whether to retain previous one(s) or not.
// Rust line 533: /// Whether to underline a given diagnostic or not, when rendering in the editor.
// Rust line 534: ///
// Rust line 535: /// https://microsoft.github.io/language-server-protocol/specifications/lsp/3.17/specification/#diagnosticTag
// Rust line 536: /// states that
// Rust line 537: /// > Clients are allowed to render diagnostics with this tag faded out instead of having an error squiggle.
// Rust line 538: /// for the unnecessary diagnostics, so do not underline them.
// Rust line 543: /// Post-processes completions provided by the language server.
// Rust line 598: /// Returns initialization options that are going to be sent to a LSP server as a part of [`lsp::InitializeParams`]
// Rust line 607: /// Returns the JSON schema of the initialization_options for the language server.
// Rust line 617: /// Returns the JSON schema of the settings for the language server.
// Rust line 618: /// This corresponds to the `settings` field in `LspSettings`, which is used
// Rust line 619: /// to respond to `workspace/configuration` requests from the language server.
// Rust line 656: /// Returns a list of code actions supported by a given LspAdapter
// Rust line 673: /// Whether the `...` wildcard in the `language_servers` setting excludes this
// Rust line 674: /// language server for the given language, so that it only starts when
// Rust line 675: /// listed explicitly.
// Rust line 680: /// Support custom initialize params.
// Rust line 698: /// Method only implemented by the default JSON language server adapter.
// Rust line 699: /// Used to provide dynamic reloading of the JSON schemas used to
// Rust line 700: /// provide autocompletion and diagnostics in Zed setting and keybind
// Rust line 701: /// files
// Rust line 706: /// True for the extension adapter and false otherwise.
// Rust line 711: /// Called when a user responds to a ShowMessageRequest from this language server.
// Rust line 712: /// This allows adapters to intercept preference selections (like "Always" or "Never")
// Rust line 713: /// for settings that should be persisted to Zed's settings file.
// Rust line 830: // First we check whether the adapter can give us a user-installed binary.
// Rust line 831: // If so, we do *not* want to cache that, because each worktree might give us a different
// Rust line 832: // binary:
// Rust line 833: //
// Rust line 834: //      worktree 1: user-installed at `.bin/gopls`
// Rust line 835: //      worktree 2: user-installed at `~/bin/gopls`
// Rust line 836: //      worktree 3: no gopls found in PATH -> fallback to Zed installation
// Rust line 837: //
// Rust line 838: // We only want to cache when we fall back to the global one,
// Rust line 839: // because we don't want to download and overwrite our global one
// Rust line 840: // for each worktree we might have open.
// Rust line 928: /// Represents a language for the given range. Some languages (e.g. HTML)
// Rust line 929: /// interleave several languages together, thus a single buffer might actually contain
// Rust line 930: /// several nested scopes.
// Rust line 1317: /// Returns line prefix that is inserted in e.g. line continuations or
// Rust line 1318: /// in `toggle comments` action.
// Rust line 1327: /// Config for block comments for this language.
// Rust line 1335: /// Config for documentation-style block comments for this language.
// Rust line 1340: /// Returns list markers that are inserted unchanged on newline (e.g., `- `, `* `, `+ `).
// Rust line 1345: /// Returns configuration for ordered lists with auto-incrementing numbers (e.g., `1. ` becomes `2. `).
// Rust line 1350: /// Returns configuration for task list continuation, if any (e.g., `- [x] ` continues as `- [ ] `).
// Rust line 1355: /// Returns additional regex patterns that act as prefix markers for creating
// Rust line 1356: /// boundaries during rewrapping.
// Rust line 1357: ///
// Rust line 1358: /// By default, Zed treats as paragraph and comment prefixes as boundaries.
// Rust line 1363: /// Returns a list of language-specific word characters.
// Rust line 1364: ///
// Rust line 1365: /// By default, Zed treats alphanumeric characters (and '_') as word characters for
// Rust line 1366: /// the purpose of actions like 'move to next word end` or whole-word search.
// Rust line 1367: /// It additionally accounts for language's additional word characters.
// Rust line 1375: /// Returns a list of language-specific characters that are considered part of
// Rust line 1376: /// a completion query.
// Rust line 1385: /// Returns a list of language-specific characters that are considered part of
// Rust line 1386: /// identifiers during linked editing operations.
// Rust line 1394: /// Returns whether to prefer snippet `label` over `new_text` to replace text when
// Rust line 1395: /// completion is accepted.
// Rust line 1396: ///
// Rust line 1397: /// In cases like when cursor is in string or renaming existing function,
// Rust line 1398: /// you don't want to expand function signature instead just want function name
// Rust line 1399: /// to replace existing one.
// Rust line 1406: /// Returns a list of bracket pairs for a given language with an additional
// Rust line 1407: /// piece of information about whether the particular bracket pair is currently active for a given language.
// Rust line 1784: // We debug instead of warn so that this is not logged by default unless explicitly requested.
// Rust line 1785: // Using warn would write to the log file, and since we receive an enormous amount of
// Rust line 1786: // range_from_lsp calls (especially during completions), that can hang the main thread.
// Rust line 1787: //
// Rust line 1788: // See issue #36223.
