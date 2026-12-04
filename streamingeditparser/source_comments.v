// SPDX-License-Identifier: GPL-3.0-or-later
module streamingeditparser

// Indexed upstream commentary; V logic preserves these contracts.

// streaming_parser.rs:5
// /// Events emitted by `StreamingParser` for edit-mode input.

// streaming_parser.rs:8
// /// A chunk of `old_text` for an edit operation.

// streaming_parser.rs:14
// /// A chunk of `new_text` for an edit operation.

// streaming_parser.rs:22
// /// Events emitted by `StreamingParser` for write-mode input.

// streaming_parser.rs:25
// /// A chunk of content for write/overwrite mode.

// streaming_parser.rs:29
// /// Tracks the streaming state of a single edit to detect deltas.

// streaming_parser.rs:40
// /// Converts incrementally-growing tool call JSON into a stream of chunk events.

// streaming_parser.rs:41
// ///

// streaming_parser.rs:42
// /// The tool call streaming infrastructure delivers partial JSON objects where

// streaming_parser.rs:43
// /// string fields grow over time. This parser compares consecutive partials,

// streaming_parser.rs:44
// /// computes the deltas, and emits `EditEvent`s or `WriteEvent`s that downstream

// streaming_parser.rs:45
// /// pipeline stages (`StreamingFuzzyMatcher` for old_text, `StreamingDiff` for

// streaming_parser.rs:46
// /// new_text) can consume incrementally.

// streaming_parser.rs:47
// ///

// streaming_parser.rs:48
// /// Because partial JSON comes through a fixer (`partial-json-fixer`) that

// streaming_parser.rs:49
// /// closes incomplete escape sequences, a string can temporarily contain wrong

// streaming_parser.rs:50
// /// trailing characters (e.g. a literal `\` instead of `\n`).  We handle this

// streaming_parser.rs:51
// /// by holding back trailing backslash characters in non-finalized chunks: if

// streaming_parser.rs:52
// /// a partial string ends with `\` (0x5C), that byte is not emitted until the

// streaming_parser.rs:53
// /// next partial confirms or corrects it.  This avoids feeding corrupted bytes

// streaming_parser.rs:54
// /// to downstream consumers.

// streaming_parser.rs:62
// /// Push a new set of partial edits (from edit mode) and return any events.

// streaming_parser.rs:63
// ///

// streaming_parser.rs:64
// /// Each call should pass the *entire current* edits array as seen in the

// streaming_parser.rs:65
// /// latest partial input. The parser will diff it against its internal state

// streaming_parser.rs:66
// /// to produce only the new events.

// streaming_parser.rs:72
// // A new edit appeared — finalize the previous one if there was one.

// streaming_parser.rs:110
// // Process old_text changes.

// streaming_parser.rs:115
// // new_text appeared after old_text, so old_text is done — emit everything.

// streaming_parser.rs:141
// // Process new_text changes.

// streaming_parser.rs:164
// /// Push new content and return any events.

// streaming_parser.rs:165
// ///

// streaming_parser.rs:166
// /// Each call should pass the *entire current* content string. The parser

// streaming_parser.rs:167
// /// will diff it against its internal state to emit only the new chunk.

// streaming_parser.rs:182
// /// Finalize all edits with the complete input. This emits `done: true`

// streaming_parser.rs:183
// /// events for any in-progress old_text or new_text that hasn't been

// streaming_parser.rs:184
// /// finalized yet.

// streaming_parser.rs:185
// ///

// streaming_parser.rs:186
// /// `final_edits` should be the fully deserialized final edits array. The

// streaming_parser.rs:187
// /// parser compares against its tracked state and emits any remaining deltas

// streaming_parser.rs:188
// /// with `done: true`.

// streaming_parser.rs:194
// // This edit was never seen in partials — emit it fully.

// streaming_parser.rs:259
// /// Finalize content with the complete input.

// streaming_parser.rs:273
// /// When a new edit appears at `index`, finalize the edit at `index - 1`

// streaming_parser.rs:274
// /// by emitting a `NewTextChunk { done: true }` if it hasn't been finalized.

// streaming_parser.rs:344
// /// Returns the byte position up to which it is safe to emit from a partial

// streaming_parser.rs:345
// /// string.  If the string ends with a backslash (`\`, 0x5C), that byte is

// streaming_parser.rs:346
// /// held back because it may be an artifact of the partial JSON fixer closing

// streaming_parser.rs:347
// /// an incomplete escape sequence (e.g. turning a half-received `\n` into `\\`).

// streaming_parser.rs:348
// /// The next partial will reveal the correct character.

// streaming_parser.rs:349
// ///

// streaming_parser.rs:350
// /// The returned position is always a valid UTF-8 character boundary.

// streaming_parser.rs:361
// // Use string slicing to check the last character, ensuring we respect UTF-8 boundaries.

// streaming_parser.rs:369
// /// Finds a valid UTF-8 character boundary at or before the target position.

// streaming_parser.rs:370
// ///

// streaming_parser.rs:371
// /// When streaming partial JSON, the text structure can change between updates

// streaming_parser.rs:372
// /// (e.g., an escape sequence being completed). This means a byte position that

// streaming_parser.rs:373
// /// was valid in one partial may land inside a multi-byte character in the next.

// streaming_parser.rs:374
// /// This function finds the nearest valid boundary at or before the target.

// streaming_parser.rs:382
// // Walk backwards to find a valid boundary.
