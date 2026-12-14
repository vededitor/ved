// Zed crates/gpui/examples/list_example.rs @ 1ee5d079e0c70319134f3579db345be210b808bb, rank 1210.
module bottomlistexample

import ui

pub const item_count = 40
pub const scrollbar_width = 12.0
pub struct BottomListDemo {
pub mut:
	max_offset f64
	scroll_px_offset f64
	viewport_height f64 = 500
}
pub fn new() BottomListDemo { return BottomListDemo{} }
pub struct Scrollbar { pub: max_offset f64; current_offset f64; raw_fraction f64; thumb_height f64; thumb_top f64; bug_detected bool }
pub fn (demo &BottomListDemo) scrollbar() Scrollbar {
	max_offset := demo.max_offset
	current_offset := -demo.scroll_px_offset
	viewport_height := demo.viewport_height
	raw_fraction := if max_offset > 0 { current_offset / max_offset } else { 0.0 }
	total_height := viewport_height + max_offset
	mut thumb_height := 30.0
	if total_height > 0 {
		h := viewport_height * viewport_height / total_height
		if h > thumb_height { thumb_height = h }
	}
	track_space := viewport_height - thumb_height
	return Scrollbar{max_offset: max_offset,current_offset:current_offset,raw_fraction:raw_fraction,thumb_height:thumb_height,thumb_top:track_space*raw_fraction,bug_detected:raw_fraction>1.0}
}
pub fn item_height(index int) f64 { return 30.0 + f64(index % 5) * 10.0 }
pub fn (demo &BottomListDemo) render(frame ui.Rect) ui.Element {
	s := demo.scrollbar()
	w := frame.width - 32
	h := demo.viewport_height
	color := if s.bug_detected { u32(0xcc0000) } else { u32(0x008800) }
	message := if s.bug_detected { 'BUG: fraction is ${s.raw_fraction:.3f} (> 1.0) — thumb is off-track!' } else { 'OK: fraction <= 1.0 — thumb is within track.' }
	mut rows := []ui.Element{}
	mut y := -s.current_offset
	for i in 0 .. item_count {
		height := item_height(i)
		if y + height > 0 && y < h {
			rows << ui.view('',ui.rect(0,y,w-scrollbar_width,height),ui.BoxStyle{bg:if i%2==0 {u32(0xfafafa)} else {u32(0xffffff)},border_bottom:1,border_color:0xeeeeee},[
				ui.label('', 'Item ${i}',ui.rect(12,0,w-scrollbar_width-24,height),ui.TextStyle{size:12,color:0x222222})
			])
		}
		y += height
	}
	// Scrollbar track.
	// Thumb — position is unclamped to expose the bug.
	rows << ui.view('scrollbar-track',ui.rect(w-scrollbar_width,0,scrollbar_width,h),ui.BoxStyle{bg:0xe0e0e0},[
		ui.view('scrollbar-thumb',ui.rect(0,s.thumb_top,scrollbar_width,s.thumb_height),ui.BoxStyle{bg:if s.bug_detected {u32(0xcc0000)} else {u32(0x888888)},radius:4},[])
	])
	return ui.view('bottom-list-demo',frame,ui.BoxStyle{bg:0xffffff},[
		ui.label('', 'offset: ${s.current_offset:.0f} / max: ${s.max_offset:.0f} | fraction: ${s.raw_fraction:.3f}',ui.rect(16,16,w,20),ui.TextStyle{size:12,color:0x222222}),
		ui.label('',message,ui.rect(16,38,w,20),ui.TextStyle{size:12,color:color}),
		ui.view('list-viewport',ui.rect(16,66,w,h),ui.BoxStyle{border_color:0xcccccc,border_left:1,border_right:1,border_top:1,border_bottom:1,radius:4},rows)
	])
}
// Native window startup, bottom-aligned list measurement and scroll events
// are supplied by the V UI host rather than GPUI.
pub interface ExampleHost {
mut:
	load_fonts() bool
	web_init()
	open_bottom_list(width f64,height f64,focus bool,item_count int,measure_all bool,demo BottomListDemo) !
	activate(active bool)
}
pub fn run_example(mut host ExampleHost) ! {
	if !host.load_fonts() { return }
	host.open_bottom_list(400,500,true,item_count,true,new())!
	host.activate(true)
}
pub fn main_example(mut host ExampleHost) ! { run_example(mut host)! }
pub fn start(mut host ExampleHost) ! { host.web_init(); run_example(mut host)! }
