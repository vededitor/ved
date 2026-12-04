// SPDX-License-Identifier: GPL-3.0-or-later
module acpmention

// Complete pinned-source comment ledger. The V logic carries adapted inline
// comments; these originals retain exact source provenance and intent.

// RUST_COMMENT_001_L40
// /// Deprecated: kept so threads from before rules became skills still

// RUST_COMMENT_002_L41
// /// deserialize. `id` (an opaque `prompt_store::PromptId`) is preserved

// RUST_COMMENT_003_L42
// /// verbatim so re-saved threads stay loadable by older Zed versions.

// RUST_COMMENT_004_L158
// // Deprecated: parses legacy rule mentions.

// RUST_COMMENT_005_L286
// /// Parses a hyperlink target from agent-authored Markdown.

// RUST_COMMENT_006_L287
// ///

// RUST_COMMENT_007_L288
// /// Unlike [`MentionUri::parse`] — which stays strict so canonical mention

// RUST_COMMENT_008_L289
// /// URIs round-trip verbatim — bare path targets are normalized first:

// RUST_COMMENT_009_L290
// /// percent escapes are decoded (see [`decode_path_escapes`]) and

// RUST_COMMENT_010_L291
// /// Windows-compatible spellings like `/C:/foo` or `/c/foo` become native

// RUST_COMMENT_011_L292
// /// paths (see [`to_native_windows_path`]).

// RUST_COMMENT_012_L301
// /// Returns the literal (un-decoded) interpretation of a bare-path

// RUST_COMMENT_013_L302
// /// hyperlink target, for files whose names literally contain an escape

// RUST_COMMENT_014_L303
// /// sequence (e.g. `a%20b.rs`). Returns `None` when this wouldn't differ

// RUST_COMMENT_015_L304
// /// from [`MentionUri::parse_hyperlink`], including for URLs, whose

// RUST_COMMENT_016_L305
// /// escapes are unambiguous.

// RUST_COMMENT_017_L315
// /// The absolute path this mention refers to, if it refers to one.

// RUST_COMMENT_018_L373
// /// Returns a label for this mention at the given disambiguation `detail`

// RUST_COMMENT_019_L374
// /// level. `detail == 0` is the base name returned by [`Self::name`]; higher

// RUST_COMMENT_020_L375
// /// levels include progressively more context (e.g. additional parent path

// RUST_COMMENT_021_L376
// /// components for files, or the source for skills) until a fixed point is

// RUST_COMMENT_022_L377
// /// reached. Intended to be driven by [`util::disambiguate::compute_disambiguation_details`].

// RUST_COMMENT_023_L386
// // Must match `SkillSource::display_label()` in agent_skills.

// RUST_COMMENT_024_L594
// // Match the buffer's line ending normalization, so the link's length matches the inserted text.

// RUST_COMMENT_025_L613
// // Also handle L10-20 or L10-L20 format

// RUST_COMMENT_026_L616
// // Single line number like L1872 - treat as a range of one line

// RUST_COMMENT_027_L634
// /// Returns the mention target as a bare absolute path (not a URL), with the

// RUST_COMMENT_028_L635
// /// backticks agents sometimes add stripped.

// RUST_COMMENT_029_L655
// /// Like [`parse_absolute_path`], but normalizes hyperlink spellings first.

// RUST_COMMENT_030_L711
// /// Decodes percent escapes in a path, leaving separator escapes (`%2F`,

// RUST_COMMENT_031_L712
// /// `%5C`) encoded so decoding can't change which directories the path

// RUST_COMMENT_032_L713
// /// traverses. Invalid sequences and non-UTF-8 results leave the input

// RUST_COMMENT_033_L714
// /// unchanged. Returns `Cow::Owned` iff decoding changed the input

// RUST_COMMENT_034_L715
// /// (`parse_hyperlink_literal` relies on this).

// RUST_COMMENT_035_L756
// /// Converts Windows-compatible path spellings into a native Windows path,

// RUST_COMMENT_036_L757
// /// normalizing separators to backslashes and drive letters to uppercase so

// RUST_COMMENT_037_L758
// /// parsed paths compare equal to worktree paths. Returns `None` when the

// RUST_COMMENT_038_L759
// /// input needs no changes.

// RUST_COMMENT_039_L770
// // URL-style path with a leading slash before the drive: `/C:/foo`.

// RUST_COMMENT_040_L779
// // MSYS/Git Bash style: `/c/foo`. Lowercase-only, since that's what

// RUST_COMMENT_041_L780
// // those shells emit and uppercase risks misreading real directories.

// RUST_COMMENT_042_L789
// // A native path with a drive prefix: uppercase the drive and normalize

// RUST_COMMENT_043_L790
// // separators, e.g. `c:/foo` or `c:\foo`.

// RUST_COMMENT_044_L816
// /// Placeholder rule `id` for legacy mentions missing one, shaped so older Zed

// RUST_COMMENT_045_L817
// /// versions can still deserialize it as a `prompt_store::PromptId`.

// RUST_COMMENT_046_L853
// /// Formats a 0-based, inclusive line range as a 1-based path suffix: `:5` for a

// RUST_COMMENT_047_L854
// /// single line or `:5-9` for a span. Used for `path:line` mentions in text.

