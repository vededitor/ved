module repleditor

// Original production comments, retained verbatim from the pinned Rust source.

// Rust source line 1
//! REPL operations on an [`Editor`].

// Rust source line 42
// Drop previous session, start new one

// Rust source line 351
// For language_supported, need to check available kernels for language

// Rust source line 511
// Returns the ranges of the snippets in the buffer and the next point for moving the cursor to

// Rust source line 560
// Return our snippets as well as the next point for moving the cursor to

// Rust source line 566
// Go to the end of the buffer (no more jupytext cells found)

// Rust source line 595
// Check if the snippet range is entirely blank, if so, skip forward to find code

// Rust source line 600
// Search forward for the next non-blank line

// Rust source line 608
// Found a non-blank line, find the extent of this cell

// Rust source line 637
// We allow markdown code blocks to end in a trailing newline in order to render the output

// Rust source line 638
// below the final code fence. This is different than our behavior for selections and Jupytext cells.
