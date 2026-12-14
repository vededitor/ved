// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright Zed Industries, Inc. Original production comments retained verbatim.
module hyperlinks

// hyperlinks.rs:L173:C001
// // Treat "file://" IRIs like file paths to ensure

// hyperlinks.rs:L174:C002
// // that line numbers at the end of the path are

// hyperlinks.rs:L175:C003
// // handled correctly.

// hyperlinks.rs:L176:C004
// // Use Url::to_file_path() to properly handle Windows drive letters

// hyperlinks.rs:L177:C005
// // (e.g., file:///C:/path -> C:\path)

// hyperlinks.rs:L196:C006
// // Fallback: strip file:// prefix if URL parsing fails

// hyperlinks.rs:L219:C007
// // OSC 8 mandates that file:// URIs must be encoded as file://{host}{path}

// hyperlinks.rs:L220:C008
// // We need to skip the {host} part if it's set

// hyperlinks.rs:L243:C009
// // Count parentheses in the URL

// hyperlinks.rs:L253:C010
// // Remove trailing characters that shouldn't be at the end of URLs

// hyperlinks.rs:L256:C011
// // These may be part of a URL but not at the end. It's not that the spec

// hyperlinks.rs:L257:C012
// // doesn't allow them, but they are frequently used in plain text as delimiters

// hyperlinks.rs:L258:C013
// // where they're not meant to be part of the URL.

// hyperlinks.rs:L286:C014
// /// Returns the byte offset just past the first unbalanced `(` in `s`, or `None`

// hyperlinks.rs:L287:C015
// /// if all parentheses are balanced. Used to strip prefixes like `Update(` from

// hyperlinks.rs:L288:C016
// /// path matches while preserving balanced parens in filenames like `file(copy).txt`.

// hyperlinks.rs:L334:C017
// // This used to be: `let line = term.bounds_to_string(line_start, line_end)`, however, that

// hyperlinks.rs:L335:C018
// // api compresses tab characters into a single space, whereas we require a cell accurate

// hyperlinks.rs:L336:C019
// // string representation of the line. The below algorithm does this, but seems a bit odd.

// hyperlinks.rs:L337:C020
// // Maybe there is a clean api for doing this, but I couldn't find it.

// hyperlinks.rs:L383:C021
// // There does not appear to be an alacritty api that is

// hyperlinks.rs:L384:C022
// // "move to start of current wide char", so we have to do it ourselves.

// hyperlinks.rs:L447:C023
// // Strip prefix up to the first unbalanced `(` in the matched path.

// hyperlinks.rs:L448:C024
// // This handles delimiter parens like `Update(.claude/SKILL.md)` while

// hyperlinks.rs:L449:C025
// // preserving balanced parens in filenames like `file(copy).txt`.

// hyperlinks.rs:L450:C026
// // Analogous to `sanitize_url_punctuation` which strips unbalanced

// hyperlinks.rs:L451:C027
// // trailing `)` from URLs.

// hyperlinks.rs:L458:C028
// // No match, just skip.
