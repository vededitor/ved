// Zed crates/gpui/examples/text_wrapper.rs @ 1ee5d079e0c70319134f3579db345be210b808bb.
module textwrapperexample

import ui

pub const demo_text = 'The longest word 你好世界这段是中文，こんにちはこの段落は日本語です in any of the major English language dictionaries is pneumonoultramicroscopicsilicovolcanoconiosis, a word that refers to a lung disease contracted from the inhalation of very fine silica particles, a url https://github.com/zed-industries/zed/pull/35724?query=foo&bar=2, specifically from a volcano; medically, it is the same as silicosis.'
pub enum Overflow {
	ellipsis
	truncate
	nowrap
	wrap
}
// V UI text shaping measures and clips the UTF-8 text, including arbitrary
// grapheme boundaries. The fallback uses the native label line-count option.
pub interface TextHost {
	label(text &string,frame ui.Rect,size f64,lines int,overflow Overflow,border u32) ui.Element
}
pub struct NativeTextHost {}
pub fn (host NativeTextHost) label(text &string,frame ui.Rect,size f64,lines int,overflow Overflow,border u32) ui.Element {
	// Native line limits approximate explicit ellipsis/truncation policies.
	return ui.view('',frame,ui.BoxStyle{transparent:true,border_color:border,border_left:1,border_right:1,border_top:1,border_bottom:1},[
		ui.label('',text.clone(),ui.rect(0,0,frame.width,frame.height),ui.TextStyle{size:size,lines:lines}),
	])
}
pub struct HelloWorld {}
pub fn (hello HelloWorld) render(frame ui.Rect,host &TextHost) ui.Element {
	width:=frame.width-16
	mut elements:=[]ui.Element{}
	for i, title in ['longer text in flex 1','short flex','A short text in normal div'] {
		elements << host.label(&title,ui.rect(8+f64(i)*width/3,8,width/3-4,28),15,1,.ellipsis,0xff0000)
	}
	mut y:=44.0
	for i,prefix in ['ELLIPSIS: ','ELLIPSIS 2 lines: ','TRUNCATE: ','TRUNCATE 3 lines: ','NOWRAP: ',''] {
		text:=prefix+demo_text
		lines:=match i {1 {2} 3 {3} 5 {0} else {1}}
		mode:=match i {0,1 {Overflow.ellipsis} 2,3 {Overflow.truncate} 4 {Overflow.nowrap} else {Overflow.wrap}}
		color:=match mode {.ellipsis {u32(0x0000ff)} .truncate {u32(0x00ff00)} else {u32(0)}}
		height:=if lines==0 {150.0} else {f64(lines)*24}
		elements << host.label(&text,ui.rect(8,y,width,height),20,lines,mode,color)
		y+=height+8
	}
	return ui.view('page',frame,ui.BoxStyle{bg:0xffffff},elements)
}
fn build_screen() ui.Element {
	host:=NativeTextHost{}
	hello:=HelloWorld{}
	return hello.render(ui.bounds(),&host)
}
fn on_event(_ string) {}
pub fn run_example() {
	ui.run_window_with_options(ui.WindowOptions{title:'Text wrapper',width:800,height:600},build_screen,on_event)
}
pub fn main_example() { run_example() }
// The web V UI host initializes its platform before invoking start.
pub fn start() { run_example() }
