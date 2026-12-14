// SPDX-License-Identifier: GPL-3.0-or-later
module predictionsynthesis

import modules.agent.edit_prediction.editpredictionspec
import modules.agent.edit_prediction.predictiondatacollection
import modules.agent.edit_prediction.predictionudiff
import sync.arc
import modules.agent.edit_prediction.unifieddiff

/// Validate Claude's output by applying diffs and build the ExampleSpec
pub fn build_example(repo_url &string, commit &CommitInfo, repo_path &string, response &ClaudeResponse, mut host Host) !editpredictionspec.ExampleSpec {
	// Validate expected patch hunks
	if response.expected_patch_hunks.len != 1 {
		return error('Expected exactly 1 expected patch hunk, got ${response.expected_patch_hunks.len}')
	}
	// Parse the expected patch to determine cursor file
	expected := &response.expected_patch_hunks[0]
	cursor_file := extract_file_from_hunk(expected) or { return error('Could not determine file from expected patch') }
	// Get the file content before the commit
	args := ['show', '${commit.sha}^:${cursor_file}']
	before := host.run_git(repo_path, &args) or { return error('Failed to get file content for ${cursor_file}: ${err.msg()}') }
	// Build edit history diff from Claude's hunks
	history := response.edit_history_hunks.join('\n')
	// Apply edit history to get intermediate state (validates edit history)
	intermediate := apply_edit_history_to_content(&before, &history, &cursor_file)!
	// Validate expected patch applies to intermediate state
	patch := ensure_diff_header(expected, &cursor_file)
	validated := unifieddiff.apply_diff_to_string(&patch, &intermediate) or { return error('Expected patch failed to apply: ${err.msg()}') }
	_ = validated.len
	// Find where the expected patch edits would apply in the intermediate state
	differ := host.differ()
	edits := predictionudiff.edits_for_diff(&intermediate, &patch, &differ) or { return error('Failed to parse expected patch: ${err.msg()}') }
	if edits.len == 0 {
		return error('Could not locate expected patch in file (context not found or ambiguous)')
	}
	// Use the start of the first edit for cursor positioning
	position := edits[0].range.start
	// Extract excerpt around the edit location
	excerpt, offset := extract_cursor_excerpt(&intermediate, position)!
	// Build the ExampleSpec and use set_cursor_excerpt to format with comment marker
	prefix := line_comment_prefix(&cursor_file)
	reason := 'Source commit: ${commit.sha} (${truncate_message(&commit.message, 60)})\n\n${response.reasoning}'
	return editpredictionspec.ExampleSpec{
		name:             response.name.clone()
		repository_url:   repo_url.clone()
		revision:         commit.parent_sha.clone()
		reasoning:        reason
		cursor_path:      arc.new(cursor_file)
		cursor_position:  predictiondatacollection.format_cursor_excerpt(&excerpt, uint(offset), &prefix)
		edit_history:     history
		expected_patches: [patch]
	}
}

/// Apply edit history to file content, only if hunks affect this file
pub fn apply_edit_history_to_content(content &string, history &string, cursor_file &string) !string {
	// Extract just the hunks for this file from the edit history
	diff := extract_file_diff_from_combined(history, cursor_file)
	if diff.len == 0 { return content.clone() }
	return unifieddiff.apply_diff_to_string(&diff, content) or { return error('Failed to apply edit history: ${err.msg()}') }
}
