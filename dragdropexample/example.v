// Zed crates/gpui/examples/drag_drop.rs.
module dragdropexample
import ui
pub struct Point {pub: x f64 y f64}
pub struct DragInfo {pub: ix int color u32 pub mut: position Point}
pub fn new_info(ix int,color u32) DragInfo {return DragInfo{ix:ix,color:color}}
pub fn (mut info DragInfo) set_position(pos Point) {info.position=pos}
pub fn (info DragInfo) render() ui.Element {
	return ui.view('',ui.rect(info.position.x-60,info.position.y-25,120,50),ui.BoxStyle{bg:info.color,opacity:0.5,shadow:ui.box_shadow(0,0.25,4,2)},[
		ui.label('','Item ${info.ix}',ui.rect(0,0,120,50),ui.TextStyle{color:0xffffff,size:12,align:.center})
	])
}
pub struct DragDrop {pub mut: drop_on ?DragInfo}
pub fn new() DragDrop {return DragDrop{}}
pub fn (mut d DragDrop) drop(info DragInfo) {d.drop_on=info}
pub fn begin_drag(ix int,pos Point) ?DragInfo {
	if ix<0 || ix>=3 {return none}
	colors:=[u32(0x0000ff),0xff0000,0x00ff00]
	mut info:=new_info(ix,colors[ix]);info.set_position(pos);return info
}
// Native V UI host registers pointer drag payloads and hover effects.
pub interface Host {
	draggable(element ui.Element,info DragInfo) ui.Element
	drop_target(element ui.Element) ui.Element
mut:
	load_fonts() bool
	open_window(view DragDrop,width int,height int) !
	activate()
}
pub fn (d &DragDrop) render(frame ui.Rect,host &Host) ui.Element {
	mut children:=[]ui.Element{}
	children << ui.label('','Drop & Drop',ui.rect(0,60,frame.width,30),ui.TextStyle{size:20,align:.center})
	for i,color in [u32(0x0000ff),0xff0000,0x00ff00] {
		el:=ui.view('item-${i}',ui.rect((frame.width-416)/2+f64(i)*144,120,128,128),ui.BoxStyle{transparent:true,border_color:color,border_left:2,border_right:2,border_top:2,border_bottom:2},[
			ui.label('','Item (${i})',ui.rect(0,0,128,128),ui.TextStyle{color:color,align:.center})
		])
		children << host.draggable(el,new_info(i,color))
	}
	mut color:=u32(0)
	mut opacity:=0.0
	if info:=d.drop_on {color=info.color;opacity=0.5}
	children << host.drop_target(ui.view('drop-target',ui.rect((frame.width-512)/2,308,512,128),ui.BoxStyle{bg:color,opacity:opacity,border_color:color,border_left:3,border_right:3,border_top:3,border_bottom:3},[
		ui.label('','Drop items here',ui.rect(0,0,512,128),ui.TextStyle{align:.center})
	]))
	return ui.view('drag-drop',frame,ui.BoxStyle{bg:0xffffff},children)
}
pub fn run_example(mut host Host) ! {
	if !host.load_fonts() {return}
	host.open_window(new(),800,600)!
	host.activate()
}
