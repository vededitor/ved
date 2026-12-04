// SPDX-License-Identifier: GPL-3.0-or-later
module predictioncli

// Rust source line 78
/// Process all examples from a repository together instead of distributing examples across workers.

// Rust source line 81
/// The limit for the number of examples to process

// Rust source line 82
/// Default is unlimited for processing local datasets, 5000 when pulling from snowflake

// Rust source line 87
/// Filter examples by name

// Rust source line 90
/// Filter examples by repository

// Rust source line 93
/// Deduplicate by cursor position and keep at most this many examples per cluster

// Rust source line 98
/// Input file paths

// Rust source line 107
/// How to handle failed examples in output: keep them or skip them.

// Rust source line 108
/// Failed examples are always logged to the run's failed directory.

// Rust source line 111
/// Output as markdown files instead of JSONL. When set, -o specifies a directory

// Rust source line 112
/// where one .md file per example will be written (named after each example).

// Rust source line 117
/// Controls whether failed examples are included in the main output.

// Rust source line 118
/// Failed examples are always logged to the run's failed/ directory regardless of this setting.

// Rust source line 121
/// Include failed examples in the main output (default)

// Rust source line 124
/// Exclude failed examples from the main output

// Rust source line 126
/// Skip writing files

// Rust source line 132
/// Which context collectors to run.

// Rust source line 133
/// May be repeated or comma-delimited, e.g. `--type=all,oracle-file`.

// Rust source line 136
/// Recompute context even if the example already has related files.

// Rust source line 218
/// Read examples from files or fetch from Snowflake, output as .jsonl

// Rust source line 220
/// Create git worktrees for each example and load file contents

// Rust source line 222
/// Retrieve context for input examples.

// Rust source line 224
/// Generate a prompt string for a specific model

// Rust source line 226
/// Runs edit prediction

// Rust source line 228
/// Parse model outputs (actual_output) into unified diffs (actual_patch).

// Rust source line 229
/// Requires format-prompt to have been run first. Uses provider from prompt.

// Rust source line 231
/// Computes a score based on actual and expected patches

// Rust source line 233
/// Prepares a distillation dataset by copying expected outputs to

// Rust source line 234
/// predicted outputs and removing actual outputs and prompts.

// Rust source line 236
/// Print aggregated scores

// Rust source line 238
/// Generate eval examples by analyzing git commits from a repository

// Rust source line 240
/// Remove git repositories and worktrees

// Rust source line 242
/// Generate an evaluation example by splitting a chronologically-ordered commit

// Rust source line 244
/// Truncate expected patch by the given criteria

// Rust source line 246
/// Split a JSONL dataset into multiple files (stratified by repository_url if present)

// Rust source line 248
/// Filter a JSONL dataset by programming language (based on cursor_path extension)

// Rust source line 250
/// Import Anthropic batch results by batch IDs (useful for recovering after database loss)

// Rust source line 252
/// Assess the quality of predictions using LLM-as-a-judge

// Rust source line 254
/// Repair predictions that received poor QA scores by generating improved predictions

// Rust source line 256
/// Print all valid zeta formats (lowercase, one per line)

// Rust source line 345
/// Token budget for related-file context in teacher-jumps prompts.

// Rust source line 356
/// Only use cached responses, don't queue new requests for batching

// Rust source line 359
/// Wait for all batches to complete before exiting (only applies to batched providers like teacher)

// Rust source line 368
/// Only compute editable context coverage from expected patches and retrieved context.

// Rust source line 371
/// Only score persisted related context excerpts from these context types.

// Rust source line 372
/// May be repeated or comma-delimited, e.g. `--type=current-file,edit-history`.

// Rust source line 375
/// Maximum number of retrieved context tokens to include when scoring.

// Rust source line 378
/// Path to write summary scores as JSON

// Rust source line 381
/// Print all individual example lines (default: up to 20)

// Rust source line 590
/// Repository URLs (git@github.com:owner/repo or https://...)

// Rust source line 594
/// Number of examples to generate per repository

// Rust source line 598
/// Maximum commits to scan per repository before giving up

// Rust source line 602
/// Ignore state file and reprocess all commits

// Rust source line 609
/// Batch IDs to import (e.g., msgbatch_xxx for Anthropic, batch_xxx for OpenAI)

// Rust source line 612
/// Which provider's batches to import (anthropic or openai)

// Rust source line 662
/// Minimum Zed version required for Snowflake queries.

// Rust source line 663
/// This version introduced the current request schema with predicted edits in the edit

// Rust source line 664
/// history, and open source repos distinguished.

// Rust source line 703
// Build clusters via union-find on LSH candidate pairs.

// Rust source line 845
// Apply offset to file examples first, then pass remaining offset to Snowflake.

// Rust source line 971
// Skip resume logic for --in-place since input and output are the same file,

// Rust source line 972
// which would incorrectly treat all input examples as already processed.

// Rust source line 1247
// For --markdown mode, create the output directory if it doesn't exist

// Rust source line 1254
// Set up JSONL output writer (not used in markdown mode)

// Rust source line 1569
// For --in-place, atomically rename temp file to original
