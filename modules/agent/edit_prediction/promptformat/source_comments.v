// SPDX-License-Identifier: GPL-3.0-or-later
module promptformat

// Source comment ledger. Rust wording is retained verbatim; referenced names
// map to translated bodies and typed external adapters in this module.
// Rust L46: Teacher-jumps addresses every edit through related-file excerpts and
// Rust L47: hard-errors unless the cursor file is covered by one. Settled-data
// Rust L48: samples carry a `cursor_excerpt` but were not run through current-file
// Rust L49: context retrieval, so normalize the input to synthesize a current-file
// Rust L50: excerpt from it when the cursor isn't already covered (a no-op for proper
// Rust L51: `ep context --type=current-file` runs).
// Rust L151: Truncate edit history to this number of last lines
// Rust L178: Check if the model indicated no edits are needed
// Rust L193: Extract updated (new) editable region from the model response.
// Rust L211: Normalize leading newlines: if old starts with newline but new doesn't,
// Rust L212: prepend newline to new to preserve whitespace structure.
// Rust L213: This handles the case where the model drops the leading blank line.
// Rust L358: Teacher prompt for long-range edit prediction ("jumps"). All prompt
// Rust L359: context — the cursor file and every related-file excerpt — is annotated
// Rust L360: with hashed region markers (V0609HashedRegions), and the teacher may
// Rust L361: output a sequence of marker-bounded edits targeting any of it.
// Rust L419: The teacher emits reasoning plus a sequence of markdown code fences,
// Rust L420: one per edit, each a marker-bounded span. Extract the spans from the
// Rust L421: fences, then hand off to the shared hash-region patch assembler that
// Rust L422: the student parser also uses.
// Rust L468: Render related files with hashed region markers, within a token
// Rust L469: budget. Mirrors `zeta_prompt::format_related_files_within_budget`,
// Rust L470: but inserts marker tags into every included excerpt. The cursor file
// Rust L471: is skipped: it renders in its own prompt section via
// Rust L472: `format_cursor_excerpt`, and including it here would duplicate it.
// Rust L596: Render the current file from its related-file entry, with marker tags
// Rust L597: and the user cursor injected. The current file gets its own prompt
// Rust L598: section but shares the related-file snippets and markers, so its
// Rust L599: content appears in the prompt exactly once.
// Rust L653: Extract the cursor excerpt from an example.
// Rust L654: First tries to extract from an existing prompt, then falls back to constructing from prompt_inputs.
// Rust L656: If we have the original prompt, extract the cursor excerpt from it
// Rust L658: Find "# 3. Current File" section and extract the content
// Rust L667: Find the path line and skip it
// Rust L671: Find the closing backticks
// Rust L681: Fallback: construct from prompt_inputs if available
// Rust L686: Simple fallback: just show content around cursor with markers
// Rust L699: Extract all top-level fenced codeblocks from `text`, in order.
// Rust L700: 
// Rust L701: A fence opens with 3+ backticks (optionally followed by an info string)
// Rust L702: and closes with a line of at least as many backticks, so codeblocks that
// Rust L703: themselves contain shorter fences are handled.
// Rust L738: Search from the end for a closing fence (line containing only backticks, 3+)
// Rust L753: Search backwards for matching opening fence
// Rust L754: Opening fence starts with same backtick count, possibly followed by language/metadata
// Rust L760: Ensure it's exactly the right number of backticks (not more)
// Rust L763: Found matching opening fence
// Rust L764: Extract content between opening and closing (exclusive)
// Rust L767: Preserve trailing newline to match previous behavior
// Rust L770: Empty block
