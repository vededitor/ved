// SPDX-License-Identifier: GPL-3.0-or-later
module settingsinput

// Original production commentary; executable translations live beside this file.
// Rust source line 32
// /// Creates a new input field.
// Rust source line 33
// ///
// Rust source line 34
// /// The `id` must be unique among sibling elements: it keys the underlying
// Rust source line 35
// /// editor's state across frames and identifies this field in the
// Rust source line 36
// /// accessibility tree. Derive it from data unique to the setting being
// Rust source line 37
// /// edited (e.g. its JSON path).
// Rust source line 115
// /// Sets the label announced by assistive technology.
// Rust source line 116
// /// Defaults to the placeholder text, if any.
// Rust source line 122
// /// Sets the supplementary description announced by assistive technology
// Rust source line 123
// /// after the field's name, role, and value.
// Rust source line 188
// // The cached editor keeps stale text when the setting changes underneath it, so
// Rust source line 189
// // reconcile it here, skipping focused editors with unsaved edits to avoid clobbering.
// Rust source line 363
// /// Compute the shared accessibility state for a focusable wrapper around a
// Rust source line 364
// /// single-line [`Editor`]:
// Rust source line 365
// ///
// Rust source line 366
// /// - The value to report via `aria_value`. While the editor is focused this
// Rust source line 367
// ///   is frozen at its focus-time content: screen readers announce the full value
// Rust source line 368
// ///   on every change of a focused control, which would re-read the whole content
// Rust source line 369
// ///   on each keystroke. The snapshot re-syncs on blur.
// Rust source line 370
// /// - A closure for `a11y_synthetic_children` exposing the editor's live text
// Rust source line 371
// ///   and selection as AccessKit text runs, enabling the platform text
// Rust source line 372
// ///   pattern (caret tracking, review commands, typed-character echo).
// Rust source line 373
// ///
// Rust source line 374
// /// The caller must also give the element an id, a text input role (e.g.
// Rust source line 375
// /// [`Role::TextInput`]), a label, and track the editor's focus handle.
// Rust source line 376
// ///
// Rust source line 377
// /// All work is skipped when accessibility is inactive (no assistive
// Rust source line 378
// /// technology connected), since the results are only observable through the
// Rust source line 379
// /// accessibility tree.
// Rust source line 380
// ///
// Rust source line 381
// /// Note: much of this may want
// Rust source line 426
// /// AccessKit's `word_starts` uses `u8` indices, so a single text run cannot
// Rust source line 427
// /// exceed this many characters. Longer text is split into multiple runs.
// Rust source line 440
// /// Convert a character index into an AccessKit text position, accounting for
// Rust source line 441
// /// text that is split into multiple runs.
// Rust source line 442
// ///
// Rust source line 443
// /// `synthetic_node_id` maps a chunk index to the run's node id (in practice
// Rust source line 444
// /// [`A11ySubtreeBuilder::synthetic_node_id`]); it is a parameter so this
// Rust source line 445
// /// arithmetic can be property-tested without constructing a builder.
// Rust source line 450
// // A position landing exactly on a chunk boundary refers to the end of the
// Rust source line 451
// // previous chunk rather than the start of the next one.
// Rust source line 463
// /// Split `text` into AccessKit text runs (chunked small enough that per-run
// Rust source line 464
// /// character indices fit AccessKit's `u8`-indexed `word_starts`), and compute
// Rust source line 465
// /// the text selection for the given byte offsets.
// Rust source line 466
// ///
// Rust source line 467
// /// `synthetic_node_id` maps a chunk index to that run's node id. Returns the
// Rust source line 468
// /// runs in order plus the selection, leaving it to the caller to push them —
// Rust source line 469
// /// this keeps the logic free of [`A11ySubtreeBuilder`] so it can be
// Rust source line 470
// /// property-tested against arbitrary strings.
// Rust source line 471
// ///
// Rust source line 472
// /// `selection_tail` and `selection_head` are byte offsets into `text`.
// Rust source line 484
// // Build at least one (possibly empty) run so the text pattern remains
// Rust source line 485
// // supported when the field is empty.
// Rust source line 541
// /// Expose the field's text content as AccessKit text runs, plus the current
// Rust source line 542
// /// selection/caret, enabling the platform's text pattern (e.g. UIA
// Rust source line 543
// /// TextPattern on Windows) so screen readers can track the caret, review the
// Rust source line 544
// /// text, and handle typed-character echo natively.
// Rust source line 545
// ///
// Rust source line 546
// /// `selection_tail` and `selection_head` are byte offsets into `text`.
