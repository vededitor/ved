// SPDX-License-Identifier: GPL-3.0-or-later
module formatprompt

// Complete pinned-source comment ledger. The V logic carries adapted inline
// comments; these originals retain exact source provenance and intent.

// RUST_COMMENT_001_L46
// // Teacher-jumps addresses every edit through related-file excerpts and

// RUST_COMMENT_002_L47
// // hard-errors unless the cursor file is covered by one. Settled-data

// RUST_COMMENT_003_L48
// // samples carry a `cursor_excerpt` but were not run through current-file

// RUST_COMMENT_004_L49
// // context retrieval, so normalize the input to synthesize a current-file

// RUST_COMMENT_005_L50
// // excerpt from it when the cursor isn't already covered (a no-op for proper

// RUST_COMMENT_006_L51
// // `ep context --type=current-file` runs).

// RUST_COMMENT_007_L151
// /// Truncate edit history to this number of last lines

// RUST_COMMENT_008_L178
// // Check if the model indicated no edits are needed

// RUST_COMMENT_009_L193
// // Extract updated (new) editable region from the model response.

// RUST_COMMENT_010_L211
// // Normalize leading newlines: if old starts with newline but new doesn't,

// RUST_COMMENT_011_L212
// // prepend newline to new to preserve whitespace structure.

// RUST_COMMENT_012_L213
// // This handles the case where the model drops the leading blank line.

// RUST_COMMENT_013_L358
// /// Teacher prompt for long-range edit prediction ("jumps"). All prompt

// RUST_COMMENT_014_L359
// /// context — the cursor file and every related-file excerpt — is annotated

// RUST_COMMENT_015_L360
// /// with hashed region markers (V0609HashedRegions), and the teacher may

// RUST_COMMENT_016_L361
// /// output a sequence of marker-bounded edits targeting any of it.

// RUST_COMMENT_017_L419
// // The teacher emits reasoning plus a sequence of markdown code fences,

// RUST_COMMENT_018_L420
// // one per edit, each a marker-bounded span. Extract the spans from the

// RUST_COMMENT_019_L421
// // fences, then hand off to the shared hash-region patch assembler that

// RUST_COMMENT_020_L422
// // the student parser also uses.

// RUST_COMMENT_021_L468
// /// Render related files with hashed region markers, within a token

// RUST_COMMENT_022_L469
// /// budget. Mirrors `zeta_prompt::format_related_files_within_budget`,

// RUST_COMMENT_023_L470
// /// but inserts marker tags into every included excerpt. The cursor file

// RUST_COMMENT_024_L471
// /// is skipped: it renders in its own prompt section via

// RUST_COMMENT_025_L472
// /// `format_cursor_excerpt`, and including it here would duplicate it.

// RUST_COMMENT_026_L596
// /// Render the current file from its related-file entry, with marker tags

// RUST_COMMENT_027_L597
// /// and the user cursor injected. The current file gets its own prompt

// RUST_COMMENT_028_L598
// /// section but shares the related-file snippets and markers, so its

// RUST_COMMENT_029_L599
// /// content appears in the prompt exactly once.

// RUST_COMMENT_030_L653
// /// Extract the cursor excerpt from an example.

// RUST_COMMENT_031_L654
// /// First tries to extract from an existing prompt, then falls back to constructing from prompt_inputs.

// RUST_COMMENT_032_L656
// // If we have the original prompt, extract the cursor excerpt from it

// RUST_COMMENT_033_L658
// // Find "# 3. Current File" section and extract the content

// RUST_COMMENT_034_L667
// // Find the path line and skip it

// RUST_COMMENT_035_L671
// // Find the closing backticks

// RUST_COMMENT_036_L681
// // Fallback: construct from prompt_inputs if available

// RUST_COMMENT_037_L686
// // Simple fallback: just show content around cursor with markers

// RUST_COMMENT_038_L699
// /// Extract all top-level fenced codeblocks from `text`, in order.

// RUST_COMMENT_039_L700
// ///

// RUST_COMMENT_040_L701
// /// A fence opens with 3+ backticks (optionally followed by an info string)

// RUST_COMMENT_041_L702
// /// and closes with a line of at least as many backticks, so codeblocks that

// RUST_COMMENT_042_L703
// /// themselves contain shorter fences are handled.

// RUST_COMMENT_043_L738
// // Search from the end for a closing fence (line containing only backticks, 3+)

// RUST_COMMENT_044_L753
// // Search backwards for matching opening fence

// RUST_COMMENT_045_L754
// // Opening fence starts with same backtick count, possibly followed by language/metadata

// RUST_COMMENT_046_L760
// // Ensure it's exactly the right number of backticks (not more)

// RUST_COMMENT_047_L763
// // Found matching opening fence

// RUST_COMMENT_048_L764
// // Extract content between opening and closing (exclusive)

// RUST_COMMENT_049_L767
// // Preserve trailing newline to match previous behavior

// RUST_COMMENT_050_L770
// // Empty block
