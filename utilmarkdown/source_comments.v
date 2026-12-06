module utilmarkdown

// Original production comments; implementations translate their rules in markdown.v.
// Rust source line 3
/// Generates a URL-friendly slug from heading text (e.g. "Hello World" → "hello-world").

// Rust source line 19
/// Returns true if the URL starts with a URI scheme (RFC 3986 §3.1).

// Rust source line 37
/// Splits a relative URL into its path and `#fragment` parts.

// Rust source line 38
/// Absolute URLs are returned as-is with no fragment.

// Rust source line 77
/// Indicates that the wrapped `String` is markdown text.

// Rust source line 87
/// Escapes markdown special characters in markdown text blocks. Markdown code blocks follow

// Rust source line 88
/// different rules and `MarkdownInlineCode` or `MarkdownCodeBlock` should be used in that case.

// Rust source line 89
///

// Rust source line 90
/// Also escapes the following markdown extensions:

// Rust source line 91
///

// Rust source line 92
/// * `^` for superscripts

// Rust source line 93
/// * `$` for inline math

// Rust source line 94
/// * `~` for strikethrough

// Rust source line 95
///

// Rust source line 96
/// Escape of some characters is unnecessary, because while they are involved in markdown syntax,

// Rust source line 97
/// the other characters involved are escaped:

// Rust source line 98
///

// Rust source line 99
/// * `!`, `]`, `(`, and `)` are used in link syntax, but `[` is escaped so these are parsed as

// Rust source line 100
///   plaintext.

// Rust source line 101
///

// Rust source line 102
/// * `;` is used in HTML entity syntax, but `&` is escaped, so they are parsed as plaintext.

// Rust source line 103
///

// Rust source line 104
/// TODO: There is one escape this doesn't do currently. Period after numbers at the start of the

// Rust source line 105
/// line (`[0-9]*\.`) should also be escaped to avoid it being interpreted as a list item.

// Rust source line 108
/// Implements `Display` to format markdown inline code (wrapped in backticks), handling code that

// Rust source line 109
/// contains backticks and spaces. All whitespace is treated as a single space character. For text

// Rust source line 110
/// that does not contain whitespace other than ' ', this escaping roundtrips through

// Rust source line 111
/// pulldown-cmark.

// Rust source line 112
///

// Rust source line 113
/// When used in tables, `|` should be escaped like `\|` in the text provided to this function.

// Rust source line 116
/// Implements `Display` to format markdown code blocks, wrapped in 3 or more backticks as needed.

// Rust source line 127
// Always escaped.

// Rust source line 129
// TODO: these only need to be escaped when they are the first non-whitespace

// Rust source line 130
// character of the line of a block. There should probably be both an `escape_block`

// Rust source line 131
// which does this and an `escape_inline` method which does not escape these.

// Rust source line 140
// Can include this char in the "unescaped" text since a

// Rust source line 141
// backslash was just emitted.

// Rust source line 144
// Escaped since `<` is used in opening HTML tags. `&lt;` is used since Markdown

// Rust source line 145
// supports HTML entities, and this allows the text to be used directly in HTML.

// Rust source line 156
// Escaped since `>` is used for blockquotes. `&gt;` is used since Markdown supports

// Rust source line 157
// HTML entities, and this allows the text to be used directly in HTML.

// Rust source line 184
// Apache License 2.0, same as this crate.

// Rust source line 185
//

// Rust source line 186
// Copied from `pulldown-cmark-to-cmark-20.0.0` with modifications:

// Rust source line 187
//

// Rust source line 188
// * Handling of all whitespace. pulldown-cmark-to-cmark is anticipating

// Rust source line 189
// `Code` events parsed by pulldown-cmark.

// Rust source line 190
//

// Rust source line 191
// https://github.com/Byron/pulldown-cmark-to-cmark/blob/3c850de2d3d1d79f19ca5f375e1089a653cf3ff7/src/lib.rs#L290

// Rust source line 207
// When inline code has leading and trailing ' ' characters, additional space is needed

// Rust source line 208
// to escape it, unless all characters are space.

// Rust source line 212
// More backticks are needed to delimit the inline code than the maximum number of

// Rust source line 213
// backticks in a consecutive run.

// Rust source line 216
// Space needed to separate backtick.

// Rust source line 217
// Space needed to escape inner space.

// Rust source line 218
// No space needed.

// Rust source line 234
// Copied from `pulldown-cmark-to-cmark-20.0.0` with changed names.

// Rust source line 235
// https://github.com/Byron/pulldown-cmark-to-cmark/blob/3c850de2d3d1d79f19ca5f375e1089a653cf3ff7/src/lib.rs#L1063

// Rust source line 236
// Apache License 2.0, same as this code.
