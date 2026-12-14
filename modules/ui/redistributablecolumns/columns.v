// SPDX-License-Identifier: GPL-3.0-or-later
module redistributablecolumns

import sync.arc

pub const resize_column_width = f32(8)
pub const resize_divider_width = f32(1)
pub enum ResizeKind { fixed resizable minimum }
pub struct TableResizeBehavior {
pub:
 kind ResizeKind
 minimum f32
}
pub fn (behavior TableResizeBehavior) is_resizable() bool { return behavior.kind != .fixed }
pub fn (behavior TableResizeBehavior) min_size() ?f32 {
 return match behavior.kind { .fixed { none } .resizable { f32(0.05) } .minimum { behavior.minimum } }
}
pub enum LengthKind { fraction pixels rems auto_length }
pub struct Length {
pub:
 kind LengthKind
 value f32
}
pub struct DraggedColumn {
pub:
 col_idx int
 state_id u64
}
pub struct Bounds {
pub:
 left f32
 right f32
}
pub struct DragMoveEvent {
pub:
 payload DraggedColumn
 x f32
 bounds Bounds
}
pub struct RedistributableColumnsState {
 initial []Length
 behavior []TableResizeBehavior
pub mut:
 committed []Length
 preview []Length
 container_width f32
}
pub fn new(cols int, initial_widths []Length, resize_behavior []TableResizeBehavior) RedistributableColumnsState {
 assert cols >= 0 && initial_widths.len == cols && resize_behavior.len == cols
 return RedistributableColumnsState{initial: initial_widths.clone(), committed: initial_widths.clone(), preview: initial_widths, behavior: resize_behavior}
}
pub fn (state &RedistributableColumnsState) cols() int { return state.committed.len }
pub fn (state &'a RedistributableColumnsState) initial_widths['a]() &'a []Length { return &state.initial }
pub fn (state &'a RedistributableColumnsState) preview_widths['a]() &'a []Length { return &state.preview }
pub fn (state &'a RedistributableColumnsState) resize_behavior['a]() &'a []TableResizeBehavior { return &state.behavior }
pub fn (state &RedistributableColumnsState) widths_to_render() []Length { return state.preview.clone() }
pub fn (state &RedistributableColumnsState) preview_fractions(rem_size f32) []f32 {
 mut result := []f32{cap: state.preview.len}
 for length in state.preview {
  result << if state.container_width > 0 { get_fraction(length, state.container_width, rem_size) } else if length.kind == .fraction { length.value } else { f32(0) }
 }
 return result
}
pub fn (state &RedistributableColumnsState) cached_container_width() f32 { return state.container_width }
pub fn (mut state RedistributableColumnsState) set_cached_container_width(width f32) { state.container_width = width }
pub fn (mut state RedistributableColumnsState) commit_preview() { state.committed = state.preview.clone() }
pub fn (mut state RedistributableColumnsState) reset_column_to_initial_width(index int, rem_size f32) {
 if state.container_width <= 0 { return }
 mut initial := []f32{cap: state.initial.len}
 mut widths := []f32{cap: state.committed.len}
 for value in state.initial { initial << get_fraction(value, state.container_width, rem_size) }
 for value in state.committed { widths << get_fraction(value, state.container_width, rem_size) }
 updated := reset_to_initial_size(index, widths, initial, &state.behavior)
 mut next := []Length{cap: updated.len}
 for value in updated { next << Length{kind: .fraction, value: value} }
 state.committed = next
 state.preview = state.committed.clone()
}
pub fn get_fraction(length Length, bounds_width f32, rem_size f32) f32 {
 return match length.kind { .pixels { length.value / bounds_width } .rems { length.value * rem_size / bounds_width } .fraction { length.value } .auto_length { f32(0) } }
}
pub fn reset_to_initial_size(index int, values []f32, initial_sizes []f32, behavior &[]TableResizeBehavior) []f32 {
 mut widths := values.clone()
 assert index >= 0 && index < widths.len && widths.len == initial_sizes.len && behavior.len == widths.len
 diff := initial_sizes[index] - widths[index]
 mut initial_left := f32(0)
 mut current_left := f32(0)
 mut initial_right := f32(0)
 mut current_right := f32(0)
 for i in 0 .. index { initial_left += initial_sizes[i]; current_left += widths[i] }
 for i in index + 1 .. widths.len { initial_right += initial_sizes[i]; current_right += widths[i] }
 left_diff := initial_left - current_left
 right_diff := initial_right - current_right
 go_left_first := if diff < 0 { left_diff > right_diff } else { left_diff < right_diff }
 if !go_left_first {
  remaining := propagate_resize_diff(diff, index, mut widths, behavior, 1)
  if remaining != 0 && index > 0 { propagate_resize_diff(remaining, index, mut widths, behavior, -1) }
 } else {
  remaining := propagate_resize_diff(diff, index, mut widths, behavior, -1)
  if remaining != 0 { propagate_resize_diff(remaining, index, mut widths, behavior, 1) }
 }
 return widths
}
pub fn (mut state RedistributableColumnsState) on_drag_move(event &DragMoveEvent, hidden &[]bool, rem_size f32) {
 width := event.bounds.right - event.bounds.left
 if width <= 0 { return }
 mut widths := []f32{cap: state.committed.len}
 for value in state.committed { widths << get_fraction(value, width, rem_size) }
 next := compute_drag_preview(widths, &state.behavior, hidden, event.payload.col_idx, (event.x - event.bounds.left) / width, resize_divider_width / width)
 mut preview := []Length{cap: next.len}
 for value in next { preview << Length{kind: .fraction, value: value} }
 state.preview = preview
}
pub fn compute_drag_preview(values []f32, behavior &[]TableResizeBehavior, hidden &[]bool, col_idx int, drag_fraction f32, divider_width f32) []f32 {
 mut widths := values.clone()
 mut visible := []int{}
 mut position := -1
 for i in 0 .. widths.len { if !is_column_hidden(hidden, i) { if i == col_idx { position = visible.len }; visible << i } }
 if position < 0 { return widths }
 mut total := f32(0)
 mut visible_sum := f32(0)
 for value in widths { total += value }
 for i in visible { visible_sum += widths[i] }
 scale := if visible_sum > 0 { total / visible_sum } else { f32(1) }
 mut rendered := []f32{cap: visible.len}
 mut resize := []TableResizeBehavior{cap: visible.len}
 for i in visible { rendered << widths[i] * scale; resize << behavior[i] }
 mut col_position := f32(0)
 for i in 0 .. position + 1 { col_position += rendered[i] + divider_width }
 mut total_length_ratio := col_position
 for i in position + 1 .. rendered.len { total_length_ratio += rendered[i] }
 total_length_ratio += f32(rendered.len - 1 - position) * divider_width
 diff := drag_fraction * total_length_ratio - col_position - divider_width / 2
 drag_column_handle(diff, position, mut rendered, &resize)
 for vi, index in visible { widths[index] = rendered[vi] / scale }
 return widths
}
pub fn drag_column_handle(diff f32, col_idx int, mut widths []f32, behavior &[]TableResizeBehavior) {
 if diff > 0 { propagate_resize_diff(diff, col_idx, mut widths, behavior, 1) }
 else { propagate_resize_diff(-diff, col_idx + 1, mut widths, behavior, -1) }
}
pub fn propagate_resize_diff(diff f32, col_idx int, mut widths []f32, behavior &[]TableResizeBehavior, direction int) f32 {
 assert widths.len == behavior.len
 if col_idx < 0 || col_idx >= widths.len { return diff }
 _ := behavior[col_idx].min_size() or { return diff }
 if col_idx == 0 && direction < 0 { return diff }
 step := if direction < 0 { -1 } else { 1 }
 mut current := col_idx + step
 mut remaining := diff
 for remaining != 0 && current >= 0 && current < widths.len {
  minimum := behavior[current].min_size() or { current += step; continue }
  current_width := widths[current] - remaining
  widths[current] = current_width
  if minimum > current_width { remaining = minimum - current_width; widths[current] = minimum }
  else { remaining = 0; break }
  current += step
 }
 widths[col_idx] += diff - remaining
 return remaining
}
pub fn is_column_hidden(hidden &[]bool, index int) bool { return index >= 0 && index < hidden.len && hidden[index] }
pub fn redistribute_hidden_widths(widths &[]Length, hidden &[]bool) []Length {
 mut has_hidden := false
 mut total := f32(0)
 mut visible := f32(0)
 for i, width in widths {
  has_hidden = has_hidden || is_column_hidden(hidden, i)
  if width.kind == .fraction { total += width.value; if !is_column_hidden(hidden, i) { visible += width.value } }
 }
 if !has_hidden { return widths.clone() }
 scale := if visible > 0 { total / visible } else { f32(1) }
 mut result := []Length{cap: widths.len}
 for i, width in widths { result << if width.kind == .fraction && !is_column_hidden(hidden, i) { Length{kind: .fraction, value: width.value * scale} } else { *width } }
 return result
}
pub fn redistribute_hidden_fractions(values &[]f32, hidden &[]bool) []f32 {
 mut has_hidden := false
 mut total := f32(0)
 mut visible := f32(0)
 for i in 0 .. values.len { total += values[i]; if is_column_hidden(hidden, i) { has_hidden = true } else { visible += values[i] } }
 if !has_hidden { return values.clone() }
 scale := if visible > 0 { total / visible } else { f32(1) }
 mut result := []f32{cap: values.len}
 for i in 0 .. values.len { result << if is_column_hidden(hidden, i) { values[i] } else { values[i] * scale } }
 return result
}

// Typed GPUI entity boundary. The native host supplies these operations; clones
// retain the same entity owner and weak headers never prolong its lifetime.
pub struct ColumnSnapshot {
pub:
 widths []Length
 behavior []TableResizeBehavior
}
pub enum StateKind { redistributable resizable }
pub struct ColumnsBackend implements Drop {
pub:
 id u64
 read fn (u64) !ColumnSnapshot @[required]
 reset fn (u64, StateKind, int, f32) ! @[required]
 drag fn (u64, DragMoveEvent, []bool, f32) ! @[required]
 cache_width fn (u64, f32) ! @[required]
 commit fn (u64) ! @[required]
 notify fn (u64) @[required]
 release fn (u64) @[required]
}
pub fn (mut backend ColumnsBackend) drop() { backend.release(backend.id) }
pub struct ColumnsEntity {
pub:
 owner arc.Arc[ColumnsBackend]
}
pub fn (entity &ColumnsEntity) clone() ColumnsEntity { return ColumnsEntity{owner: entity.owner.clone()} }
pub struct HeaderResizeInfo {
 owner arc.Weak[ColumnsBackend]
 kind StateKind
pub:
 resize_behavior []TableResizeBehavior
}
pub fn from_redistributable(entity &ColumnsEntity) !HeaderResizeInfo {
 backend := entity.owner.get()
 snapshot := backend.read(backend.id)!
 return HeaderResizeInfo{owner: entity.owner.downgrade(), kind: .redistributable, resize_behavior: snapshot.behavior.clone()}
}
pub fn from_resizable(entity &ColumnsEntity) !HeaderResizeInfo {
 backend := entity.owner.get()
 snapshot := backend.read(backend.id)!
 return HeaderResizeInfo{owner: entity.owner.downgrade(), kind: .resizable, resize_behavior: snapshot.behavior.clone()}
}
pub fn (header &HeaderResizeInfo) reset_column(index int, rem_size f32) {
 strong := header.owner.upgrade() or { return }
 backend := strong.get()
 backend.reset(backend.id, header.kind, index, rem_size) or { return }
 backend.notify(backend.id)
}
pub struct ColumnsBinding {
 entity ColumnsEntity
 hidden []bool
}
pub fn bind_redistributable_columns(entity ColumnsEntity, hidden []bool) ColumnsBinding { return ColumnsBinding{entity: entity, hidden: hidden} }
pub fn (binding &ColumnsBinding) drag_move(event &DragMoveEvent, rem_size f32) ! {
 backend := binding.entity.owner.get()
 if event.payload.state_id != backend.id { return }
 backend.drag(backend.id, *event, binding.hidden.clone(), rem_size)!
}
pub fn (binding &ColumnsBinding) children_prepainted(bounds &[]Bounds) ! {
 width := child_bounds_width(bounds) or { return }
 backend := binding.entity.owner.get()
 backend.cache_width(backend.id, width)!
}
pub fn (binding &ColumnsBinding) drop_column() ! {
 backend := binding.entity.owner.get()
 backend.commit(backend.id)!
}
pub struct ResizeSpacer {
pub:
 width Length
 full_height bool = true
}
pub struct ResizeDivider {
 entity ColumnsEntity
pub:
 col_idx int
 resizable bool
 width f32 = resize_divider_width
 handle_width f32 = resize_column_width
 handle_left_offset f32 = -0.5
 border_opacity f32 = 0.8
pub mut:
 highlighted bool
}
pub fn render_column_resize_divider(entity ColumnsEntity, col_idx int, resizable bool) ResizeDivider {
 return ResizeDivider{entity: entity, col_idx: col_idx, resizable: resizable}
}
pub fn (mut divider ResizeDivider) hover(value bool) { if divider.resizable { divider.highlighted = value } }
pub fn (divider &ResizeDivider) click(count int, rem_size f32) !bool {
 if !divider.resizable { return false }
 if count >= 2 {
  backend := divider.entity.owner.get()
  backend.reset(backend.id, .redistributable, divider.col_idx, rem_size)!
  backend.notify(backend.id)
 }
 return true
}
pub fn (mut divider ResizeDivider) start_drag() ?DraggedColumn {
 if !divider.resizable { return none }
 divider.highlighted = true
 return DraggedColumn{col_idx: divider.col_idx, state_id: divider.entity.owner.get().id}
}
pub fn (mut divider ResizeDivider) finish_drag() ! {
 if !divider.resizable { return }
 divider.highlighted = false
 backend := divider.entity.owner.get()
 backend.commit(backend.id)!
}
pub struct ResizeLayout {
pub:
 id string = 'resize-handles'
 absolute bool = true
 inset_zero bool = true
 full_width bool = true
 spacers []ResizeSpacer
 dividers []ResizeDivider
 visible_columns []int
}
pub fn render_redistributable_columns_resize_handles(entity &ColumnsEntity, hidden &[]bool) !ResizeLayout {
 backend := entity.owner.get()
 snapshot := backend.read(backend.id)!
 widths := redistribute_hidden_widths(&snapshot.widths, hidden)
 mut visible := []int{}
 for i in 0 .. widths.len { if !is_column_hidden(hidden, i) { visible << i } }
 mut spacers := []ResizeSpacer{cap: visible.len}
 mut dividers := []ResizeDivider{}
 for position, index in visible {
  spacers << resize_spacer(widths[index])
  if position + 1 == visible.len { continue }
  dividers << render_column_resize_divider(entity.clone(), index, snapshot.behavior[index].is_resizable())
 }
 return ResizeLayout{spacers: spacers, dividers: dividers, visible_columns: visible}
}
pub fn resize_spacer(width Length) ResizeSpacer { return ResizeSpacer{width: width} }
pub fn child_bounds_width(bounds &[]Bounds) ?f32 {
 if bounds.len == 0 { return none }
 mut left := bounds[0].left
 mut right := bounds[0].right
 for bound in bounds[1..] { left = f32_min(left, bound.left); right = f32_max(right, bound.right) }
 return right - left
}
fn f32_min(a f32, b f32) f32 { return if a < b { a } else { b } }
fn f32_max(a f32, b f32) f32 { return if a > b { a } else { b } }
