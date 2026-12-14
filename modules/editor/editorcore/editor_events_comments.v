// SPDX-License-Identifier: GPL-3.0-or-later
module editorcore

// Exact source comments for editor.rs lines8882–11826.

// editor.rs:9189
// // A selection that spans multiple buffers has no single location,

// editor.rs:9190
// // so fall back to the buffer the latest cursor is in.

// editor.rs:9316
// /// Adds a row highlight for the given range. If a row has multiple highlights, the

// editor.rs:9317
// /// last highlight added will be used.

// editor.rs:9318
// ///

// editor.rs:9319
// /// If the range ends at the beginning of a line, then that line will not be highlighted.

// editor.rs:9338
// // If this range intersects with the preceding highlight, then merge it with

// editor.rs:9339
// // the preceding highlight. Otherwise insert a new highlight.

// editor.rs:9373
// // If any of the following highlights intersect with this one, merge them.

// editor.rs:9398
// /// Remove any highlighted row ranges of the given type that intersect the

// editor.rs:9399
// /// given ranges.

// editor.rs:9429
// /// Clear all anchor ranges for a certain highlight context type, so no corresponding rows will be highlighted.

// editor.rs:9434
// /// For a highlight given context type, gets all anchor ranges that will be used for row highlighting.

// editor.rs:9446
// /// Merges all anchor ranges for all context types ever set, picking the last highlight added in case of a row conflict.

// editor.rs:9447
// /// Returns a map of display rows that are highlighted and their corresponding highlight color.

// editor.rs:9448
// /// Allows to ignore certain kinds of highlights.

// editor.rs:9487
// // Search within `..end_index` so a highlight whose anchors

// editor.rs:9488
// // have drifted to `start > end` can't produce an inverted

// editor.rs:9489
// // slice; the filter below drops it either way.

// editor.rs:9783
// /// Returns all background highlights for a given range.

// editor.rs:9784
// ///

// editor.rs:9785
// /// The order of highlights is not deterministic, do sort the ranges if needed for the logic.

// editor.rs:9862
// /// Get the text ranges corresponding to the redaction query

// editor.rs:10144
// // Clean up orphaned review comments after edits

// editor.rs:10270
// // No event exists for a buffer detaching from a language server: a switch

// editor.rs:10271
// // to a language with no server emits neither LanguageServerRemoved nor

// editor.rs:10272
// // LanguageServerBufferRegistered, so the language change itself is the only

// editor.rs:10273
// // signal that this buffer's server set changed. Run the same LSP data sweep

// editor.rs:10274
// // as those events do, or hints and colors from the old server stay visible.

// editor.rs:10722
// // We defer the pane interaction because we ourselves are a workspace item

// editor.rs:10723
// // and activating a new item causes the pane to call a method on us reentrantly,

// editor.rs:10724
// // which panics if we're on the stack.

// editor.rs:10742
// // If project file is none workspace.open_project_item will fail to open the excerpt

// editor.rs:10743
// // in a pre existing workspace item if one exists, because Buffer entity_id will be None

// editor.rs:10744
// // so we check if there's a tab match in that case first

// editor.rs:10747
// // Handle file-less buffers separately: those are not really the project items, so won't have a project path or entity id,

// editor.rs:10748
// // so `workspace.open_project_item` will never find them, always opening a new editor.

// editor.rs:10749
// // Instead, we try to activate the existing editor in the pane first.

// editor.rs:10865
// // If None, we are in a file without an extension

// editor.rs:10917
// /// Copy the highlighted chunks to the clipboard as JSON. The format is an array of lines,

// editor.rs:10918
// /// with each line being an array of {text, highlight} objects.

// editor.rs:11294
// // Get file path for path-based fold lookup

// editor.rs:11301
// // Try file_folds (path-based) first, fallback to editor_folds (migration)

// editor.rs:11311
// // Found old editor_folds data, will migrate to file_folds

// editor.rs:11317
// // No file path, try editor_folds as fallback

// editor.rs:11326
// // Helper: search for fingerprint in buffer, return offset if found

// editor.rs:11328
// // Ensure we start at a character boundary (defensive)

// editor.rs:11347
// // Track search position to handle duplicate fingerprints correctly.

// editor.rs:11348
// // Folds are stored in document order, so we advance after each match.

// editor.rs:11351
// // Collect db_folds for migration (only folds with valid fingerprints)

// editor.rs:11357
// // Skip folds without fingerprints (old data before migration)

// editor.rs:11362
// // Fast path: check if fingerprints match at stored offsets

// editor.rs:11363
// // Note: end_fp is content BEFORE fold end, so check at (stored_end - efp_len)

// editor.rs:11372
// // Offsets unchanged, use stored values

// editor.rs:11375
// // Short fold: identical fingerprints can only match once per search

// editor.rs:11376
// // Use stored fold length to compute new_end

// editor.rs:11382
// // Slow path: search for fingerprints in buffer

// editor.rs:11384
// // Search for end_fp after start, then add efp_len to get actual fold end

// editor.rs:11390
// // Advance search position for next fold

// editor.rs:11393
// // Validate fold makes sense (end must be after start)

// editor.rs:11398
// // Collect for migration if needed

// editor.rs:11413
// // Migrate from editor_folds to file_folds if we loaded from old table

// editor.rs:11433
// // skip adding the initial selection to selection history

// editor.rs:11714
// // In a multi-buffer layout, we don't want to include the filename in the breadcrumbs

// editor.rs:11806
// /// Returns the current cursor's vertical offset, in display rows, from the

// editor.rs:11807
// /// top of the visible viewport.

// editor.rs:11808
// /// Returns `None` if the cursor is not currently on screen.
