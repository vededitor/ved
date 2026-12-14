// SPDX-License-Identifier: GPL-3.0-or-later
module languageconfig

// Original production comments retained for source traceability.
// Rust line 9
/// Controls the soft-wrapping behavior in the editor.

// Rust line 13
/// Prefer a single line generally, unless an overly long line is encountered.

// Rust line 15
/// Deprecated: use None instead. Left to avoid breaking existing users' configs.

// Rust line 16
/// Prefer a single line generally, unless an overly long line is encountered.

// Rust line 18
/// Soft wrap lines that exceed the editor width.

// Rust line 20
/// Soft wrap line at the preferred line length or the editor width (whichever is smaller).

// Rust line 25
/// Top-level configuration for a language, typically loaded from a `config.toml`

// Rust line 26
/// shipped alongside the grammar.

// Rust line 29
/// Human-readable name of the language.

// Rust line 31
/// The name of this language for a Markdown code fence block

// Rust line 33
/// Alternative language names that Jupyter kernels may report for this language.

// Rust line 34
/// Used when a kernel's `language` field differs from Zed's language name.

// Rust line 35
/// For example, the Nu extension would set this to `["nushell"]`.

// Rust line 38
// The name of the grammar in a WASM bundle (experimental).

// Rust line 40
/// The criteria for matching this language to a given file.

// Rust line 43
/// List of bracket types in a language.

// Rust line 46
/// If set to true, auto indentation uses last non empty line to determine

// Rust line 47
/// the indentation level for a new line.

// Rust line 50
// Whether indentation of pasted content should be adjusted based on the context.

// Rust line 53
/// A regex that is used to determine whether the indentation level should be

// Rust line 54
/// increased in the following line.

// Rust line 58
/// A regex that is used to determine whether the indentation level should be

// Rust line 59
/// decreased in the following line.

// Rust line 63
/// A list of rules for decreasing indentation. Each rule pairs a regex with a set of valid

// Rust line 64
/// "block-starting" tokens. When a line matches a pattern, its indentation is aligned with

// Rust line 65
/// the most recent line that began with a corresponding token. This enables context-aware

// Rust line 66
/// outdenting, like aligning an `else` with its `if`.

// Rust line 69
/// A list of characters that trigger the automatic insertion of a closing

// Rust line 70
/// bracket when they immediately precede the point where an opening

// Rust line 71
/// bracket is inserted.

// Rust line 74
/// A placeholder used internally by Semantic Index.

// Rust line 77
/// A line comment string that is inserted in e.g. `toggle comments` action.

// Rust line 78
/// A language can have multiple flavours of line comments. All of the provided line comments are

// Rust line 79
/// used for comment continuations on the next line, but only the first one is used for Editor::ToggleComments.

// Rust line 82
/// Delimiters and configuration for recognizing and formatting block comments.

// Rust line 85
/// Delimiters and configuration for recognizing and formatting documentation comments.

// Rust line 88
/// List markers that are inserted unchanged on newline (e.g., `- `, `* `, `+ `).

// Rust line 91
/// Configuration for ordered lists with auto-incrementing numbers on newline (e.g., `1. ` becomes `2. `).

// Rust line 94
/// Configuration for task lists where multiple markers map to a single continuation prefix (e.g., `- [x] ` continues as `- [ ] `).

// Rust line 97
/// A list of additional regex patterns that should be treated as prefixes

// Rust line 98
/// for creating boundaries during rewrapping, ensuring content from one

// Rust line 99
/// prefixed section doesn't merge with another (e.g., markdown list items).

// Rust line 100
/// By default, Zed treats as paragraph and comment prefixes as boundaries.

// Rust line 104
/// A list of language servers that are allowed to run on subranges of a given language.

// Rust line 109
/// A list of characters that Zed should treat as word characters for the

// Rust line 110
/// purpose of features that operate on word boundaries, like 'move to next word end'

// Rust line 111
/// or a whole-word search in buffer search.

// Rust line 114
/// Whether to indent lines using tab characters, as opposed to multiple

// Rust line 115
/// spaces.

// Rust line 118
/// How many columns a tab should occupy.

// Rust line 122
/// How to soft-wrap long lines of text.

// Rust line 125
/// When set, selections can be wrapped using prefix/suffix pairs on both sides.

// Rust line 128
/// The name of a Prettier parser that will be used for this language when no file path is available.

// Rust line 129
/// If there's a parser name in the language settings, that will be used instead.

// Rust line 132
/// If true, this language is only for syntax highlighting via an injection into other

// Rust line 133
/// languages, but should not appear to the user as a distinct language.

// Rust line 136
/// If configured, this language contains JSX style tags, and should support auto-closing of those tags.

// Rust line 139
/// A list of characters that Zed should treat as word characters for completion queries.

// Rust line 142
/// A list of characters that Zed should treat as word characters for linked edit operations.

// Rust line 145
/// A list of preferred debuggers for this language.

// Rust line 213
/// Configuration for continuing ordered lists with auto-incrementing numbers.

// Rust line 216
/// A regex pattern with a capture group for the number portion (e.g., `(\\d+)\\. `).

// Rust line 218
/// A format string where `{1}` is replaced with the incremented number (e.g., `{1}. `).

// Rust line 222
/// Configuration for continuing task lists on newline.

// Rust line 225
/// The list markers to match (e.g., `- [ ] `, `- [x] `).

// Rust line 227
/// The marker to insert when continuing the list on a new line (e.g., `- [ ] `).

// Rust line 233
/// Given a list of `LanguageConfig`'s, the language of a file can be determined based on the path extension matching any of the `path_suffixes`.

// Rust line 236
/// A regex pattern that determines whether the language should be assigned to a file or not.

// Rust line 244
/// Alternative names for this language used in vim/emacs modelines.

// Rust line 245
/// These are matched case-insensitively against the `mode` (emacs) or

// Rust line 246
/// `filetype`/`ft` (vim) specified in the modeline.

// Rust line 282
/// The configuration for JSX tag auto-closing.

// Rust line 285
/// The name of the node for a opening tag

// Rust line 287
/// The name of the node for an closing tag

// Rust line 289
/// The name of the node for a complete element with children for open and close tags

// Rust line 291
/// The name of the node found within both opening and closing

// Rust line 292
/// tags that describes the tag name

// Rust line 294
/// Alternate Node names for tag names.

// Rust line 295
/// Specifically needed as TSX represents the name in `<Foo.Bar>`

// Rust line 296
/// as `member_expression` rather than `identifier` as usual

// Rust line 299
/// Some grammars are smart enough to detect a closing tag

// Rust line 300
/// that is not valid i.e. doesn't match it's corresponding

// Rust line 301
/// opening tag or does not have a corresponding opening tag

// Rust line 302
/// This should be set to the name of the node for invalid

// Rust line 303
/// closing tags if the grammar contains such a node, otherwise

// Rust line 304
/// detecting already closed tags will not work properly

// Rust line 307
/// See above for erroneous_close_tag_node_name for details

// Rust line 308
/// This should be set if the node used for the tag name

// Rust line 309
/// within erroneous closing tags is different from the

// Rust line 310
/// normal tag name node name

// Rust line 315
/// The configuration for block comments for this language.

// Rust line 318
/// A start tag of block comment.

// Rust line 320
/// A end tag of block comment.

// Rust line 322
/// A character to add as a prefix when a new line is added to a block comment.

// Rust line 324
/// A indent to add for prefix and end line upon new line.

// Rust line 411
/// Configuration of handling bracket pairs for a given language.

// Rust line 412
///

// Rust line 413
/// This struct includes settings for defining which pairs of characters are considered brackets and

// Rust line 414
/// also specifies any language-specific scopes where these pairs should be ignored for bracket matching purposes.

// Rust line 418
/// A list of character pairs that should be treated as brackets in the context of a given language.

// Rust line 420
/// A list of tree-sitter scopes for which a given bracket should not be active.

// Rust line 421
/// N-th entry in `[Self::disabled_scopes_by_bracket_ix]` contains a list of disabled scopes for an n-th entry in `[Self::pairs]`

// Rust line 457
/// Describes a single bracket pair and how an editor should react to e.g. inserting

// Rust line 458
/// an opening bracket or to a newline character insertion in between `start` and `end` characters.

// Rust line 461
/// Starting substring for a bracket.

// Rust line 463
/// Ending substring for a bracket.

// Rust line 465
/// True if `end` should be automatically inserted right after `start` characters.

// Rust line 467
/// True if selected text should be surrounded by `start` and `end` characters.

// Rust line 470
/// True if an extra newline should be inserted while the cursor is in the middle

// Rust line 471
/// of that bracket pair.

// Rust line 477
/// Opening token split into a prefix and suffix. The first caret goes

// Rust line 478
/// after the prefix (i.e., between prefix and suffix).

// Rust line 481
/// Closing token split into a prefix and suffix. The second caret goes

// Rust line 482
/// after the prefix (i.e., between prefix and suffix).
