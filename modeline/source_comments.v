// SPDX-License-Identifier: GPL-3.0-or-later
module modeline

// Rust source line 4
/// The settings extracted from an emacs/vim modelines.

// Rust source line 5
///

// Rust source line 6
/// The parsing tries to best match the modeline directives and

// Rust source line 7
/// variables to Zed, matching LanguageSettings fields.

// Rust source line 8
/// The mode mapping is done later thanks to the LanguageRegistry.

// Rust source line 9
///

// Rust source line 10
/// It is not exhaustive, but covers the most common settings.

// Rust source line 13
/// The emacs mode or vim filetype.

// Rust source line 15
/// How many columns a tab should occupy.

// Rust source line 17
/// Whether to indent lines using tab characters, as opposed to multiple

// Rust source line 18
/// spaces.

// Rust source line 20
/// The number of bytes that comprise the indentation.

// Rust source line 22
/// Whether to auto-indent lines.

// Rust source line 24
/// The column at which to soft-wrap lines.

// Rust source line 26
/// Whether to ensure a final newline at the end of the file.

// Rust source line 28
/// Whether to show trailing whitespace on the editor.

// Rust source line 31
/// Emacs modeline variables that were parsed but not mapped to Zed settings.

// Rust source line 32
/// Stored as (variable-name, value) pairs.

// Rust source line 34
/// Vim modeline options that were parsed but not mapped to Zed settings.

// Rust source line 35
/// Stored as (option-name, value) pairs.

// Rust source line 45
/// Parse modelines from file content.

// Rust source line 46
///

// Rust source line 47
/// Supports:

// Rust source line 48
/// - Emacs modelines: -*- mode: rust; tab-width: 4; indent-tabs-mode: nil; -*- and "Local Variables"

// Rust source line 49
/// - Vim modelines: vim: set ft=rust ts=4 sw=4 et:

// Rust source line 55
// Parse Emacs Local Variables in last lines

// Rust source line 58
// Also check for vim modelines in last lines if we don't have settings yet

// Rust source line 69
// if emacs is set, do not check for vim modelines

// Rust source line 81
/// Parse Emacs-style modelines

// Rust source line 82
/// Format: -*- mode: rust; tab-width: 4; indent-tabs-mode: nil; -*-

// Rust source line 83
/// See Emacs (set-auto-mode)

// Rust source line 96
/// Parse Emacs-style Local Variables block

// Rust source line 97
///

// Rust source line 98
/// Emacs supports a "Local Variables" block at the end of files:

// Rust source line 99
/// ```text

// Rust source line 100
/// /* Local Variables: */

// Rust source line 101
/// /* mode: c */

// Rust source line 102
/// /* tab-width: 4 */

// Rust source line 103
/// /* End: */

// Rust source line 104
/// ```

// Rust source line 105
///

// Rust source line 106
/// Emacs related code is hack-local-variables--find-variables in

// Rust source line 107
/// https://cgit.git.savannah.gnu.org/cgit/emacs.git/tree/lisp/files.el#n4346

// Rust source line 197
// Handle bare mode specification (e.g., -*- rust -*-)

// Rust source line 208
// Vim requires whitespace before the `{vi:|vim:|ex:}` marker. As an exception,

// Rust source line 209
// `vi:` and `vim:` may also appear at the start of a line, but `ex:` may not as

// Rust source line 210
// Vim ignores a leading `ex:` since it could be short for `example:`.

// Rust source line 213
// Second form: [text{white}]{vi:|vim:|Vim:|ex:}[white]se[t] {options}:[text]

// Rust source line 214
// Allow escaped colons in options: match non-colon chars or backslash followed by any char

// Rust source line 216
// First form: [text{white}]{vi:|vim:|ex:}[white]{options}

// Rust source line 224
/// Parse Vim-style modelines

// Rust source line 225
/// Supports both forms:

// Rust source line 226
/// 1. First form: vi:noai:sw=3 ts=6

// Rust source line 227
/// 2. Second form: vim: set ft=rust ts=4 sw=4 et:

// Rust source line 267
// Each colon part might contain space-separated options

// Rust source line 316
// Ignore the "set" keyword itself
