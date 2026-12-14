// SPDX-License-Identifier: GPL-3.0-or-later
module gitgraph

import modules.project.gitstore

// Rust: git_graph.rs:673 LaneState::to_commit_lines
pub fn (mut lane LaneState) to_commit_lines(ending_row int, lane_column int, parent_column int, parent_color u8) ?CommitLine {
	state := lane.clone()
	lane = LaneState{}
	if !state.active { return none }
	final_destination := state.destination_column or { parent_column }
	final_color := state.color or { parent_color }
	mut segments := state.segments.clone()
	if segments.len > 0 {
		last := segments.len - 1
		segment := segments[last].clone()
		if segment.kind == .straight && segment.to_row == unfinished_segment {
			if final_destination != lane_column {
				segments[last].to_row = ending_row - 1
				curve := CommitLineSegment{ kind: .curve, to_column: final_destination, on_row: ending_row, curve_kind: .checkout }
				if segments[last].to_row == state.starting_row {
					segments[last] = curve
				} else {
					segments << curve
				}
			} else {
				segments[last].to_row = ending_row
			}
		} else if segment.kind == .curve && segment.on_row == unfinished_segment {
			if segments[last].to_column == unfinished_segment {
				segments[last].to_column = final_destination
			}
			if segment.curve_kind == .merge {
				segments[last].on_row = state.starting_row + 1
				if segments[last].on_row < ending_row {
					if segments[last].to_column != final_destination {
						segments << CommitLineSegment{ kind: .straight, to_row: ending_row - 1 }
						segments << CommitLineSegment{ kind: .curve, to_column: final_destination, on_row: ending_row, curve_kind: .checkout }
					} else {
						segments << CommitLineSegment{ kind: .straight, to_row: ending_row }
					}
				} else if segments[last].to_column != final_destination {
					segments << CommitLineSegment{ kind: .curve, to_column: final_destination, on_row: ending_row, curve_kind: .checkout }
				}
			} else {
				segments[last].on_row = ending_row
				if segments[last].to_column != final_destination {
					segments << CommitLineSegment{ kind: .straight, to_row: ending_row }
					segments << CommitLineSegment{ kind: .curve, to_column: final_destination, on_row: ending_row, curve_kind: .checkout }
				}
			}
		} else if segment.kind == .curve {
			if segment.on_row < ending_row {
				if segment.to_column != final_destination {
					segments << CommitLineSegment{ kind: .straight, to_row: ending_row - 1 }
					segments << CommitLineSegment{ kind: .curve, to_column: final_destination, on_row: ending_row, curve_kind: .checkout }
				} else {
					segments << CommitLineSegment{ kind: .straight, to_row: ending_row }
				}
			} else if segment.to_column != final_destination {
				segments << CommitLineSegment{ kind: .curve, to_column: final_destination, on_row: ending_row, curve_kind: .checkout }
			}
		}
	}
	return CommitLine{
		child_column:   state.starting_col
		interval_start: state.starting_row
		interval_end:   ending_row
		color_idx:      int(final_color)
		segments:       segments
	}
}

// Rust: git_graph.rs:812 LaneState::is_empty
pub fn (lane &LaneState) is_empty() bool { return !lane.active }

// Rust: git_graph.rs:865 CommitLine::get_first_visible_segment_idx
pub fn (line &CommitLine) get_first_visible_segment_idx(first_visible_row int) ?VisibleSegment {
	if first_visible_row > line.interval_end { return none }
	if first_visible_row <= line.interval_start { return VisibleSegment{0, line.child_column} }
	mut current_column := line.child_column
	for idx, segment in line.segments {
		if segment.kind == .straight {
			if segment.to_row >= first_visible_row { return VisibleSegment{idx, current_column} }
		} else {
			if segment.on_row >= first_visible_row { return VisibleSegment{idx, current_column} }
			current_column = segment.to_column
		}
	}
	return none
}

pub struct VisibleSegment {
pub:
	index  int
	column int
}

// Rust: git_graph.rs:917 GraphData::new
pub fn new_graph_data(accent_count int) GraphData {
	return GraphData{ accent_colors_count: accent_count }
}

// Rust: git_graph.rs:933 GraphData::clear
pub fn (mut graph GraphData) clear() {
	graph.lane_states.clear()
	graph.lane_colors.clear()
	graph.parent_to_lanes.clear()
	graph.commits.clear()
	graph.lines.clear()
	graph.active_commit_lines.clear()
	graph.active_commit_lines_by_parent.clear()
	graph.next_color = 0
	graph.max_commit_count = AllCommitCount{}
	graph.max_lanes = 0
}

// Rust: git_graph.rs:946 GraphData::first_empty_lane_idx
pub fn (mut graph GraphData) first_empty_lane_idx() int {
	for idx, lane in graph.lane_states { if lane.is_empty() { return idx } }
	graph.lane_states << LaneState{}
	return graph.lane_states.len - 1
}

// Rust: git_graph.rs:956 GraphData::get_lane_color
pub fn (mut graph GraphData) get_lane_color(lane_idx int) u8 {
	if color := graph.lane_colors[lane_idx] { return color }
	color_idx := graph.next_color
	// Rust casts the accent count to u8 before computing the remainder.
	divisor := int(u8(graph.accent_colors_count))
	if divisor == 0 { panic('Git graph accent color divisor is zero') }
	graph.next_color = u8((int(graph.next_color) + 1) % divisor)
	graph.lane_colors[lane_idx] = color_idx
	return color_idx
}

// Rust: git_graph.rs:965 GraphData::add_commits
pub fn (mut graph GraphData) add_commits(commits &[]gitstore.InitialGraphCommitData) {
	for commit in commits {
		commit_row := graph.commits.len
		mut commit_lane := -1
		if lanes := graph.parent_to_lanes[commit.sha] {
			for lane in lanes { if commit_lane < 0 || lane < commit_lane { commit_lane = lane } }
		}
		if commit_lane < 0 { commit_lane = graph.first_empty_lane_idx() }
		commit_color := graph.get_lane_color(commit_lane)
		if pending_lanes := graph.parent_to_lanes[commit.sha] {
			lanes := pending_lanes.clone()
			graph.parent_to_lanes.delete(commit.sha)
			for lane_column in lanes {
				mut state := graph.lane_states[lane_column].clone()
				if state.active && state.segments.len > 0 {
					first := state.segments[0].clone()
					if first.kind == .curve && first.curve_kind == .merge {
						curve_row := state.starting_row + 1
						mut would_overlap := false
						if lane_column != commit_lane && curve_row < commit_row {
							for row in graph.commits[curve_row..commit_row] {
								if row.lane == commit_lane {
									would_overlap = true
									break
								}
							}
						}
						if would_overlap { state.segments[0].to_column = lane_column }
					}
				}
				if commit_line := state.to_commit_lines(commit_row, lane_column, commit_lane, commit_color) {
					graph.lines << commit_line
				}
				graph.lane_states[lane_column] = state
			}
		}
		for parent_idx, parent in commit.parents {
			if parent_idx == 0 {
				graph.lane_states[commit_lane] = LaneState{
					active:       true
					parent:       parent.clone()
					child:        commit.sha.clone()
					color:        commit_color
					starting_col: commit_lane
					starting_row: commit_row
					segments:     [CommitLineSegment{ kind: .straight, to_row: unfinished_segment }]
				}
				mut lanes := (graph.parent_to_lanes[parent] or { []int{} }).clone()
				lanes << commit_lane
				graph.parent_to_lanes[parent] = lanes
			} else {
				new_lane := graph.first_empty_lane_idx()
				graph.lane_states[new_lane] = LaneState{
					active:       true
					parent:       parent.clone()
					child:        commit.sha.clone()
					starting_col: commit_lane
					starting_row: commit_row
					segments:     [CommitLineSegment{
						kind:       .curve
						to_column:  unfinished_segment
						on_row:     unfinished_segment
						curve_kind: .merge
					}]
				}
				mut lanes := (graph.parent_to_lanes[parent] or { []int{} }).clone()
				lanes << new_lane
				graph.parent_to_lanes[parent] = lanes
			}
		}
		graph.max_lanes = imax(graph.max_lanes, graph.lane_states.len)
		graph.commits << CommitEntry{ data: commit.clone(), lane: commit_lane, color_idx: int(commit_color) }
	}
	graph.max_commit_count = AllCommitCount{ state: .loading, count: graph.commits.len }
}

fn imax(a int, b int) int { return if a > b { a } else { b } }

fn imin(a int, b int) int { return if a < b { a } else { b } }

fn fmax(a f32, b f32) f32 { return if a > b { a } else { b } }

fn fmin(a f32, b f32) f32 { return if a < b { a } else { b } }

fn clamp(a f32, low f32, high f32) f32 { return fmax(low, fmin(high, a)) }

fn fabs(a f32) f32 { return if a < 0 { -a } else { a } }

// Small production entry point: a real empty model, with no native replies.
pub fn example_summary() string {
	graph := new_graph_data(8)
	return 'gitgraph: ${graph.commits.len} commits, ${graph.max_lanes} lanes, ${graph.lines.len} completed lines; ${builtin_action_definitions().len} actions'
}
