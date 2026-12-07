// vtest vflags: -ownership
module pickerwindowcontrols
import sync.arc

struct ShapeAdapter {}
fn (_ ShapeAdapter) clamped_position_and_size(shape Shape,_ ?Layout,_ &SizeBounds,_ &Window) !PositionAndShape {return shape.position}
fn (_ ShapeAdapter) clamp_left_edge(shape PositionAndShape,_ &SizeBounds,_ ?Layout,_ &Window) !PositionAndShape {return PositionAndShape{...shape,preview:shape.preview*10+1}}
fn (_ ShapeAdapter) clamp_right_edge(shape PositionAndShape,_ &SizeBounds,_ ?Layout,_ &Window) !PositionAndShape {return PositionAndShape{...shape,preview:shape.preview*10+2}}
fn (_ ShapeAdapter) clamp_bottom_edge(shape PositionAndShape,_ &SizeBounds,_ ?Layout,_ &Window) !PositionAndShape {return PositionAndShape{...shape,preview:shape.preview*10+3}}
fn (_ ShapeAdapter) clamp_divider(shape PositionAndShape,_ &SizeBounds,_ ?Layout,_ &Window) !PositionAndShape {return PositionAndShape{...shape,preview:shape.preview*10+4}}
fn (_ ShapeAdapter) reset_width(shape Shape,default_shape &Centered) !Shape {return Shape{...shape,position:PositionAndShape{...shape.position,right:default_shape.width}}}
fn (_ ShapeAdapter) reset_height(shape Shape,default_shape &Centered) !Shape {return Shape{...shape,position:PositionAndShape{...shape.position,bottom:default_shape.height}}}
fn (_ ShapeAdapter) center_divider(shape Shape,_ Layout,_ &Window) !Shape {return Shape{...shape,position:PositionAndShape{...shape.position,preview:0.5}}}
struct Runtime {mut: current PickerSnapshot notices int prevented bool stopped bool}
fn (runtime &Runtime) snapshot(_ u64) !PickerSnapshot {return runtime.current}
fn (mut runtime Runtime) set_shape(_ u64,shape Shape) ! {runtime.current=PickerSnapshot{...runtime.current,shape:shape}}
fn (mut runtime Runtime) notify(_ u64) {runtime.notices++}
fn (mut runtime Runtime) prevent_default() {runtime.prevented=true}
fn (mut runtime Runtime) stop_propagation() {runtime.stopped=true}
fn test_handle_geometry_scales_and_positions_dividers() {
 window:=Window{rem_size:20}
 shape:=PositionAndShape{preview:40}
 assert handle_width(&window)==7.5
 assert handle_offset(&window)==3.75
 assert corner_clearance(&window)==22.5
 left:=Side{kind:.left}.position(Handle{},shape,&window)
 assert left.left==?f32(-3.75) && left.bottom==?f32(22.5)
 right:=Side{kind:.right}.position(Handle{},shape,&window)
 assert right.right==?f32(-3.75)
 middle:=Side{kind:.middle,layout:.below}.position(Handle{},shape,&window)
 assert middle.bottom==?f32(36.25) && middle.height==?f32(7.5)
 right_middle:=Side{kind:.middle,layout:.right}.position(Handle{},shape,&window)
 assert right_middle.right==?f32(36.25) && right_middle.top==?f32(0)
}
fn test_drag_changes_only_correct_edges_and_preview_axis() {
 before:=PositionAndShape{left:10,right:100,top:5,bottom:200,preview:40}
 movement:=Point{x:3,y:7}
 left:=Side{kind:.left}.current_position_and_shape(before,movement)
 assert left.left==13 && left.right==100 && left.preview==40
 right:=Side{kind:.right,layout:.right}.current_position_and_shape(before,movement)
 assert right.right==103 && right.preview==43
 below:=Side{kind:.bottom,layout:.below}.current_position_and_shape(before,movement)
 assert below.bottom==207 && below.preview==47
 middle:=Side{kind:.middle,layout:.right}.current_position_and_shape(before,movement)
 assert middle.preview==37 && middle.left==10 && middle.bottom==200
 corner:=Side{kind:.left_corner,layout:.right}.current_position_and_shape(before,movement)
 assert corner.left==13 && corner.bottom==207 && corner.preview==43
 assert Side{kind:.right_corner}.cursor()==.resize_up_left_down_right
 assert Side{kind:.left_corner}.cursor()==.resize_up_right_down_left
}
fn test_clamp_order_and_default_reset_dispatch() {
 service:=ShapeAdapter{};bounds:=SizeBounds{};window:=Window{};centered:=Centered{width:111,height:222}
 left:=Side{kind:.left_corner}.clamp(PositionAndShape{},&bounds,none,&window,&service) or {panic(err)}
 right:=Side{kind:.right_corner}.clamp(PositionAndShape{},&bounds,none,&window,&service) or {panic(err)}
 middle:=Side{kind:.middle,layout:.below}.clamp(PositionAndShape{},&bounds,none,&window,&service) or {panic(err)}
 assert left.preview==134 && right.preview==234 && middle.preview==4
 reset:=Side{kind:.right_corner}.revert_to_default_size(Shape{},&centered,&window,&service) or {panic(err)}
 assert reset.position.right==111 && reset.position.bottom==222
 divider:=Side{kind:.middle,layout:.below}.revert_to_default_size(Shape{},&centered,&window,&service) or {panic(err)}
 assert divider.position.preview==0.5
}
fn no_release(_ u64) {}
fn retained_handle() arc.Weak[NativePicker] {
 mut owner:=arc.new(NativePicker{id:9,release:no_release})
 weak:=owner.downgrade()
 service:=ShapeAdapter{};window:=Window{mouse_position:Point{x:10,y:20}}
 mut runtime:=Runtime{current:PickerSnapshot{shape:Shape{position:PositionAndShape{right:100}},default_shape:Centered{width:70,height:80}}}
 handle:=render_resize(&owner,Side{kind:.right},&runtime.current,&window,&service) or {panic(err)}
 owner.drop()
 assert handle.picker.strong_count()==1
 handle.drag_move(&handle.handle.drag,Point{x:15,y:20},&window,&service,mut runtime) or {panic(err)}
 assert runtime.current.shape.position.right==105 && runtime.current.shape.resizing
 handle.reset_size_to_default_on_double_click(1,&window,&service,mut runtime) or {panic(err)}
 assert runtime.notices==1
 handle.reset_size_to_default_on_double_click(2,&window,&service,mut runtime) or {panic(err)}
 assert runtime.current.shape.position.right==70 && runtime.notices==2
 do_nothing(mut runtime)
 assert runtime.prevented && runtime.stopped
 return weak
}
fn test_callbacks_and_native_picker_owner_lifetime() {weak:=retained_handle();assert weak.upgrade()==none}
