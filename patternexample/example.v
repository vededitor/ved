// Zed crates/gpui/examples/pattern.rs @ 1ee5d079e0c70319134f3579db345be210b808bb.
module patternexample

import ui
import math

pub struct PatternExample {}
// Render diagonal stripes in the frame's local coordinates with V UI paths.
// The source shader's exact edge antialiasing is a renderer boundary.
pub fn slash(frame ui.Rect,color u32,stripe f64,gap f64) ui.Element {
	mut path:=[]ui.PathCommand{}
	step:=stripe+gap
	if step<=0 {return ui.view('',frame,ui.BoxStyle{transparent:true},[])}
	for x:=-frame.height;x<frame.width+frame.height;x+=step {
		path << ui.path_move_to(x,frame.height)
		path << ui.path_line_to(x+frame.height,0)
	}
	return ui.shape('',frame,path,ui.ShapeStyle{stroke:color,stroke_width:stripe/math.sqrt(2),line_cap:.butt})
}
fn border() ui.BoxStyle {return ui.BoxStyle{transparent:true,border_color:0x0000ff,border_left:1,border_right:1,border_top:1,border_bottom:1}}
pub fn (p PatternExample) render(frame ui.Rect) ui.Element {
	mut children:=[]ui.Element{}
	children << ui.label('','Pattern Example',ui.rect(0,8,600,28),ui.TextStyle{size:20,align:.center})
	mut small:=[]ui.Element{}
	for i in 0 .. 4 {small << slash(ui.rect(0,f64(i)*18,54,18),0xff0000,18.0/4,if i==3 {18.0/2} else {18.0/4})}
	children << ui.view('',ui.rect(273,48,54,72),border(),small)
	mut large:=[]ui.Element{}
	large << ui.label('','Elements the same height should align',ui.rect(0,0,256,22),ui.TextStyle{})
	for i,color in [u32(0xff0000),0x00ff00,0x0000ff,0xffff00] {
		height:=if i==3 {26.0} else {56.0}
		large << slash(ui.rect(0,22+f64(i)*56,256,height),color,56.0/6,56.0/6)
	}
	children << ui.view('',ui.rect(172,132,256,216),ui.BoxStyle{bg:0x00ff00,opacity:0.16,border_color:0x0000ff,border_left:1,border_right:1,border_top:1,border_bottom:1},large)
	children << ui.view('',ui.rect(180,360,240,40),ui.BoxStyle{...border(),bg:0xff0000,transparent:false},[])
	// Approximate the source's 45-degree gradient using clipped color strips.
	mut strips:=[]ui.Element{}
	for i in 0 .. 240 {
		t:=f64(i)/239
		red:=u32(255*(1-t))
		blue:=u32(255*t)
		strips << ui.view('',ui.rect(f64(i),0,1,40),ui.BoxStyle{bg:(red<<16)|blue},[])
	}
	children << ui.view('',ui.rect(180,412,240,40),border(),strips)
	return ui.view('pattern-example',ui.rect((frame.width-600)/2,(frame.height-600)/2,600,600),ui.BoxStyle{bg:0xffffff},children)
}
fn build_screen() ui.Element {return PatternExample{}.render(ui.bounds())}
fn on_event(_ string) {}
pub fn run_example() {ui.run_window_with_options(ui.WindowOptions{title:'Pattern Example',width:600,height:600},build_screen,on_event)}
pub fn main_example() {run_example()}
// Browser startup is supplied by V UI.
pub fn start() {run_example()}
