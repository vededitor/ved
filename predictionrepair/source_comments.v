module predictionrepair

// Complete pinned production comment inventory.

//! Repair predictions that received poor quality signals.

//!

//! This module takes examples with predictions, identifies predictions that need

//! improvement, and uses an LLM to generate improved predictions. It supports

//! two sources of quality signals:

//! - QA feedback (reverts_edits or low confidence)

//! - Computed scores when QA is unavailable (high reversal_ratio or wrong_editable_region)

/// Print a summary report of repair results across all examples.

/// Arguments for the repair command.

/// Use synchronous API instead of batch

/// Confidence threshold: repair predictions with confidence <= this value (1-5)

/// Which LLM provider to use (anthropic or openai)

/// Wait for all batches to complete before exiting

/// Build the quality feedback string from QA results.

/// Build the quality feedback string from computed scores when QA is unavailable.

/// Build the repair message (Turn 3) for a multi-turn conversation.

///

/// This message is sent after the original teacher prompt (Turn 1) and

/// teacher response (Turn 2) to request an improved prediction.

/// Check if an example needs repair based on QA feedback or computed scores.

// Check QA-based signals first.

// When QA is unavailable, fall back to computed score signals.

/// Parse repair model output into a patch and optional cursor.

///

/// Handles the `KEEP_PREVIOUS` sentinel by copying the teacher's prediction,

/// and delegates normal output to `TeacherPrompt::parse`.

/// Check if an example already has a successful repair prediction.

/// Run repair for a single example.

///

/// This sends a multi-turn conversation to the LLM:

/// - Turn 1 (User): Original teacher prompt

/// - Turn 2 (Assistant): Original teacher response

/// - Turn 3 (User): Repair critique and instructions

/// - Turn 4 (Assistant): Improved prediction (the response we parse)

// Turn 1: Original teacher prompt

// Turn 2: Original teacher response

// Turn 3: Repair critique and instructions

// Turn 1: Original teacher prompt

// Turn 2: Original teacher response

// Turn 3: Repair critique and instructions

/// Sync batches for repair (upload pending requests, download finished results).
