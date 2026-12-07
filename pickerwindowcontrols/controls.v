// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/picker/src/render/window_controls.rs.
module pickerwindowcontrols
import sync.arc

pub fn (side Side) id() string {
 return match side.kind {.left {'picker::render::window_controls::Left'} .right {'picker::render::window_controls::Right'} .middle {'picker::render::window_controls::Middle'} .bottom {'picker::render::window_controls::Bottom'} .left_corner {'picker::render::window_controls::LeftCorner'} .right_corner {'picker::render::window_controls::RightCorner'}}
}
/// The thickness of the grab strip along the picker's edge.
///
/// Expressed in rems so it scales with the user's UI font size.
pub fn handle_width(window &Window) f32 {return 0.375*window.rem_size}
pub fn handle_offset(window &Window) f32 {return handle_width(window)/2}
/// How far the grab strip is inset from the top and bottom corners so it doesn't overlap the
/// corner resize handles.
pub fn corner_clearance(window &Window) f32 {return 1.125*window.rem_size}
/// The resize cursor for this side's handle.
pub fn (side Side) cursor() Cursor {
 return match side.kind {
  .left,.right {.resize_column}
  .bottom {.resize_row}
  .left_corner {.resize_up_right_down_left}
  .right_corner {.resize_up_left_down_right}
  .middle {match side.layout {.hidden {panic('This resize handle is not drawn when the preview is hidden')} .below {.resize_row} .right {.resize_column}}}
 }
}
/// Places and sizes the grab strip along this side's edge.
pub fn (side Side) position(handle Handle,shape PositionAndShape,window &Window) Handle {
 width:=handle_width(window);offset:=handle_offset(window);clearance:=corner_clearance(window)
 return match side.kind {
  .left {Handle{...handle,top:0,bottom:clearance,width:width,left:-offset}}
  .right {Handle{...handle,top:0,bottom:clearance,width:width,right:-offset}}
  .bottom {Handle{...handle,left:clearance,right:clearance,height:width,bottom:-offset}}
  .left_corner {Handle{...handle,width:width,height:width,left:-offset,bottom:-offset}}
  .right_corner {Handle{...handle,width:width,height:width,right:-offset,bottom:-offset}}
  .middle {match side.layout {
   .hidden {panic('This resize handle is not drawn when the preview is hidden')}
   .below {Handle{...handle,left:clearance,right:clearance,height:width,bottom:shape.preview-offset}}
   .right {Handle{...handle,top:0,bottom:clearance,width:width,right:shape.preview-offset}}
  }}
 }
}
pub fn (side Side) current_position_and_shape(before PositionAndShape,movement Point) PositionAndShape {
 mut working:=before
 match side.kind {
  .left {working.left+=movement.x}
  .right {if side.layout==.right {working.preview+=movement.x};working.right+=movement.x}
  .middle {match side.layout {.hidden {panic('This resize handle is not drawn when the preview is hidden')} .below {working.preview-=movement.y} .right {working.preview-=movement.x}}}
  .bottom {if side.layout==.below {working.preview+=movement.y};working.bottom+=movement.y}
  .left_corner,.right_corner {
   match side.layout {.hidden {} .below {working.preview+=movement.y} .right {working.preview+=movement.x}}
   if side.kind==.left_corner {working.left+=movement.x}else{working.right+=movement.x}
   working.bottom+=movement.y
  }
 }
 return working
}
pub fn (side Side) clamp(working PositionAndShape,bounds &SizeBounds,layout ?Layout,window &Window,service &ShapeService) !PositionAndShape {
 mut result:=working
 if side.kind in [.left,.left_corner] {result=service.clamp_left_edge(result,bounds,layout,window)!}
 if side.kind in [.right,.right_corner] {result=service.clamp_right_edge(result,bounds,layout,window)!}
 if side.kind in [.bottom,.left_corner,.right_corner] {result=service.clamp_bottom_edge(result,bounds,layout,window)!}
 // The divider only moves the preview; the outer edges are unchanged.
 return service.clamp_divider(result,bounds,layout,window)!
}
pub fn (side Side) revert_to_default_size(shape Shape,default_shape &Centered,window &Window,service &ShapeService) !Shape {
 mut result:=shape
 if side.kind==.middle {return service.center_divider(result,side.layout,window)!}
 if side.kind in [.left,.right,.left_corner,.right_corner] {result=service.reset_width(result,default_shape)!}
 if side.kind in [.bottom,.left_corner,.right_corner] {result=service.reset_height(result,default_shape)!}
 return result
}
pub fn start_new(side Side,shape Shape,bounds &SizeBounds,layout ?Layout,window &Window,service &ShapeService) !ResizeDrag {
 // Before rendering we always clamp so the current shape may not be
 // within SizeBounds so use a clamped one
 return ResizeDrag{side:side,mouse_pos_before:window.mouse_position,shape_before:service.clamped_position_and_size(shape,layout,bounds,window)!}
}
pub fn render_resize_handle(side Side,shape Shape,bounds &SizeBounds,layout ?Layout,window &Window,service &ShapeService) !Handle {
 current:=service.clamped_position_and_size(shape,layout,bounds,window)!
 drag:=start_new(side,shape,bounds,layout,window,service)!
 return side.position(Handle{id:side.id(),cursor:side.cursor(),drag:drag},current,window)
}
/// Resizes the picker modal by dragging the handle on the given side or corner
pub fn render_resize(picker &arc.Arc[NativePicker],side Side,snapshot &PickerSnapshot,window &Window,service &ShapeService) !ResizeHandle {
 handle:=render_resize_handle(side,snapshot.shape,&snapshot.bounds,snapshot.layout,window,service)!
 return ResizeHandle{handle:handle,picker:picker.clone(),side:side}
}
pub fn (handle &ResizeHandle) drag_move(drag &ResizeDrag,mouse Point,window &Window,service &ShapeService,mut runtime PickerRuntime) ! {
 snapshot:=runtime.snapshot(handle.picker.get().id)!
 delta:=Point{x:mouse.x-drag.mouse_pos_before.x,y:mouse.y-drag.mouse_pos_before.y}
 working:=handle.side.current_position_and_shape(drag.shape_before,delta)
 clamped:=handle.side.clamp(working,&snapshot.bounds,snapshot.layout,window,service)!
 runtime.set_shape(handle.picker.get().id,Shape{resizing:true,position:clamped})!
 runtime.notify(handle.picker.get().id)
}
pub fn (handle &ResizeHandle) reset_size_to_default_on_double_click(click_count int,window &Window,service &ShapeService,mut runtime PickerRuntime) ! {
 if click_count<2 {return}
 snapshot:=runtime.snapshot(handle.picker.get().id)!
 shape:=handle.side.revert_to_default_size(snapshot.shape,&snapshot.default_shape,window,service)!
 position:=service.clamped_position_and_size(shape,snapshot.layout,&snapshot.bounds,window)!
 runtime.set_shape(handle.picker.get().id,Shape{resizing:true,position:position})!
 runtime.notify(handle.picker.get().id)
}
pub fn do_nothing(mut runtime PickerRuntime) {runtime.prevent_default();runtime.stop_propagation()}
