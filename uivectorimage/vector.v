// Zed crates/ui/src/components/image.rs.
module uivectorimage
import ui
pub enum VectorName {business_stamp vip_stamp grid pro_trial_stamp pro_user_stamp student_stamp zed_logo zed_x_copilot}
// Returns the path to this vector image.
pub fn (name VectorName) path() string {return 'images/${name.str()}.svg'}
pub struct Transformation {
pub:
	rotation f64
	scale_x f64 = 1
	scale_y f64 = 1
	translate_x f64
	translate_y f64
}
// A vector image, such as an SVG.
//
// A Vector is different from an Icon in that it is intended
// to be displayed at a specific size, or series of sizes, rather
// than conforming to the standard size of an icon.
pub struct Vector {
	path string
pub mut:
	color u32
	width_rem f64
	height_rem f64
	transformation Transformation
	rotation_period_ms ?i64
}
// Creates a new Vector image with the given VectorName and size.
pub fn new(name VectorName,width f64,height f64) Vector {return Vector{path:name.path(),width_rem:width,height_rem:height}}
// Creates a new Vector image where the width and height are the same.
pub fn square(name VectorName,size f64) Vector {return new(name,size,size)}
// Sets the vector color.
pub fn (mut v Vector) set_color(color u32) {v.color=color}
// Sets the vector size.
pub fn (mut v Vector) set_size(width f64,height f64) {v.width_rem=width;v.height_rem=height}
pub fn (mut v Vector) transform(t Transformation) {v.transformation=t}
pub fn (mut v Vector) animate_rotation(period_ms i64) {v.rotation_period_ms=period_ms}
// Native SVG tint and timed transformations are supplied by the V UI host.
pub interface VectorHost {svg(path &string,color u32,frame ui.Rect,transformation Transformation,rotation_period_ms ?i64) ui.Element}
pub fn (v &Vector) render(x f64,y f64,rem f64,host &VectorHost) ui.Element {
	// By default, prevent the SVG from stretching to fill its container.
	return host.svg(&v.path,v.color,ui.rect(x,y,v.width_rem*rem,v.height_rem*rem),v.transformation,v.rotation_period_ms)
}
pub fn scope() string {return 'Images'}
pub fn name() string {return 'Vector'}
pub fn description() string {return 'A vector image component that can be displayed at specific sizes.'}
pub fn preview(frame ui.Rect,rem f64,accent u32,error_color u32,host &VectorHost) ui.Element {
	mut children:=[]ui.Element{}
	for i,title in ['Default','Custom Size','Accent Color','Error Color','Zed X Copilot'] {
		mut v:=square(.zed_logo,60/rem)
		if i==1 {v.set_size(120/rem,200/rem)}
		if i==2 {v.set_color(accent)}
		if i==3 {v.set_color(error_color)}
		if i==4 {v=square(.zed_x_copilot,100/rem)}
		y:=f64(i)*230
		children << ui.label('',title,ui.rect(0,y,frame.width,20),ui.TextStyle{})
		children << v.render(0,y+22,rem,host)
	}
	return ui.view('',frame,ui.BoxStyle{transparent:true},children)
}
