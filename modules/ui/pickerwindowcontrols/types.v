// SPDX-License-Identifier: GPL-3.0-or-later
module pickerwindowcontrols
import sync.arc

pub enum Layout { hidden below right }
pub enum SideKind { left right middle bottom left_corner right_corner }
pub enum Cursor { resize_column resize_row resize_up_right_down_left resize_up_left_down_right }
pub struct Point implements Copy {pub: x f32 y f32}
pub struct Window implements Copy {pub: rem_size f32=16 mouse_position Point}
pub struct PositionAndShape implements Copy {pub mut: left f32 right f32 top f32 bottom f32 preview f32}
pub struct Centered implements Copy {pub: width f32 height f32 preview f32}
pub struct Shape implements Copy {pub mut: resizing bool position PositionAndShape centered Centered}
pub struct SizeBounds implements Copy {pub: max_width f32 max_height f32 min_results_width f32 min_results_height f32 min_preview_width f32 min_preview_height f32}
// The sibling shape module owns viewport-relative sizing and clamp policy.
// This port preserves the exact order of those calls through a typed adapter.
pub interface ShapeService {
 clamped_position_and_size(Shape,?Layout,&SizeBounds,&Window) !PositionAndShape
 clamp_left_edge(PositionAndShape,&SizeBounds,?Layout,&Window) !PositionAndShape
 clamp_right_edge(PositionAndShape,&SizeBounds,?Layout,&Window) !PositionAndShape
 clamp_bottom_edge(PositionAndShape,&SizeBounds,?Layout,&Window) !PositionAndShape
 clamp_divider(PositionAndShape,&SizeBounds,?Layout,&Window) !PositionAndShape
 reset_width(Shape,&Centered) !Shape
 reset_height(Shape,&Centered) !Shape
 center_divider(Shape,Layout,&Window) !Shape
}
pub struct MissingShapeService {}
pub fn (_ MissingShapeService) clamped_position_and_size(_ Shape,_ ?Layout,_ &SizeBounds,_ &Window) !PositionAndShape {return error('picker shape adapter unavailable')}
pub fn (_ MissingShapeService) clamp_left_edge(_ PositionAndShape,_ &SizeBounds,_ ?Layout,_ &Window) !PositionAndShape {return error('picker left-edge clamp adapter unavailable')}
pub fn (_ MissingShapeService) clamp_right_edge(_ PositionAndShape,_ &SizeBounds,_ ?Layout,_ &Window) !PositionAndShape {return error('picker right-edge clamp adapter unavailable')}
pub fn (_ MissingShapeService) clamp_bottom_edge(_ PositionAndShape,_ &SizeBounds,_ ?Layout,_ &Window) !PositionAndShape {return error('picker bottom-edge clamp adapter unavailable')}
pub fn (_ MissingShapeService) clamp_divider(_ PositionAndShape,_ &SizeBounds,_ ?Layout,_ &Window) !PositionAndShape {return error('picker divider clamp adapter unavailable')}
pub fn (_ MissingShapeService) reset_width(_ Shape,_ &Centered) !Shape {return error('picker width-reset adapter unavailable')}
pub fn (_ MissingShapeService) reset_height(_ Shape,_ &Centered) !Shape {return error('picker height-reset adapter unavailable')}
pub fn (_ MissingShapeService) center_divider(_ Shape,_ Layout,_ &Window) !Shape {return error('picker divider-reset adapter unavailable')}
pub struct NativePicker implements Drop {pub: id u64 release fn(u64) @[required]}
pub fn (mut picker NativePicker) drop() {picker.release(picker.id)}
pub struct PickerSnapshot implements Copy {pub: shape Shape bounds SizeBounds default_shape Centered layout ?Layout}
pub interface PickerRuntime {
 snapshot(u64) !PickerSnapshot
mut:
 set_shape(u64,Shape) !
 notify(u64)
 prevent_default()
 stop_propagation()
}
pub struct Side implements Copy {pub: kind SideKind layout Layout=.hidden}
pub struct DragPreview implements Copy {}
pub fn (_ DragPreview) render() string {return 'div'}
pub struct ResizeDrag implements Copy {pub: side Side shape_before PositionAndShape mouse_pos_before Point}
pub struct Handle {
pub:
 id string
 absolute bool=true
 cursor Cursor
 top ?f32
 bottom ?f32
 left ?f32
 right ?f32
 width ?f32
 height ?f32
 block_mouse_except_scroll bool=true
 left_mouse_down_handler bool=true
 drag ResizeDrag
}
pub struct ResizeHandle {
pub:
 handle Handle
 picker arc.Arc[NativePicker]
 side Side
}
