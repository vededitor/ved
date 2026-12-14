module editorautoscroll

fn cursor(row int, column int, generation u64) Selection {
 p := DisplayPoint{row, column}
 return Selection{head: p, start: p, end: p, generation: generation}
}
fn test_vertical_cycle_and_preserve() {
 mut editor := Editor{selections: [cursor(30, 0, 1)]}
 visible, changed := editor.autoscroll_vertically(Bounds{0, 100}, 10, 100, Request{next_request(), true})
 assert visible && changed && editor.position.y == 26
 _, top_changed := editor.autoscroll_vertically(Bounds{0, 100}, 10, 100, Request{next_request(), true})
 assert top_changed && editor.position.y == 30
 _, bottom_changed := editor.autoscroll_vertically(Bounds{0, 100}, 10, 100, Request{next_request(), true})
 assert bottom_changed && editor.position.y == 21
 assert for_go_to_definition(2.5, .preserve).offset == 2.5
 assert for_go_to_definition(none, .preserve).strategy == .center
 editor.expect_bounds_change = Bounds{20, 100}
 horizontal, clamped := editor.autoscroll_vertically(Bounds{0, 100}, 10, 10, none)
 assert !horizontal && clamped && editor.position.y == 10
}
fn test_fit_sticky_margins_and_anchor() {
 mut editor := Editor{selections: [cursor(10, 0, 2), cursor(40, 0, 1)], vertical_scroll_margin: 100, sticky_enabled: true,
 outline_ranges: [OutlineRange{DisplayPoint{1, 0}, DisplayPoint{20, 0}}, OutlineRange{DisplayPoint{1, 5}, DisplayPoint{30, 0}}, OutlineRange{DisplayPoint{5, 0}, DisplayPoint{9, 0}}]}
 assert editor.visible_sticky_header_count_for_point(DisplayPoint{10, 0}) == 1
 mt, mb := editor.fit_autoscroll_margins(10, 1, 0)
 assert mt == 4 && mb == 5
 _, _ := editor.autoscroll_vertically(Bounds{0, 100}, 10, 100, Request{fit(), true})
 assert editor.position.y == 5
 _, _ := editor.autoscroll_vertically(Bounds{0, 100}, 10, 100, Request{top_relative(3).for_anchor(DisplayPoint{50, 0}), false})
 assert editor.position.y == 47
 assert !editor.events.last().local
 editor.request_autoscroll_remotely(bottom())
 request := editor.autoscroll_request or { panic('missing request') }
 assert !request.local && editor.notifications == 1
}
fn test_horizontal_large_selection_tracks_head() {
 mut editor := Editor{selections: [Selection{head: DisplayPoint{0, 15}, start: DisplayPoint{0, 0}, end: DisplayPoint{0, 20}}]}
 layout := [LineLayout{x_positions: []f64{len: 21, init: f64(index * 10)}, line_len: 20}]
 position := editor.autoscroll_horizontally(0, 100, 200, 10, &layout, Request{fit(), true}) or { panic('did not scroll') }
 assert position.x == 6
 assert editor.autoscroll_horizontally(0, 100, 200, 10, &layout, none) == none
}
