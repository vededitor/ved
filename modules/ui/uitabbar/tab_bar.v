// SPDX-License-Identifier: GPL-3.0-or-later
module uitabbar

import ui
import math

pub struct TabBar {
 id string
mut:
 start_children []ui.Element
 children []ui.Element
 end_children []ui.Element
 scroll_offset f64
}
pub struct Theme {
pub:
 background u32
 border u32
 height f64
 spacing f64
 padding f64
}

pub fn new(id string) TabBar { return TabBar{id: id} }
pub fn (mut bar TabBar) track_scroll(offset f64) { bar.scroll_offset = math.max(0, offset) }
pub fn (mut bar TabBar) start_child(child ui.Element) { bar.start_children << child }
pub fn (mut bar TabBar) child(child ui.Element) { bar.children << child }
pub fn (mut bar TabBar) end_child(child ui.Element) { bar.end_children << child }
pub fn (mut bar TabBar) start_children(items []ui.Element) {
 mut remaining := items
 remaining.reverse_in_place()
 for remaining.len > 0 { bar.start_children << remaining.pop() }
}
pub fn (mut bar TabBar) extend(items []ui.Element) {
 mut remaining := items
 remaining.reverse_in_place()
 for remaining.len > 0 { bar.children << remaining.pop() }
}
pub fn (mut bar TabBar) end_children(items []ui.Element) {
 mut remaining := items
 remaining.reverse_in_place()
 for remaining.len > 0 { bar.end_children << remaining.pop() }
}
fn total_width(elements &[]ui.Element, gap f64, pad f64) f64 {
 if elements.len == 0 { return 0 }
 mut width := 2 * pad + f64(elements.len - 1) * gap
 for i in 0 .. elements.len { width += elements[i].frame.width }
 return width
}

// Render horizontal start/end groups around the scrollable tab region.
// The host supplies the current scroll offset and clips the middle viewport.
fn layout_group(elements []ui.Element, offset f64, height f64, gap f64, padding f64) []ui.Element {
 mut result := []ui.Element{}
 mut remaining := elements
 remaining.reverse_in_place()
 mut x := padding - offset
 for remaining.len > 0 {
  element := remaining.pop()
  width := element.frame.width
  result << ui.view('', ui.rect(x, 0, width, height), ui.BoxStyle{transparent: true}, [element])
  x += width + gap
 }
 return result
}

pub fn (bar TabBar) render(frame ui.Rect, theme Theme) ui.Element {
 left_width := total_width(&bar.start_children, theme.spacing, theme.padding)
 right_width := total_width(&bar.end_children, theme.spacing, theme.padding)
 middle_width := math.max(0, frame.width - left_width - right_width)
 max_offset := math.max(0, total_width(&bar.children, 0, 0) - middle_width)
 offset := math.min(bar.scroll_offset, max_offset)
 mut groups := []ui.Element{}
 if bar.start_children.len > 0 {
  groups << ui.view('tab-bar-start', ui.rect(0,0,left_width,theme.height), ui.BoxStyle{border_bottom: 1, border_right: 1, border_color: theme.border}, layout_group(bar.start_children,0,theme.height,theme.spacing,theme.padding))
 }
 groups << ui.view('tabs', ui.rect(left_width,0,middle_width,theme.height), ui.BoxStyle{border_bottom:1,border_color:theme.border}, layout_group(bar.children,offset,theme.height,0,0))
 if bar.end_children.len > 0 {
  groups << ui.view('tab-bar-end',ui.rect(frame.width-right_width,0,right_width,theme.height),ui.BoxStyle{border_bottom:1,border_left:1,border_color:theme.border},layout_group(bar.end_children,0,theme.height,theme.spacing,theme.padding))
 }
 return ui.view(bar.id,ui.rect(frame.x,frame.y,frame.width,theme.height),ui.BoxStyle{bg:theme.background},groups)
}
pub fn description() string {
 return 'A horizontal bar containing tabs for navigation between different views or sections.'
}
pub fn scope() string { return 'Navigation' }
