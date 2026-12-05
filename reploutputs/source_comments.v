// SPDX-License-Identifier: GPL-3.0-or-later
module reploutputs

// Exact production-source comment corpus; implementation retains behavioral
// comments beside their translated branches. Inline test modules are excluded.
// Rust line 1
//! # REPL Output Module
// Rust line 2
//!
// Rust line 3
//! This module provides the core functionality for handling and displaying
// Rust line 4
//! various types of output from Jupyter kernels.
// Rust line 5
//!
// Rust line 6
//! ## Key Components
// Rust line 7
//!
// Rust line 8
//! - `OutputContent`: An enum that encapsulates different types of output content.
// Rust line 9
//! - `ExecutionView`: Manages the display of outputs for a single execution.
// Rust line 10
//! - `ExecutionStatus`: Represents the current status of an execution.
// Rust line 11
//!
// Rust line 12
//! ## Output Types
// Rust line 13
//!
// Rust line 14
//! The module supports several output types, including:
// Rust line 15
//! - Plain text
// Rust line 16
//! - Markdown
// Rust line 17
//! - Images (PNG and JPEG)
// Rust line 18
//! - Tables
// Rust line 19
//! - Error messages
// Rust line 20
//!
// Rust line 21
//! ## Clipboard Support
// Rust line 22
//!
// Rust line 23
//! Most output types implement the `SupportsClipboard` trait, allowing
// Rust line 24
//! users to easily copy output content to the system clipboard.
// Rust line 25
//!
// Rust line 26
//! ## Rendering
// Rust line 27
//!
// Rust line 28
//! The module provides rendering capabilities for each output type,
// Rust line 29
//! ensuring proper display within the REPL interface.
// Rust line 30
//!
// Rust line 31
//! ## Jupyter Integration
// Rust line 32
//!
// Rust line 33
//! This module is designed to work with Jupyter message protocols,
// Rust line 34
//! interpreting and displaying various types of Jupyter output.
// Rust line 66
/// When deciding what to render from a collection of mediatypes, we need to rank them in order of importance
// Rust line 76
// All other media types are not supported in Zed at this time
// Rust line 441
// Any other media types are not supported
// Rust line 476
/// An ExecutionView shows the outputs of an execution.
// Rust line 477
/// It can hold zero or more outputs, which the user
// Rust line 478
/// sees as "the output" for a single execution.
// Rust line 523
/// Handle an InputRequest message, storing the full message for replying
// Rust line 553
/// Accept a Jupyter message belonging to this execution
// Rust line 574
// Previous stream data will combine together, handling colors, carriage returns, etc
// Rust line 608
// Create a marker to clear the output after we get in a new output
// Rust line 612
// InputRequest is handled by handle_input_request which needs the full message
// Rust line 647
// Check for a clear output marker as the previous output, so we can clear it out
// Rust line 682
/// Check if the output is a single small plain text that can be shown inline.
// Rust line 683
/// Returns the text if it's suitable for inline display (single line, short enough).
// Rust line 685
// Only consider single outputs
// Rust line 692
// Only Plain outputs can be inlined
// Rust line 703
// Must be a single line and within the configured max length
// Rust line 722
// Don't need to add a new output, we already have a terminal output
// Rust line 723
// and can just update the most recent terminal output
