// SPDX-License-Identifier: GPL-3.0-or-later
// vtest vflags: -ownership -enable-globals
module vimmotion

import sync.arc

fn test_utf8_subwords_and_frozen_language_classifier() {
	snapshot := new_snapshot('αΒ_one.two\n\nend'.to_owned(), SnapshotOptions{})
	assert next_subword_start(&snapshot, Point{}, false, 1) == Point{ column: 2 }
	assert next_subword_start(&snapshot, Point{ column: 2 }, false, 1) == Point{ column: 5 }
	assert previous_subword_start(&snapshot, Point{ column: 8 }, false, 1) == Point{ column: 5 }
	assert wrapping_right(&snapshot, Point{ column: 0 }, 1) == Point{ column: 2 }
	assert wrapping_left(&snapshot, Point{ column: 2 }, 1) == Point{}
	assert unicode_lowercase(rune(0x0345))
	assert unicode_uppercase(rune(0x1f130))
	assert !is_character_match(`α`, `Α`, true) // Upstream folds ASCII only.
	assert is_character_match(`a`, `A`, true)
	assert !is_character_match(`A`, `a`, true)
	injected := new_snapshot('ab#cd xx#yy'.to_owned(), SnapshotOptions{
		classifiers: [ClassifierSpan{ range: OffsetRange{ end: 5 }, word_characters: '#_'.to_owned() }]
	})
	assert next_word_start(&injected, Point{}, false, 2) == Point{ column: 10 }
	assert next_word_start(&injected, Point{ column: 6 }, false, 1) == Point{ column: 8 }
}

fn test_word_end_paragraph_and_sentence_edges() {
	snapshot := new_snapshot('one two.  Next!\n\n  paragraph\n \nend'.to_owned(), SnapshotOptions{})
	assert next_word_end(&snapshot, Point{}, false, 1, true, true) == Point{ column: 2 }
	assert previous_word_end(&snapshot, Point{ column: 5 }, false, 1) == Point{ column: 2 }
	assert sentence_forwards(&snapshot, Point{}, 1) == Point{ column: 10 }
	assert sentence_backwards(&snapshot, Point{ column: 12 }, 1) == Point{ column: 10 }
	assert end_of_paragraph(&snapshot, Point{}, 1) == Point{ row: 1 }
	assert start_of_paragraph(&snapshot, Point{ row: 4 }, 1) == Point{ row: 1 }
	assert first_non_whitespace(&snapshot, false, Point{ row: 3 }) == Point{ row: 3 }
	assert last_non_whitespace(&snapshot, Point{ row: 2 }, 1) == Point{ row: 2, column: 10 }
}

fn test_find_repeat_reverse_and_owned_clone() {
	snapshot := new_snapshot('a x x é x'.to_owned(), SnapshotOptions{})
	find := Motion{ kind: .find_forward, before: true, character: `x` }
	first := find.move_point(&snapshot, Point{}, SelectionGoal{}, none, &TextLayoutDetails{}) or { panic('first find') }
	assert first.point == Point{ column: 1 }
	repeat := Motion{ kind: .repeat_find, last_find: [find.clone()] }
	second := repeat.move_point(&snapshot, first.point, SelectionGoal{}, none, &TextLayoutDetails{}) or { panic('repeat') }
	assert second.point == Point{ column: 3 }
	reverse := Motion{ kind: .repeat_find_reversed, last_find: [find.clone()] }
	back := reverse.move_point(&snapshot, Point{ column: 7 }, SelectionGoal{}, none, &TextLayoutDetails{}) or { panic('reverse') }
	assert back.point == Point{ column: 5 }
	assert find.default_kind() == .inclusive
	assert repeat.default_kind() == .inclusive
	assert find_forward(&snapshot, Point{}, false, `q`, 1, .single_line, false) == none
	assert sneak(&snapshot, Point{}, `é`, ` `, 1, false) or { panic('sneak') } == Point{ column: 6 }
}

fn test_brackets_comments_and_nested_preprocessor() {
	text := '#if A\n#if B\n#else\n#endif\n#else\n#endif\n'.to_owned()
	snapshot := new_snapshot(text, SnapshotOptions{})
	assert matching(&snapshot, Point{}, false) == Point{ row: 4 }
	assert matching(&snapshot, Point{ row: 4 }, false) == Point{ row: 5 }
	assert matching(&snapshot, Point{ row: 5 }, false) == Point{}
	brackets := new_snapshot('x (a [b])\n/*hello*/'.to_owned(), SnapshotOptions{
		objects: [TextObjectRange{ range: OffsetRange{ start: 10, end: 19 }, kind: .around_comment }]
	})
	assert matching(&brackets, Point{}, false) == Point{ column: 8 }
	assert matching(&brackets, Point{ row: 1 }, false) == Point{ row: 1, column: 7 }
	assert matching(&brackets, Point{ column: 8 }, false) == Point{ column: 2 }
	blank := new_snapshot('\n(a)'.to_owned(), SnapshotOptions{})
	assert matching(&blank, Point{}, false) == Point{}
}

fn test_syntax_ordering_indents_and_windows() {
	snapshot := new_snapshot('class A\n  fn inner\nend\nfn outer\nend'.to_owned(), SnapshotOptions{
		objects: [
			TextObjectRange{ range: OffsetRange{ start: 8, end: 18 }, kind: .around_function, start_depth: 2 },
			TextObjectRange{ range: OffsetRange{ start: 0, end: 22 }, kind: .around_class, start_depth: 1 },
			TextObjectRange{ range: OffsetRange{ start: 23, end: 35 }, kind: .around_function, start_depth: 1 },
		]
	})
	assert method_motion(&snapshot, Point{}, 1, .next, true) == Point{ row: 1 }
	assert section_motion(&snapshot, Point{}, 1, .next, true) == Point{ row: 3 }
	assert indent_motion(&snapshot, Point{}, 1, .next, .greater) == Point{ row: 1, column: 2 }
	assert indent_motion(&snapshot, Point{ row: 1, column: 2 }, 1, .next, .lesser) == Point{ row: 2 }
	layout := TextLayoutDetails{ scroll_top: Point{ row: 1 }, visible_rows: 3.0, vertical_scroll_margin: 1.0 }
	assert window_top(&snapshot, Point{ column: 3 }, &layout, 0).point.row == 2
	assert window_middle(&snapshot, Point{}, &layout).point.row == 2
	assert window_bottom(&snapshot, Point{}, &layout, 0).point.row == 2
}

fn inlay_projection(id u64, snapshot &DisplaySnapshot, request ProjectionRequest) ProjectionReply {
	if request.kind == .clip && request.point.row == 2 && request.bias == .right {
		return ProjectionReply{ point: Point{ row: 3 } }
	}
	return plain_projection(id, snapshot, request)
}

fn test_vertical_inlay_reclip_and_operator_ranges() {
	snapshot := new_snapshot('one\n\ntwo\nthree'.to_owned(), SnapshotOptions{ projection: ProjectionAdapter{ project: inlay_projection } })
	result := up_down_buffer_rows(&snapshot, Point{ column: 2 }, SelectionGoal{}, 2, &TextLayoutDetails{})
	assert result.point == Point{ row: 2, column: 2 }
	assert result.goal.kind == .wrapped_horizontal_position
	operator_snapshot := new_snapshot('  one\ntwo\n'.to_owned(), SnapshotOptions{ clip_at_line_ends: false })
	motion := Motion{ kind: .next_word_start }
	range := motion.range(&operator_snapshot, Selection{ start: Point{ column: 2 }, end: Point{ column: 2 } }, none, &TextLayoutDetails{}, false) or { panic('range') }
	assert range.range == PointRange{ start: Point{ column: 2 }, end: Point{ column: 5 } }
	paragraph := Motion{ kind: .end_of_paragraph }
	mut selection := Selection{ start: Point{ column: 2 }, end: Point{ column: 2 } }
	kind := paragraph.expand_selection(&operator_snapshot, mut selection, none, &TextLayoutDetails{}, false) or { panic('expand') }
	assert kind == .linewise
	assert selection.start == Point{}
	assert selection.end == Point{ row: 1, column: 3 }
}

__global vim_events = []CommandKind{}
__global registered_actions = []string{}

fn capture_command(_ u64, command VimCommand) ! {
	vim_events << command.kind
	if command.kind == .normal_motion {
		assert command.motions.len == 1
	}
	if command.kind == .select_ranges {
		assert command.ranges.len == 1
	}
}

fn capture_registration(_ u64, actions []ActionDescriptor) ! {
	for action in actions { registered_actions << action.name.clone() }
}

fn test_action_registration_and_operator_routing() {
	vim_events.clear()
	registered_actions.clear()
	host := VimHost{ command: capture_command, register_actions: capture_registration }
	register(&host) or { panic(err) }
	assert registered_actions.len == 55
	assert registered_actions[0] == 'vim::Left'
	mut vim := Vim{ host: host, operators: [Operator{ kind: .find_forward }, Operator{ kind: .sneak }], count: 2, forced_motion: true }
	vim.motion(Motion{ kind: .next_word_start }) or { panic(err) }
	assert vim_events == [.pop_operator, .normal_motion, .clear_operator]
	assert vim.operators.len == 0
	assert vim.count == none
	assert !vim.forced_motion
	vim_events.clear()
	vim.operators << Operator{ kind: .add_surrounds }
	vim.count = 3
	vim.motion(Motion{ kind: .end_of_line }) or { panic(err) }
	assert vim_events == [.clear_operator, .push_operator]
	assert vim.operators.len == 1
	assert vim.operators[0].target[0].kind == .end_of_line
	assert vim.pre_count or { 0 } == 3
	vim_events.clear()
	vim.mode = .visual
	vim.search_motion(Motion{ kind: .zed_search_result, prior_selections: [AnchorRange{}], new_selections: [AnchorRange{}] }) or { panic(err) }
	assert vim_events == [.select_ranges, .visual_motion, .clear_operator]
	mut missing := Vim{}
	missing.motion(Motion{ kind: .left }) or {
		assert err.msg().contains('missing Vim/editor adapter')
		return
	}
	assert false
}

// Imported-module methods in the pinned compiler lose their implicit local
// drops. The production API forwards into free functions, and this probe runs
// that same shape through successful and unsuccessful recursive Motion calls.
__global motion_cleanup_releases = 0

struct MotionCleanupLease implements Owned, Drop {}

@[markused]
fn (mut lease MotionCleanupLease) drop() {
	motion_cleanup_lease_drop_impl(mut lease)
}

fn motion_cleanup_lease_drop_impl(mut _ MotionCleanupLease) {
	motion_cleanup_releases++
}

struct MotionCleanupProbe implements Owned {
	motion Motion
	lease  arc.Arc[MotionCleanupLease]
}

fn new_motion_cleanup_probe(motion Motion, lease &arc.Arc[MotionCleanupLease]) MotionCleanupProbe {
	return MotionCleanupProbe{ motion: motion, lease: lease.clone() }
}

fn (probe &MotionCleanupProbe) move_point(snapshot &DisplaySnapshot) ?MoveResult {
	return motion_cleanup_probe_move_point_impl(probe, snapshot)
}

fn motion_cleanup_probe_move_point_impl(probe &MotionCleanupProbe, snapshot &DisplaySnapshot) ?MoveResult {
	retained := probe.lease.clone()
	assert retained.strong_count() == 4
	result := probe.motion.move_point(snapshot, Point{}, SelectionGoal{}, none, &TextLayoutDetails{}) or {
		return none
	}
	assert retained.strong_count() == 4
	return result
}

fn exercise_motion_cleanup_paths() {
	lease := arc.new(MotionCleanupLease{})
	snapshot := new_snapshot('a x'.to_owned(), SnapshotOptions{})
	success := new_motion_cleanup_probe(Motion{ kind: .repeat_find, last_find: [Motion{ kind: .find_forward, character: `x` }] }, &lease)
	failure := new_motion_cleanup_probe(Motion{ kind: .repeat_find, last_find: [Motion{ kind: .find_forward, character: `q` }] }, &lease)
	assert lease.strong_count() == 3
	assert success.move_point(&snapshot) or { panic('cleanup success motion') }.point == Point{ column: 2 }
	assert lease.strong_count() == 3
	assert failure.move_point(&snapshot) == none
	assert lease.strong_count() == 3
}

fn test_forwarded_motion_scope_cleanup_on_success_and_failure() {
	before := motion_cleanup_releases
	exercise_motion_cleanup_paths()
	assert motion_cleanup_releases == before + 1
}
