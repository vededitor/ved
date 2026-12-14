// SPDX-License-Identifier: GPL-3.0-or-later
module htmlminifier

// Original production commentary retained verbatim from the pinned Rust source.
// Rust source line 25
/// Creates a new `Minifier` instance.

// Rust source line 35
/// Minifies the given reader input.

// Rust source line 36
///

// Rust source line 37
/// # Errors

// Rust source line 38
///

// Rust source line 39
/// Will return `Err` if unable to write to the output writer.

// Rust source line 54
// Check if whitespace collapsing disabled

// Rust source line 62
// Check if parent is whitespace preserving element or contains code (<script>, <style>)

// Rust source line 84
// Early exit if empty to forego expensive trim logic

// Rust source line 99
// Second empty check after trimming whitespace

// Rust source line 101
// replace \n, \r to ' '

// Rust source line 163
// Blocks of whitespace are skipped

// Rust source line 189
/// Determines if start and end tags can be omitted.

// Rust source line 190
/// Whitespace rules are ignored if `collapse_whitespace` is enabled.

// Rust source line 201
// The end tag may be omitted if the <html> element is not immediately followed by a comment.

// Rust source line 203
// The start tag may be omitted if the first thing inside the <html> element is not a comment.

// Rust source line 210
// The end tag may be omitted if the first thing following the <head> element is not a space character or a comment.

// Rust source line 227
// The start tag may be omitted if the first thing inside the <head> element is an element.

// Rust source line 251
// The start tag may be omitted if the first thing inside it is not a space character, comment, <script> element or <style> element.

// Rust source line 272
// The end tag may be omitted if the <body> element has contents or has a start tag, and is not immediately followed by a comment.

// Rust source line 315
// TODO: comprehensive handling of optional end element rules

// Rust source line 429
/// Efficiently writes blocks of content, e.g. a string with no collapsed

// Rust source line 430
/// whitespace would result in a single write.

// Rust source line 449
// ASCII whitespace = 1 byte

// Rust source line 473
// Reserved characters are 1 byte

// Rust source line 497
/// Determine whether to trim whitespace.

// Rust source line 498
/// Uses naive HTML5 whitespace collapsing rules.
