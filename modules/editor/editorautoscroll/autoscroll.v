module editorautoscroll

import math

pub struct DisplayPoint {
pub:
 row int
 column int
}
pub struct ScrollPoint {
pub:
 x f64
 y f64
}
pub struct Bounds {
pub:
 top f64
 height f64
}
pub enum Strategy { fit newest center focused top bottom top_relative }
pub enum DefinitionStrategy { center minimum top preserve }
pub struct Autoscroll {
pub:
 next bool
 strategy Strategy = .center
 offset f64
 anchor ?DisplayPoint
}
pub struct SelectionEffects {
pub:
 autoscroll ?Autoscroll
}
pub struct Request {
pub:
 autoscroll Autoscroll
 local bool
}
pub struct LastAutoscroll {
pub:
 offset ScrollPoint
 target_top f64
 target_bottom f64
 strategy Strategy
}
pub struct Selection {
pub:
 generation u64
 head DisplayPoint
 start DisplayPoint
 end DisplayPoint
}
pub struct OutlineRange {
pub:
 start DisplayPoint
 end DisplayPoint
}
pub struct LineLayout implements IClone {
pub:
 x_positions []f64
 line_len int
}
pub struct ScrollEvent {
pub:
 position ScrollPoint
 local bool
 autoscroll bool
}
pub struct Editor {
pub mut:
 position ScrollPoint
 expect_bounds_change ?Bounds
 selections []Selection
 pending []Selection
 highlighted_row ?int
 auto_height bool
 vertical_scroll_margin f64 = 3
 sticky_enabled bool
 singleton_buffer bool = true
 outline_ranges []OutlineRange
 last_autoscroll ?LastAutoscroll
 autoscroll_request ?Request
 gutter_margin f64
 notifications int
 events []ScrollEvent
}
pub fn fit() Autoscroll { return Autoscroll{strategy: .fit} }
pub fn newest() Autoscroll { return Autoscroll{strategy: .newest} }
pub fn center() Autoscroll { return Autoscroll{strategy: .center} }
pub fn focused() Autoscroll { return Autoscroll{strategy: .focused} }
pub fn top_relative(offset f64) Autoscroll { return Autoscroll{strategy: .top_relative, offset: offset} }
pub fn top() Autoscroll { return Autoscroll{strategy: .top} }
pub fn bottom() Autoscroll { return Autoscroll{strategy: .bottom} }
pub fn next_request() Autoscroll { return Autoscroll{next: true} }
pub fn for_go_to_definition(offset ?f64, strategy DefinitionStrategy) Autoscroll {
 return match strategy {
  .center { center() }
  .minimum { fit() }
  .top { focused() }
  .preserve { if value := offset { top_relative(value) } else { center() } }
 }
}
pub fn (request Autoscroll) for_anchor(anchor DisplayPoint) Autoscroll {
 if request.next { return request }
 return Autoscroll{...request, anchor: anchor}
}
pub fn into_effects(request ?Autoscroll) SelectionEffects { return SelectionEffects{autoscroll: request} }
pub fn strategy_next(strategy Strategy) Strategy {
 return match strategy { .center { .top } .top { .bottom } else { .center } }
}
fn (mut editor Editor) set_scroll_position(position ScrollPoint, local bool, autoscroll bool) bool {
 if editor.position == position { return false }
 editor.position = position
 editor.events << ScrollEvent{position, local, autoscroll}
 return true
}
pub fn (mut editor Editor) autoscroll_vertically(bounds Bounds, line_height f64, max_scroll_top f64, request ?Request) (bool, bool) {
 assert line_height > 0
 visible_lines := bounds.height / line_height
 mut position := editor.position
 original_y := position.y
 if last := editor.expect_bounds_change {
  if position.y != 0 { position = ScrollPoint{position.x, math.max(0.0, position.y + (bounds.top - last.top) / line_height)} }
 }
 editor.expect_bounds_change = none
 if position.y > max_scroll_top { position = ScrollPoint{position.x, max_scroll_top} }
 editor_scrolled := if original_y != position.y { editor.set_scroll_position(position, true, false) } else { false }
 requested := request or { return false, editor_scrolled }
 auto := requested.autoscroll
 mut target := DisplayPoint{}
 mut target_top := f64(0)
 mut target_bottom := f64(0)
 if highlighted := editor.highlighted_row {
  target = DisplayPoint{highlighted, 0}
  target_top = f64(highlighted)
  target_bottom = target_top + 1
 } else {
  assert editor.selections.len > 0
  target = editor.selections[0].head
  target_top = f64(target.row)
  target_bottom = f64(editor.selections.last().head.row + 1)
  selections_fit := target_bottom - target_top <= visible_lines
  if !auto.next && (auto.strategy == .newest || (auto.strategy == .fit && !selections_fit)) {
   // The adapter orders selections by source position and identifies newest through newest_selection.
   target = editor.newest_selection()
   target_top = f64(target.row)
   target_bottom = target_top + 1
  }
 }
 margin := if editor.auto_height { f64(0) } else { math.floor((visible_lines - (target_bottom - target_top)) / 2.0) }
 mut strategy := auto.strategy
 if auto.next {
  strategy = .center
  if last := editor.last_autoscroll {
   if editor.position == last.offset && target_top == last.target_top && target_bottom == last.target_bottom { strategy = strategy_next(last.strategy) }
  }
 }
 if !auto.next {
  if anchor := auto.anchor { target = anchor; target_top = f64(anchor.row); target_bottom = target_top + 1 }
 }
 sticky_headers := editor.visible_sticky_header_count_for_point(target)
 mut autoscrolled := false
 match strategy {
  .fit, .newest {
   margin_top, margin_bottom := editor.fit_autoscroll_margins(visible_lines, target_bottom - target_top, sticky_headers)
   effective_top := math.max(0.0, target_top - margin_top - f64(sticky_headers))
   effective_bottom := target_bottom + margin_bottom
   need_up := effective_top < position.y
   need_down := effective_bottom >= position.y + visible_lines
   if need_up && !need_down { position = ScrollPoint{position.x, effective_top} }
   else if !need_up && need_down { position = ScrollPoint{position.x, effective_bottom - visible_lines} }
   if need_up != need_down { autoscrolled = editor.set_scroll_position(position, requested.local, true) }
  }
  .center { position = ScrollPoint{position.x, math.max(0.0, target_top - margin)}; autoscrolled = editor.set_scroll_position(position, requested.local, true) }
  .focused { position = ScrollPoint{position.x, math.max(0.0, target_top - math.min(margin, editor.vertical_scroll_margin))}; autoscrolled = editor.set_scroll_position(position, requested.local, true) }
  .top { position = ScrollPoint{position.x, math.max(0.0, target_top)}; autoscrolled = editor.set_scroll_position(position, requested.local, true) }
  .bottom { position = ScrollPoint{position.x, math.max(0.0, target_bottom - visible_lines)}; autoscrolled = editor.set_scroll_position(position, requested.local, true) }
  .top_relative { position = ScrollPoint{position.x, target_top - auto.offset}; autoscrolled = editor.set_scroll_position(position, requested.local, true) }
 }
 editor.last_autoscroll = LastAutoscroll{editor.position, target_top, target_bottom, strategy}
 return true, editor_scrolled || autoscrolled
}
pub fn (editor &Editor) newest_selection() DisplayPoint {
 // Pending selections are newest; otherwise the caller's explicit newest index is used.
 if editor.pending.len > 0 { return editor.pending.last().head }
 return editor.selections[editor.newest_index()].head
}
fn (editor &Editor) newest_index() int {
 mut newest_ix := 0
 for i, selection in editor.selections {
  if selection.generation > editor.selections[newest_ix].generation { newest_ix = i }
 }
 return newest_ix
}
pub fn (editor &Editor) fit_autoscroll_margins(visible_lines f64, target_height f64, visible_sticky_headers int) (f64, f64) {
 if editor.auto_height { return 0, 0 }
 available := math.max(0.0, visible_lines - target_height - f64(visible_sticky_headers))
 top_space := math.floor(available / 2)
 return math.min(top_space, editor.vertical_scroll_margin), math.min(available - top_space, editor.vertical_scroll_margin)
}
pub fn (editor &Editor) visible_sticky_header_count_for_point(target DisplayPoint) int {
 if !editor.sticky_enabled || !editor.singleton_buffer { return 0 }
 mut ranges := editor.outline_ranges.clone()
 ranges.sort_with_compare(compare_ranges)
 mut previous := -1
 mut count := 0
 for item in ranges {
  row := item.start.row
  if row >= target.row { break }
  if previous == row { continue }
  previous = row
  if item.end.row <= target.row { continue }
  count++
 }
 return count
}
fn (layout &LineLayout) x_for_index(index int) f64 {
 if layout.x_positions.len == 0 { return 0 }
 return layout.x_positions[if index < 0 { 0 } else if index >= layout.x_positions.len { layout.x_positions.len - 1 } else { index }]
}
pub fn (mut editor Editor) autoscroll_horizontally(start_row int, viewport_width f64, scroll_width f64, em_advance f64, layouts &[]LineLayout, request ?Request) ?ScrollPoint {
 requested := request or { return none }
 assert em_advance > 0
 mut selections := editor.selections.clone()
 selections << editor.pending
 mut position := editor.position
 mut target_left := math.inf(1)
 mut target_right := f64(0)
 if editor.highlighted_row == none {
  for selection in selections {
   head := selection.head
   if head.row < start_row || head.row >= start_row + layouts.len { continue }
   line_index := head.row - start_row
   row_len := layouts[line_index].line_len
   start_column := if selection.start.row == head.row { selection.start.column } else { 0 }
   end_column := math.min(row_len, if selection.end.row == head.row { selection.end.column } else { row_len })
   mut candidate_left := layouts[line_index].x_for_index(start_column) + editor.gutter_margin
   mut candidate_right := layouts[line_index].x_for_index(end_column) + em_advance
   if candidate_right - candidate_left > viewport_width {
    candidate_left = layouts[line_index].x_for_index(head.column) + editor.gutter_margin
    candidate_right = layouts[line_index].x_for_index(math.min(row_len, head.column)) + em_advance
   }
   target_left = math.min(target_left, candidate_left)
   target_right = math.max(target_right, candidate_right)
  }
 } else { target_left = 0 }
 target_right = math.min(target_right, scroll_width)
 if target_right - target_left > viewport_width { return none }
 scroll_left := editor.position.x * em_advance
 scroll_right := scroll_left + viewport_width
 mut changed := false
 if target_left < scroll_left {
  position = ScrollPoint{target_left / em_advance, position.y}
  changed = editor.set_scroll_position(position, requested.local, true)
 } else if target_right > scroll_right {
  position = ScrollPoint{(target_right - viewport_width) / em_advance, position.y}
  changed = editor.set_scroll_position(position, requested.local, true)
 }
 if changed { return position }
 return none
}
pub fn (mut editor Editor) request_autoscroll(autoscroll Autoscroll) {
 editor.autoscroll_request = Request{autoscroll, true}
 editor.notifications++
}
pub fn (mut editor Editor) request_autoscroll_remotely(autoscroll Autoscroll) {
 editor.autoscroll_request = Request{autoscroll, false}
 editor.notifications++
}

fn compare_ranges(a &OutlineRange, b &OutlineRange) int {
 if a.start.row != b.start.row { return if a.start.row < b.start.row { -1 } else { 1 } }
 return if a.start.column < b.start.column { -1 } else if a.start.column > b.start.column { 1 } else { 0 }
}
