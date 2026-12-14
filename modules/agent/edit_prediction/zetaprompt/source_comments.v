// SPDX-License-Identifier: GPL-3.0-or-later
// Exact production comments retained beside their pinned source coordinates.
// Adapted algorithm comments also appear in the implementation files.
module zetaprompt

// zeta_prompt.rs:20
// /// Use up to this amount of the editable region for prefill.

// zeta_prompt.rs:21
// /// Larger values may result in more robust generation, but

// zeta_prompt.rs:22
// /// this region becomes non-editable.

// zeta_prompt.rs:23
// // 10%

// zeta_prompt.rs:29
// /// Leave some slack to avoid overflow.

// zeta_prompt.rs:34
// /// Ensure text fits into the tokens budget; trim by line boundaries if needed.

// zeta_prompt.rs:65
// /// These ranges let the server select model-appropriate subsets.

// zeta_prompt.rs:67
// /// Byte offset ranges within `cursor_excerpt` for all syntax nodes that

// zeta_prompt.rs:68
// /// contain `cursor_offset_in_excerpt`, ordered from innermost to outermost.

// zeta_prompt.rs:69
// /// When present, the server uses these to compute editable/context ranges

// zeta_prompt.rs:70
// /// instead of `excerpt_ranges`.

// zeta_prompt.rs:133
// /// Multi-block marker spans with NO_EDITS sentinel.

// zeta_prompt.rs:135
// /// Byte-exact marker spans; all intermediate markers emitted; repeated marker means no-edit.

// zeta_prompt.rs:137
// /// V0316, but marker numbers are relative to the cursor block (e.g. -1, -0, +1).

// zeta_prompt.rs:139
// /// V0316 with larger block sizes.

// zeta_prompt.rs:142
// /// V0318-style markers over the full available current file excerpt with no related files.

// zeta_prompt.rs:144
// /// V0318-style prompt with buffer diagnostics

// zeta_prompt.rs:146
// /// V0318-style multi-region format using Qwen FIM tokens and PSM ordering.

// zeta_prompt.rs:149
// /// V0318-style marker-span output, but with content-hashed marker tags over rendered

// zeta_prompt.rs:150
// /// related-file context so the model can target jump edits. There is no cursor-centered

// zeta_prompt.rs:151
// /// editable region for this format.

// zeta_prompt.rs:165
// // Exact case-insensitive match takes priority, bypassing ambiguity checks.

// zeta_prompt.rs:561
// /// Returns the (editable_token_limit, context_token_limit) for a given format.

// zeta_prompt.rs:611
// /// Delimiters used by response-only SFT (e.g. Unsloth `train_on_responses_only`)

// zeta_prompt.rs:612
// /// to mask the prompt and train only on the model's completion.

// zeta_prompt.rs:613
// ///

// zeta_prompt.rs:614
// /// Both strings must appear verbatim in the prompt produced by

// zeta_prompt.rs:615
// /// [`format_zeta_prompt`] for the same format: `instruction_part` marks the

// zeta_prompt.rs:616
// /// start of an example, and `response_part` is the final marker before the

// zeta_prompt.rs:617
// /// completion begins.

// zeta_prompt.rs:623
// /// Return the response-only training delimiters for a format.

// zeta_prompt.rs:624
// ///

// zeta_prompt.rs:625
// /// This match is intentionally exhaustive with no wildcard arm so that adding a

// zeta_prompt.rs:626
// /// new [`ZetaFormat`] fails to compile until its delimiters are specified.

// zeta_prompt.rs:671
// /// Return (editable_range, context_range) for the prompt format

// zeta_prompt.rs:704
// // shouldn't be used, only for compat with old data/clients

// zeta_prompt.rs:1405
// // Only the closest `MAX_DIAGNOSTICS` are rendered below, so select that

// zeta_prompt.rs:1406
// // prefix instead of fully sorting every diagnostic.

// zeta_prompt.rs:1646
// /// Given a `Zeta2PromptInput`, a format, and a patch (with cursor already

// zeta_prompt.rs:1647
// /// extracted), produce the expected model output string for training.

// zeta_prompt.rs:1664
// // Formats with their own output encoding (hashline, variable-edit,

// zeta_prompt.rs:1665
// // multi-region empty patches) are handled here.

// zeta_prompt.rs:1675
// // Multi-region formats: non-empty patches need diff application

// zeta_prompt.rs:1676
// // then marker-span encoding.

// zeta_prompt.rs:1737
// // V0131-style formats and fallback: produce new editable text with

// zeta_prompt.rs:1738
// // cursor marker inserted, followed by the end marker.

// zeta_prompt.rs:1781
// /// Compute the cursor position within the new text after diff application.

// zeta_prompt.rs:1795
// /// Text that should replace the editable region

// zeta_prompt.rs:1797
// /// The byte range within `cursor_excerpt` that this replacement applies to

// zeta_prompt.rs:1799
// /// Byte offset of the cursor marker within `new_editable_region`, if present

// zeta_prompt.rs:1828
// /// Parse model output for the given zeta format

// zeta_prompt.rs:2188
// // Pre-compute file header strings and their token costs.

// zeta_prompt.rs:2197
// // Sort the excerpts by their order and determine how many fit within the budget.

// zeta_prompt.rs:2225
// // Render all of the files that fit within the token budget, in the original order.

// zeta_prompt.rs:2254
// /// Whether rows are omitted between this excerpt and the next rendered

// zeta_prompt.rs:2255
// /// excerpt of the same file (or the end of the file), in which case an

// zeta_prompt.rs:2256
// /// ellipsis line should be rendered.

// zeta_prompt.rs:2396
// //! A prompt that uses git-style merge conflict markers to represent the editable region.

// zeta_prompt.rs:2397
// //!

// zeta_prompt.rs:2398
// //! Example prompt:

// zeta_prompt.rs:2399
// //!

// zeta_prompt.rs:2400
// //! <|file_sep|>path/to/target_file.py

// zeta_prompt.rs:2401
// //! <|fim_prefix|>

// zeta_prompt.rs:2402
// //! code before editable region

// zeta_prompt.rs:2403
// //! <|fim_suffix|>

// zeta_prompt.rs:2404
// //! code after editable region

// zeta_prompt.rs:2405
// //! <|fim_middle|>

// zeta_prompt.rs:2406
// //! <<<<<<< CURRENT

// zeta_prompt.rs:2407
// //! code that

// zeta_prompt.rs:2408
// //! needs to<|user_cursor|>

// zeta_prompt.rs:2409
// //! be rewritten

// zeta_prompt.rs:2410
// //! =======

// zeta_prompt.rs:2411
// //!

// zeta_prompt.rs:2412
// //! Expected output (should be generated by the model):

// zeta_prompt.rs:2413
// //!

// zeta_prompt.rs:2414
// //! updated

// zeta_prompt.rs:2415
// //! code with

// zeta_prompt.rs:2416
// //! changes applied

// zeta_prompt.rs:2417
// //! >>>>>>> UPDATED

// zeta_prompt.rs:2470
// //! A prompt that uses git-style merge conflict markers to represent the editable region.

// zeta_prompt.rs:2471
// //!

// zeta_prompt.rs:2472
// //! Example prompt:

// zeta_prompt.rs:2473
// //!

// zeta_prompt.rs:2474
// //! <|file_sep|>path/to/target_file.py

// zeta_prompt.rs:2475
// //! <|fim_prefix|>

// zeta_prompt.rs:2476
// //! code before editable region

// zeta_prompt.rs:2477
// //! <<<<<<< CURRENT

// zeta_prompt.rs:2478
// //! code that

// zeta_prompt.rs:2479
// //! needs to<|user_cursor|>

// zeta_prompt.rs:2480
// //! be rewritten

// zeta_prompt.rs:2481
// //! =======

// zeta_prompt.rs:2482
// //! <|fim_suffix|>

// zeta_prompt.rs:2483
// //! code after editable region

// zeta_prompt.rs:2484
// //! <|fim_middle|>

// zeta_prompt.rs:2485
// //!

// zeta_prompt.rs:2486
// //! Expected output (should be generated by the model):

// zeta_prompt.rs:2487
// //!

// zeta_prompt.rs:2488
// //! updated

// zeta_prompt.rs:2489
// //! code with

// zeta_prompt.rs:2490
// //! changes applied

// zeta_prompt.rs:2491
// //! >>>>>>> UPDATED

// zeta_prompt.rs:2556
// // Find a token boundary to avoid splitting tokens in the prefill.

// zeta_prompt.rs:2557
// // In Qwen2.5-Coder, \n is always the END of a token (e.g. `;\n`,

// zeta_prompt.rs:2558
// // ` {\n`), and \n\n / \n\n\n are single tokens, so we must include

// zeta_prompt.rs:2559
// // the \n and consume any consecutive \n characters after it.

// zeta_prompt.rs:2571
// // No newline found. Fall back to splitting before the last space

// zeta_prompt.rs:2572
// // (word-level boundary)

// zeta_prompt.rs:2608
// /// A parsed line reference like `3:c3` (line index 3 with hash 0xc3).

// zeta_prompt.rs:2629
// /// Write the hashline-encoded editable region into `out`. Each line of

// zeta_prompt.rs:2630
// /// `editable_text` is prefixed with `{line_index}:{hash}|` and the cursor

// zeta_prompt.rs:2631
// /// marker is inserted at `cursor_offset_in_editable` (byte offset relative

// zeta_prompt.rs:2632
// /// to the start of `editable_text`).

// zeta_prompt.rs:2696
// /// A single edit command parsed from the model output.

// zeta_prompt.rs:2699
// /// Replace a range of lines (inclusive on both ends). Single-line set is

// zeta_prompt.rs:2700
// /// represented by `start == end`.

// zeta_prompt.rs:2706
// /// Insert new lines after the given line, or before the first line if

// zeta_prompt.rs:2707
// /// `after` is `None`.

// zeta_prompt.rs:2714
// /// Parse a line reference like `3:c3` into a `LineRef`.

// zeta_prompt.rs:2722
// /// Parse the model output into a list of `EditCommand`s.

// zeta_prompt.rs:2802
// /// Returns `true` if the model output contains `<|set|>` or `<|insert|>` commands

// zeta_prompt.rs:2803
// /// (as opposed to being a plain full-replacement output).

// zeta_prompt.rs:2804
// /// Strip the `{line_num}:{hash}|` prefixes from each line of a hashline-encoded

// zeta_prompt.rs:2805
// /// editable region, returning the plain text content.

// zeta_prompt.rs:2824
// /// Apply `<|set|>` and `<|insert|>` edit commands from the model output to the

// zeta_prompt.rs:2825
// /// original editable region text.

// zeta_prompt.rs:2826
// ///

// zeta_prompt.rs:2827
// /// `editable_region` is the original text of the editable region (without hash

// zeta_prompt.rs:2828
// /// prefixes). `model_output` is the raw model response containing edit commands.

// zeta_prompt.rs:2829
// ///

// zeta_prompt.rs:2830
// /// Returns the full replacement text for the editable region.

// zeta_prompt.rs:2847
// // For set operations: indexed by start line → Some((end line index, content))

// zeta_prompt.rs:2848
// // For insert operations: indexed by line index → vec of content to insert after

// zeta_prompt.rs:2849
// // Insert-before-first is tracked separately.

// zeta_prompt.rs:2885
// // Emit any insertions before the first line

// zeta_prompt.rs:2896
// // Replace lines i..=end_index with the replacement content

// zeta_prompt.rs:2901
// // Emit any insertions after the end of this set range

// zeta_prompt.rs:2912
// // Keep the original line

// zeta_prompt.rs:2915
// // Emit any insertions after this line

// zeta_prompt.rs:2926
// // Preserve trailing newline behavior: if the original ended with a

// zeta_prompt.rs:2927
// // newline the result already has one; if it didn't, trim the extra one

// zeta_prompt.rs:2928
// // we added.

// zeta_prompt.rs:2936
// /// Convert a unified diff patch into hashline edit commands.

// zeta_prompt.rs:2937
// ///

// zeta_prompt.rs:2938
// /// Parses the unified diff `patch` directly to determine which lines of

// zeta_prompt.rs:2939
// /// `old_text` are deleted/replaced and what new lines are added, then emits

// zeta_prompt.rs:2940
// /// `<|set|>` and `<|insert|>` edit commands referencing old lines by their

// zeta_prompt.rs:2941
// /// `{index}:{hash}` identifiers.

// zeta_prompt.rs:2942
// ///

// zeta_prompt.rs:2943
// /// `cursor_offset` is an optional byte offset into the first hunk's new

// zeta_prompt.rs:2944
// /// text (context + additions) where the cursor marker should be placed.

// zeta_prompt.rs:2965
// // Parse the patch line by line. We only care about hunk headers,

// zeta_prompt.rs:2966
// // context, deletions, and additions.

// zeta_prompt.rs:2969
// // Byte offset tracking within the hunk's new text for cursor placement.

// zeta_prompt.rs:2971
// // The line index of the last old line seen before/in the current hunk

// zeta_prompt.rs:2972
// // (used for insert-after reference).

// zeta_prompt.rs:2982
// // Pure insertion — reference the old line to insert after when in bounds.

// zeta_prompt.rs:3057
// // Flush any pending change hunk from a previous patch hunk.

// zeta_prompt.rs:3062
// // Parse hunk header: @@ -old_start[,old_count] +new_start[,new_count] @@

// zeta_prompt.rs:3063
// // We intentionally do not trust old_start as a direct local index into `old_text`,

// zeta_prompt.rs:3064
// // because some patches are produced against a larger file region and carry

// zeta_prompt.rs:3065
// // non-local line numbers. We keep indexing local by advancing from parsed patch lines.

// zeta_prompt.rs:3081
// // Extend or start a change hunk with this deleted old line.

// zeta_prompt.rs:3096
// // Place cursor marker if cursor_offset falls within this line.

// zeta_prompt.rs:3122
// // Context line (starts with ' ' or is empty).

// zeta_prompt.rs:3133
// // Flush final group.

// zeta_prompt.rs:3138
// // Trim a single trailing newline.

// zeta_prompt.rs:4109
// //! Seed-Coder prompt format using SPM (Suffix-Prefix-Middle) FIM mode.

// zeta_prompt.rs:4110
// //!

// zeta_prompt.rs:4111
// //! Seed-Coder uses different FIM tokens and order than Qwen:

// zeta_prompt.rs:4112
// //! - SPM order: suffix comes FIRST, then prefix, then middle

// zeta_prompt.rs:4113
// //! - Tokens: `<[fim-suffix]>`, `<[fim-prefix]>`, `<[fim-middle]>`

// zeta_prompt.rs:4114
// //! - File markers: StarCoder-style `<filename>path` (single token + path)

// zeta_prompt.rs:4115
// //!

// zeta_prompt.rs:4116
// //! All context (related files, edit history) goes in the PREFIX section.

// zeta_prompt.rs:4117
// //! The suffix contains only code after the editable region.

// zeta_prompt.rs:4118
// //!

// zeta_prompt.rs:4119
// //! Example prompt:

// zeta_prompt.rs:4120
// //!

// zeta_prompt.rs:4121
// //! <[fim-suffix]>

// zeta_prompt.rs:4122
// //! code after editable region

// zeta_prompt.rs:4123
// //! <[fim-prefix]><filename>related/file.py

// zeta_prompt.rs:4124
// //! related file content

// zeta_prompt.rs:4125
// //!

// zeta_prompt.rs:4126
// //! <filename>edit_history

// zeta_prompt.rs:4127
// //! --- a/some_file.py

// zeta_prompt.rs:4128
// //! +++ b/some_file.py

// zeta_prompt.rs:4129
// //! -old

// zeta_prompt.rs:4130
// //! +new

// zeta_prompt.rs:4131
// //!

// zeta_prompt.rs:4132
// //! <filename>path/to/target_file.py

// zeta_prompt.rs:4133
// //! code before editable region

// zeta_prompt.rs:4134
// //! <<<<<<< CURRENT

// zeta_prompt.rs:4135
// //! code that

// zeta_prompt.rs:4136
// //! needs to<|user_cursor|>

// zeta_prompt.rs:4137
// //! be rewritten

// zeta_prompt.rs:4138
// //! =======

// zeta_prompt.rs:4139
// //! <[fim-middle]>

// zeta_prompt.rs:4140
// //!

// zeta_prompt.rs:4141
// //! Expected output (model generates):

// zeta_prompt.rs:4142
// //!

// zeta_prompt.rs:4143
// //! updated

// zeta_prompt.rs:4144
// //! code with

// zeta_prompt.rs:4145
// //! changes applied

// zeta_prompt.rs:4146
// //! >>>>>>> UPDATED

// zeta_prompt.rs:4303
// /// Format patch as containing no changes if it's empty; otherwise return None.

// zeta_prompt.rs:4305
// // Count lines in the patch

// zeta_prompt.rs:4316
// //! A prompt format with no fixed editable region. The entire context is shown

// zeta_prompt.rs:4317
// //! to the model, and it chooses which text to replace by outputting surrounding

// zeta_prompt.rs:4318
// //! context lines with `<|fim_middle|>` and `<|fim_suffix|>` delimiting the new

// zeta_prompt.rs:4319
// //! text.

// zeta_prompt.rs:4320
// //!

// zeta_prompt.rs:4321
// //! Example prompt:

// zeta_prompt.rs:4322
// //!

// zeta_prompt.rs:4323
// //! <|file_sep|>path/to/file.py

// zeta_prompt.rs:4324
// //! zero

// zeta_prompt.rs:4325
// //! one

// zeta_prompt.rs:4326
// //! two

// zeta_prompt.rs:4327
// //! three<|user_cursor|>

// zeta_prompt.rs:4328
// //! four

// zeta_prompt.rs:4329
// //! five

// zeta_prompt.rs:4330
// //! <|fim_prefix|>

// zeta_prompt.rs:4331
// //

// zeta_prompt.rs:4332
// //! Expected output (model generates):

// zeta_prompt.rs:4333
// //!

// zeta_prompt.rs:4334
// //! two

// zeta_prompt.rs:4335
// //! <|fim_middle|>

// zeta_prompt.rs:4336
// //! THREE

// zeta_prompt.rs:4337
// //! <|fim_suffix|>

// zeta_prompt.rs:4338
// //! four

// zeta_prompt.rs:4339
// //!

// zeta_prompt.rs:4340
// //! The output means: find "two\n...\nfour" in the context, and replace

// zeta_prompt.rs:4341
// //! everything between "two\n" and "four" with "THREE\n".

// zeta_prompt.rs:4373
// /// Apply a variable-edit model output to the original context text.

// zeta_prompt.rs:4374
// ///

// zeta_prompt.rs:4375
// /// The model output has the form:

// zeta_prompt.rs:4376
// ///

// zeta_prompt.rs:4377
// /// - prefix context lines

// zeta_prompt.rs:4378
// /// - `<|fim_middle|>`

// zeta_prompt.rs:4379
// /// - new text

// zeta_prompt.rs:4380
// /// - `<|fim_suffix|>`

// zeta_prompt.rs:4381
// /// - suffix context lines

// zeta_prompt.rs:4382
// ///

// zeta_prompt.rs:4383
// /// We locate the prefix/suffix context lines in the original text and replace

// zeta_prompt.rs:4384
// /// everything between them with the new text.

// zeta_prompt.rs:4431
// /// Convert a unified diff patch into the variable-edit output format.

// zeta_prompt.rs:4432
// ///

// zeta_prompt.rs:4433
// /// Parses `patch` as a unified diff against `old_text` and produces model

// zeta_prompt.rs:4434
// /// output with context lines surrounding `<|fim_middle|>` / `<|fim_suffix|>`

// zeta_prompt.rs:4435
// /// delimiters. The diff is resolved by content matching rather than line

// zeta_prompt.rs:4436
// /// numbers.

// zeta_prompt.rs:4442
// // Parse the unified diff into hunks. Each hunk has an `old_context`

// zeta_prompt.rs:4443
// // string (context + deleted lines interleaved in order) and a list of

// zeta_prompt.rs:4444
// // edits expressed as byte ranges within that context plus replacement

// zeta_prompt.rs:4445
// // text.

// zeta_prompt.rs:4451
// // Apply each hunk by finding its old_context in the text and

// zeta_prompt.rs:4452
// // performing the edits. We search forward from where the previous

// zeta_prompt.rs:4453
// // hunk ended so that hunks are applied in order.

// zeta_prompt.rs:4468
// // Apply edits in reverse order so byte offsets remain valid.

// zeta_prompt.rs:4475
// // Advance past this hunk's region in the (now modified) text.

// zeta_prompt.rs:4483
// // Now we have old_text and new_text. Find the changed line range by

// zeta_prompt.rs:4484
// // comparing them.

// zeta_prompt.rs:4488
// // Find first differing line.

// zeta_prompt.rs:4495
// // Find last differing line (from the end).

// zeta_prompt.rs:4512
// // Build the replacement text from new_lines[first_diff..new_end].

// zeta_prompt.rs:4519
// // cursor_offset is relative to the first hunk's new content in

// zeta_prompt.rs:4520
// // new_text. Translate it to an offset within merged_new_text, which

// zeta_prompt.rs:4521
// // only contains lines first_diff..new_end of new_text.

// zeta_prompt.rs:4526
// // Byte offset where first_diff starts in new_text.

// zeta_prompt.rs:4540
// // Build output with 2 lines of context above and below.

// zeta_prompt.rs:4558
// // Expand prefix and suffix until they are unique

// zeta_prompt.rs:4600
// /// Parse a unified diff into content-based hunks. Each hunk contains an

// zeta_prompt.rs:4601
// /// `old_context` string (context lines + deleted lines, which together

// zeta_prompt.rs:4602
// /// form the text that should be found in the original) and a list of edits

// zeta_prompt.rs:4603
// /// expressed as byte ranges within that context.

// zeta_prompt.rs:5318
// /// The zeta1 prompt format

// zeta_prompt.rs:5338
// /// Formats a complete zeta1 prompt from the input events and excerpt.

// zeta_prompt.rs:5355
// /// Formats a complete zeta1 prompt from a `Zeta2PromptInput` using the given

// zeta_prompt.rs:5356
// /// editable and context byte-offset ranges within `cursor_excerpt`.

// zeta_prompt.rs:5367
// /// Formats events in zeta1 style (oldest first).

// zeta_prompt.rs:5421
// /// Formats the excerpt section of a zeta1 prompt using byte-offset ranges

// zeta_prompt.rs:5422
// /// within `cursor_excerpt`.

// zeta_prompt.rs:5455
// /// Cleans zeta1 model output by extracting content between editable region

// zeta_prompt.rs:5456
// /// markers and converting the zeta1 cursor marker to the universal one.

// zeta_prompt.rs:5457
// /// Returns `None` if the output doesn't contain the expected markers.
