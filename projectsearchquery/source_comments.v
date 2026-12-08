module projectsearchquery

// Original production comment tokens at pinned source locations.

// Rust source line 88
/// `replacement` with escape sequences resolved and capture references delimited, ready

// Rust source line 89
/// for `Captures::expand`. Only set for queries that are not `escaped`.

// Rust source line 107
/// Create a text query

// Rust source line 108
///

// Rust source line 109
/// If `match_full_paths` is true, include/exclude patterns will always be matched against fully qualified project paths beginning with a project root.

// Rust source line 110
/// If `match_full_paths` is false, patterns will be matched against worktree-relative paths.

// Rust source line 124
// AhoCorasickBuilder doesn't support case-insensitive search with unicode characters

// Rust source line 125
// Fallback to regex search as recommended by

// Rust source line 126
// https://docs.rs/aho-corasick/1.1/aho_corasick/struct.AhoCorasickBuilder.html#method.ascii_case_insensitive

// Rust source line 158
/// Create a regex query

// Rust source line 159
///

// Rust source line 160
/// If `match_full_paths` is true, include/exclude patterns will be matched against fully qualified project paths

// Rust source line 161
/// beginning with a project root name. If false, they will be matched against project-relative paths (which don't start

// Rust source line 162
/// with their respective project root).

// Rust source line 193
/// Create a regex query from a literal string, escaping any regex

// Rust source line 194
/// metacharacters so that the resulting query matches the literal text.

// Rust source line 195
///

// Rust source line 196
/// Unlike `regex`, the query stored on the resulting `SearchQuery` is the

// Rust source line 197
/// original unescaped text, so `as_str` returns what the user typed.

// Rust source line 278
/// Extracts case sensitivity settings from pattern items in the provided

// Rust source line 279
/// query and returns the same query, with the pattern items removed.

// Rust source line 280
///

// Rust source line 281
/// The following pattern modifiers are supported:

// Rust source line 282
///

// Rust source line 283
/// - `\c` (case_sensitive: false)

// Rust source line 284
/// - `\C` (case_sensitive: true)

// Rust source line 285
///

// Rust source line 286
/// If no pattern item were found, `None` will be returned.

// Rust source line 352
// search opened only don't need search remote

// Rust source line 363
// search opened only don't need search remote

// Rust source line 378
// Prepared here rather than in `replacement_for`, which runs for every hit.

// Rust source line 399
// Populate legacy fields for backwards compatibility

// Rust source line 438
/// Returns the replacement text for this `SearchQuery`.

// Rust source line 446
/// Expands `hit` against its line so lookaround assertions retain context.

// Rust source line 468
// The pattern is not guaranteed to match the whole line, for instance when

// Rust source line 469
// searching within a selection that starts or ends mid-line, so fall back to

// Rust source line 470
// matching the hit on its own.

// Rust source line 553
// Ensure that only one match per line is returned.

// Rust source line 554
// Match offsets are relative to `text`, so convert

// Rust source line 555
// them to buffer offsets before looking up the row,

// Rust source line 556
// otherwise we could end up marking rows before

// Rust source line 557
// `subrange` as seen.

// Rust source line 640
/// Check match full paths to determine whether you're required to pass a fully qualified

// Rust source line 641
/// project path (starts with a project root).

// Rust source line 697
/// Resolves the escape sequences supported in replacements and delimits capture references, so

// Rust source line 698
/// that `Captures::expand` can use the result for every hit as is.

// Rust source line 714
/// `fancy_regex` reads an unbraced capture reference up to the first character that is neither a

// Rust source line 715
/// Unicode alphanumeric nor `_`, so `$1ème` refers to a group named `1ème` and expands to nothing.

// Rust source line 716
/// Unless such a group exists, end the reference before its first non-ASCII character by rewriting

// Rust source line 717
/// it as `${1}ème`. Every other reference is left for `fancy_regex` to interpret.

// Rust source line 741
// `Expander::check` looks up a single name, whereas `Regex::capture_names` lists every

// Rust source line 742
// group. It allocates an error when the name is missing, so this must not run per hit.
