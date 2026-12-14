// SPDX-License-Identifier: GPL-3.0-or-later
// Ownership-mode translation of crates/editor/src/split_editor_view.rs.
module spliteditorview

import math
import sync.arc

pub const resize_handle_width = f32(8)
pub const file_header_height = u32(2)
pub const excerpt_header_height = u32(1)
pub const base_rem_size = f32(16)

pub struct Point {
pub:
 x f32
 y f32
}
pub struct Bounds {
pub:
 origin Point
 width f32
 height f32
}
pub enum FontUnit { pixels rems }
pub struct Style {
pub:
 font_size f32 = 14
 font_unit FontUnit
 line_height f32 = 20
 scrollbar_width f32 = 12
 separator_color u32
 background_color u32
}
struct Ratio {
mut:
 left f32 = 0.5
}
pub struct SplitEditorState {
mut:
 ratio shared Ratio
}
pub fn new_state() arc.Arc[SplitEditorState] { return arc.new(SplitEditorState{ratio: Ratio{}}) }
pub fn (state &SplitEditorState) left_ratio() f32 { rlock state.ratio { return state.ratio.left } }
pub fn (state &SplitEditorState) right_ratio() f32 { return 1 - state.left_ratio() }
pub fn (state &SplitEditorState) on_drag_move(position Point, bounds Bounds) {
 ratio := (position.x - bounds.origin.x) / bounds.width
 lock state.ratio { state.ratio.left = math.clamp(ratio, f32(0.1), f32(0.9)) }
}
pub fn (state &SplitEditorState) on_double_click() { lock state.ratio { state.ratio.left = 0.5 } }

// The native editor allocation is retained until all view and callback owners go away.
pub struct EditorResource implements Drop {
pub:
 id u64
 release fn (u64) = fn (_ u64) {}
}
@[markused]
fn (mut editor EditorResource) drop() { editor.release(editor.id) }
pub fn editor_handle(id u64, release fn (u64)) arc.Arc[EditorResource] {
 return arc.new(EditorResource{id:id, release:release})
}
pub struct SplitEditorView implements Owned {
pub:
 lhs arc.Arc[EditorResource] @[required]
 rhs arc.Arc[EditorResource] @[required]
 state arc.Arc[SplitEditorState] @[required]
 style Style
}
pub fn new_view(lhs arc.Arc[EditorResource], rhs arc.Arc[EditorResource], style Style, state arc.Arc[SplitEditorState]) SplitEditorView {
 return SplitEditorView{lhs:lhs, rhs:rhs, style:style, state:state}
}
pub struct ResizeHandle implements Owned {
pub:
 id string = 'split-resize-container'
 width f32 = 1
 hit_width f32 = resize_handle_width
 hit_left f32 = -resize_handle_width / 2
 separator_color u32
 state arc.Arc[SplitEditorState] @[required]
}
pub fn render_resize_handle(state &arc.Arc[SplitEditorState], separator_color u32) ResizeHandle {
 return ResizeHandle{separator_color:separator_color, state:state.clone()}
}
pub fn (handle &ResizeHandle) click(count int) bool {
 if count >= 2 { handle.state.get().on_double_click() }
 return true // stop propagation, including a single click
}
pub struct RenderedSplit implements Owned {
pub:
 id string = 'split-editor-view-container'
 lhs arc.Arc[EditorResource] @[required]
 rhs arc.Arc[EditorResource] @[required]
 left_ratio f32
 right_ratio f32
 resize ResizeHandle @[required]
 drag_state arc.Weak[SplitEditorState] @[required]
 prepaint_order []int
 headers SplitBufferHeadersElement @[required]
}
pub fn (view SplitEditorView) render(lhs_autoscroll bool, rhs_autoscroll bool) RenderedSplit {
 assert view.lhs.get().id != 0, '`SplitEditorView` requires `SplittableEditor` to be in split mode'
 order := if !lhs_autoscroll && rhs_autoscroll { [2,1,0] } else { [0,1,2] }
 return RenderedSplit{
  lhs:view.lhs.clone(), rhs:view.rhs.clone()
  left_ratio:view.state.get().left_ratio(), right_ratio:view.state.get().right_ratio()
  resize:render_resize_handle(&view.state, view.style.separator_color)
  drag_state:view.state.downgrade(), prepaint_order:order
  headers:new_headers(view.lhs.clone(), view.rhs.clone(), view.style)
 }
}
pub fn (rendered &RenderedSplit) drag(position Point, bounds Bounds) {
 if state := rendered.drag_state.upgrade() { state.get().on_drag_move(position,bounds) }
}
// Registering a drop target ends the drag here; the ratio was
// already applied while dragging.
pub fn (rendered &RenderedSplit) drop_target() {}

pub struct Anchor {
pub:
 buffer_id u64
 offset u64
}
pub struct Selection implements IClone {
pub:
 id u64
 head Anchor
 buffers []u64
}
pub enum BlockKind { buffer_header folded_buffer excerpt_boundary custom spacer }
pub struct Excerpt {
pub:
 id u64
 buffer_id u64
}
pub struct Block {
pub:
 row u32
 height u32
 kind BlockKind
 excerpt Excerpt
}
pub struct Snapshot implements Owned, IClone {
pub:
 scroll_y f64
 max_row u32
 show_headers bool
 sticky ?Excerpt
 blocks []Block
 selections []Selection
}
pub struct EditorMetrics {
pub:
 horizontal_scrollbar bool
 right_margin f32
}
pub struct SplitBufferHeadersElement implements Owned {
pub:
 lhs arc.Arc[EditorResource] @[required]
 rhs arc.Arc[EditorResource] @[required]
 style Style
}
pub fn new_headers(lhs arc.Arc[EditorResource], rhs arc.Arc[EditorResource], style Style) SplitBufferHeadersElement {
 return SplitBufferHeadersElement{lhs:lhs,rhs:rhs,style:style}
}
pub fn (element &SplitBufferHeadersElement) id() ?string { return 'split-buffer-headers' }
pub fn (element &SplitBufferHeadersElement) source_location() ?string { return none }
pub struct LayoutStyle {
pub:
 absolute bool = true
 left_fraction f32
 top_fraction f32
 width_fraction f32 = 1
 height_fraction f32 = 1
}
pub struct Header implements Owned, IClone {
pub:
 excerpt Excerpt
 editor_id u64
 folded bool
 selected bool
 sticky bool
 jump_row u32
 jump_height u32
 latest_anchor ?Anchor
 gradient bool
 gradient_color u32
 gradient_solid_stop f32 = 0.6
 gradient_height f32
 font_size f32
 line_height f32
 rem_size ?f32
mut:
 origin Point
 width f32
 clip Bounds
}
pub struct PrepaintState implements Owned {
pub:
 content_bounds Bounds
mut:
 sticky []Header // zero or one owner; paint takes it exactly once
 non_sticky []Header
}
// Native GPUI calls are explicit integration boundaries; defaults fail visibly.
pub struct Host {
pub:
 request_layout fn (LayoutStyle) !u64 = missing_layout
 prepaint fn (&Header) ! = missing_prepaint
 paint fn (&Header) ! = missing_paint
}
fn missing_layout(_ LayoutStyle) !u64 { return error('missing GPUI window.request_layout adapter') }
fn missing_prepaint(_ &Header) ! { return error('missing GPUI element.prepaint_as_root adapter') }
fn missing_paint(_ &Header) ! { return error('missing GPUI element.paint adapter') }
pub fn (element &SplitBufferHeadersElement) request_layout(host &Host) !u64 { return host.request_layout(LayoutStyle{}) }
pub fn (element &SplitBufferHeadersElement) rem_size() ?f32 {
 return match element.style.font_unit {
  .pixels { element.style.font_size * (1 + (1 - 14 / base_rem_size)) }
  .rems { element.style.font_size * base_rem_size }
 }
}
pub fn (element &SplitBufferHeadersElement) content_bounds(bounds Bounds, left EditorMetrics, right EditorMetrics) Bounds {
 // Left hand side and right hand side horizontal scrollbars are
 // independent, so we clip the bottom if either is visible.
 height := if left.horizontal_scrollbar || right.horizontal_scrollbar {element.style.scrollbar_width} else {f32(0)}
 return Bounds{origin:bounds.origin,width:bounds.width,height:math.max(f32(0),bounds.height-height)}
}
pub struct SelectionInfo implements Owned {
pub:
 selected map[u64]bool
 latest map[u64]Anchor
}
pub fn (element &SplitBufferHeadersElement) compute_selection_info(snapshot &Snapshot) SelectionInfo {
 mut selected := map[u64]bool{}
 mut latest := map[u64]Anchor{}
 mut ids := map[u64]u64{}
 for selection in snapshot.selections {
  for id in selection.buffers { selected[id]=true }
  if selection.head.buffer_id != 0 {
   id:=selection.head.buffer_id
   if id !in ids || selection.id > ids[id] { ids[id]=selection.id; latest[id]=selection.head }
  }
 }
 return SelectionInfo{selected:selected,latest:latest}
}
pub fn (element &SplitBufferHeadersElement) prepaint(bounds Bounds, snapshot &Snapshot, left EditorMetrics, right EditorMetrics, host &Host) !PrepaintState {
 if bounds.width <= 0 || bounds.height <= 0 { return PrepaintState{content_bounds:bounds} }
 return element.prepaint_inner(bounds,snapshot,left,right,host)
}
pub fn (element &SplitBufferHeadersElement) prepaint_inner(bounds Bounds,snapshot &Snapshot,left EditorMetrics,right EditorMetrics,host &Host) !PrepaintState {
 line_height:=element.style.line_height
 // Compute right margin to avoid overlapping the scrollbar
 content:=element.content_bounds(bounds,left,right)
 width:=math.max(f32(0),content.width-right.right_margin)
 visible:=content.height/line_height
 start:=u32(math.min(math.max(f64(0),math.floor(snapshot.scroll_y)),f64(snapshot.max_row)))
 end:=u32(math.min(math.max(f64(0),math.ceil(snapshot.scroll_y+visible)),f64(snapshot.max_row)+1))
 info:=element.compute_selection_info(snapshot)
 mut sticky:=[]Header{}
 if snapshot.show_headers { if excerpt:=snapshot.sticky { sticky << element.build_sticky_header(excerpt,snapshot,content,width,line_height,&info,start,end,host)! } }
 headers:=element.build_non_sticky_headers(snapshot,content,width,line_height,&info,start,end,host)!
 return PrepaintState{content_bounds:content,sticky:sticky,non_sticky:headers}
}
pub fn (element &SplitBufferHeadersElement) build_sticky_header(excerpt Excerpt,snapshot &Snapshot,bounds Bounds,width f32,line_height f32,info &SelectionInfo,start u32,end u32,host &Host) !Header {
 mut origin:=bounds.origin
 for block in snapshot.blocks {
  if block.row < start || block.row >= end || block.kind != .buffer_header { continue }
  if block.row <= u32(math.max(f64(0),snapshot.scroll_y)) { continue }
  max_row:=if block.row < file_header_height {u32(0)} else {block.row-file_header_height}
  offset:=snapshot.scroll_y-f64(max_row)
  if offset>0 { origin=Point{x:origin.x,y:origin.y-f32(offset)*line_height} }
  break
 }
 latest:=if excerpt.buffer_id in info.latest { ?Anchor(info.latest[excerpt.buffer_id]) } else { ?Anchor(none) }
 mut header:=Header{font_size:element.style.font_size,line_height:element.style.line_height,rem_size:element.rem_size(),excerpt:excerpt,editor_id:element.rhs.get().id,selected:info.selected[excerpt.buffer_id],sticky:true,jump_row:u32(math.max(f64(0),snapshot.scroll_y)),jump_height:file_header_height+excerpt_header_height,latest_anchor:latest,gradient:true,gradient_color:element.style.background_color,gradient_height:f32(file_header_height)*line_height}
 prepaint_header(mut header,origin,width,bounds,host)!
 return header
}
pub fn (element &SplitBufferHeadersElement) build_non_sticky_headers(snapshot &Snapshot,bounds Bounds,width f32,line_height f32,info &SelectionInfo,start u32,end u32,host &Host) ![]Header {
 mut headers:=[]Header{}
 for block in snapshot.blocks {
  if block.row < start || block.row >= end { continue }
  match block.kind {
   .buffer_header { if sticky:=snapshot.sticky { if sticky==block.excerpt {continue} } }
   .folded_buffer {}
   // ExcerptBoundary is just a separator line, not a buffer header
   .excerpt_boundary,.custom,.spacer {continue}
  }
  latest:=if block.excerpt.buffer_id in info.latest { ?Anchor(info.latest[block.excerpt.buffer_id]) } else { ?Anchor(none) }
  mut header:=Header{font_size:element.style.font_size,line_height:element.style.line_height,rem_size:element.rem_size(),excerpt:block.excerpt,editor_id:element.rhs.get().id,folded:block.kind==.folded_buffer,selected:info.selected[block.excerpt.buffer_id],jump_row:block.row,jump_height:block.height,latest_anchor:latest}
  origin:=Point{x:bounds.origin.x,y:bounds.origin.y+f32((f64(block.row)-snapshot.scroll_y)*line_height)}
  prepaint_header(mut header,origin,width,bounds,host)!
  headers << header
 }
 return headers
}
pub fn prepaint_header(mut header Header, origin Point, width f32, bounds Bounds, host &Host) ! {
 header.origin=origin;header.width=width;header.clip=bounds
 host.prepaint(&header)!
}
pub fn (element &SplitBufferHeadersElement) paint(mut state PrepaintState, host &Host) ! {
 for header in state.non_sticky { host.paint(&header)! }
 if state.sticky.len>0 { header:=state.sticky.pop(); host.paint(&header)! }
}
