module predictionsynthesis

// Original source comments retained verbatim for the function-level audit.
/// Number of examples to generate per repository
/// Claude's response parsed into structured form
// Create "latest_failed" symlink pointing to this run's failed directory
// Single Claude call to identify and copy hunks
// Validate and build the example
// Get standard diff (for skip checks)
// Get expanded diff with 30 lines of context
// Extract text content from response
// Check for NO_PATTERN
// Parse NAME
// Parse ANALYSIS section (Claude's planning) - this is the primary reasoning
// Parse EDIT_HISTORY diff block
// Parse EXPECTED_PATCH diff block
// Find where the next major section starts (to bound our search)
// Collect all ```diff blocks in this section
// Split this block into hunks (in case multiple hunks in one block)
/// Split a diff block into individual hunks, preserving file headers
// Start of file header - flush previous hunk
// New hunk - flush previous
// Flush final hunk
/// Validate Claude's output by applying diffs and build the ExampleSpec
// Validate expected patch hunks
// Parse the expected patch to determine cursor file
// Get the file content before the commit
// Build edit history diff from Claude's hunks
// Apply edit history to get intermediate state (validates edit history)
// Validate expected patch applies to intermediate state
// Find where the expected patch edits would apply in the intermediate state
// Use the start of the first edit for cursor positioning
// Extract excerpt around the edit location
// Build the ExampleSpec and use set_cursor_excerpt to format with comment marker
/// Extract file path from a hunk (looks for --- a/path or +++ b/path)
/// Ensure a hunk has proper file headers
/// Apply edit history to file content, only if hunks affect this file
// Extract just the hunks for this file from the edit history
/// Extract hunks for a specific file from a combined diff
/// Extract a cursor position excerpt from content around a byte offset.
/// Returns the excerpt and the cursor offset within the excerpt.
// Find the line containing the cursor
// Get context lines before
// Get context lines after
// The line containing the cursor
// Build the excerpt
// Track where cursor will be in the excerpt
// Line containing cursor
// Trim trailing newline
/// Get the line comment prefix for a file based on its extension
