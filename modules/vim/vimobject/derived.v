// SPDX-License-Identifier: GPL-3.0-or-later
module vimobject

import modules.vim.vimmotion

pub fn clone_object(value Object) Object { return value }
pub fn clone_action(value ActionInput) ActionInput { return value }
pub fn clone_candidate_range(value CandidateRange) CandidateRange { return value }
pub fn clone_candidate_with_ranges(value CandidateWithRanges) CandidateWithRanges { return value }
pub fn clone_pair_match_mode(value PairMatchMode) PairMatchMode { return value }

// Rust Debug for DisplayPoint belongs to editor/display_map. Preserve that
// dependency explicitly while implementing the local derived struct layout.
pub struct PointDebugHost {
pub:
	context_id u64
	format fn (u64, vimmotion.Point) !string = missing_point_debug
}

fn missing_point_debug(_ u64, _ vimmotion.Point) !string {
	return error('missing editor DisplayPoint Debug adapter')
}

pub fn debug_candidate_range(value CandidateRange, host &PointDebugHost) !string {
	start := host.format(host.context_id, value.start)!
	end := host.format(host.context_id, value.end)!
	return 'CandidateRange { start: ${start}, end: ${end} }'
}

pub fn debug_candidate_with_ranges(value CandidateWithRanges, host &PointDebugHost) !string {
	candidate := debug_candidate_range(value.candidate, host)!
	return 'CandidateWithRanges { candidate: ${candidate}, open_range: MultiBufferOffset(${value.open_range.start})..MultiBufferOffset(${value.open_range.end}), close_range: MultiBufferOffset(${value.close_range.start})..MultiBufferOffset(${value.close_range.end}) }'
}
