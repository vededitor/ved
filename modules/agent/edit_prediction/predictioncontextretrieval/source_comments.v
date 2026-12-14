module predictioncontextretrieval

// Original Rust production comments, with exact source-line attribution.
// Rust line 226
/// Sort a file's excerpts by position and merge those whose row ranges touch
// Rust line 227
/// or overlap. Touching excerpts render seamlessly in prompts (no `...`
// Rust line 228
/// separator), so keeping them separate splits edit addressing across a
// Rust line 229
/// boundary the model can't see and wastes adjacent marker tags (see
// Rust line 230
/// `TeacherJumpsPrompt::parse`).
// Rust line 231
///
// Rust line 232
/// A merged excerpt keeps the minimum `order` (and that excerpt's context
// Rust line 233
/// source), so the highest-priority content still survives budget-based
// Rust line 234
/// selection downstream; the tradeoff is that lower-priority touching
// Rust line 235
/// content is now selected together with it.
// Rust line 249
// Touching or overlapping. Shared rows come from the same buffer
// Rust line 250
// snapshot, so drop the duplicated prefix of the new excerpt and
// Rust line 251
// append the rest.
// Rust line 254
// An unterminated final line means `last` includes the
// Rust line 255
// content of its `row_range.end` row itself.
// Rust line 259
// The excerpt has fewer lines than its row range claims;
// Rust line 260
// leave it unmerged rather than corrupt the text.
// Rust line 295
// Index of the target whose old-side rows the current hunk headers
// Rust line 296
// refer to. Hunk old rows refer to the file's current state only for
// Rust line 297
// the first expected patch; later patches drift, but the snippet
// Rust line 298
// padding absorbs small offsets.
// Rust line 359
// Determine which servers exist for this buffer, and which are still starting.
// Rust line 426
// Phase 1: wait for all servers to start.
// Rust line 440
// Save the buffer so the server sees the current content and kicks off diagnostics.
// Rust line 445
// Phase 2: wait for all servers to finish their diagnostic pass.
