// Zed crates/gpui/examples/move_entity_between_windows.rs.
module moveentityexample
import ui

// An entity registers callbacks via the _in API family and then gets
// re-hosted in a new window via a click. The point of the example is to
// demonstrate that callbacks dispatched after the move correctly target the
// entity's current window rather than the window it was in at
// registration time.
//
// To run the Rust original: cargo run -p gpui --example move_entity_between_windows.
// The V example uses the host's V UI window and entity registry.
pub type Cancel = fn (u64)
fn noop(_ u64) {}
pub struct MoveToNewWindow {}
pub struct HelloWorld implements Drop {
pub:
	entity u64
	text string = 'World'
pub mut:
	tick_count u32
	move_count u32
mut:
	task u64
	subscription u64
	cancel Cancel = noop
}
pub interface WindowHost {
	current_window(entity u64) ?u64
mut:
	load_fonts() bool
	start_tick(entity u64,interval_ms int) u64
	subscribe_move(entity u64) u64
	notify(entity u64)
	defer_move(entity u64,old_window u64,width int,height int)
	open_centered(entity u64,width int,height int) !u64
	remove_window(window u64)
	activate()
}
pub fn new(entity u64,mut host WindowHost,cancel Cancel) HelloWorld {
	return HelloWorld{entity:entity,task:host.start_tick(entity,1000),subscription:host.subscribe_move(entity),cancel:cancel}
}
pub fn (mut h HelloWorld) drop() {
	if h.task!=0 {h.cancel(h.task);h.task=0}
	if h.subscription!=0 {h.cancel(h.subscription);h.subscription=0}
}
pub fn (mut h HelloWorld) tick(host &WindowHost) bool {
	window:=host.current_window(h.entity) or {println('tick task giving up: no current window');return false}
	h.tick_count++
	println("tick #${h.tick_count} fired in entity's current window ${window}")
	return true
}
pub fn (mut h HelloWorld) move_to_new_window(mut host WindowHost) {
	window:=host.current_window(h.entity) or {return}
	println("MoveToNewWindow handler fired in entity's current window ${window}")
	h.move_count++
	host.notify(h.entity)
	host.defer_move(h.entity,window,500,500)
}
pub fn perform_deferred_move(entity u64,old_window u64,mut host WindowHost) ! {
	_ = host.open_centered(entity,500,500)!
	host.remove_window(old_window)
}
pub fn (h &HelloWorld) render(window u64,frame ui.Rect) ui.Element {
	return ui.view('move-entity',frame,ui.BoxStyle{bg:0x505050},[
		ui.label('','Hello, ${h.text}!',ui.rect(0,120,500,30),ui.TextStyle{color:0xffffff,size:20,align:.center}),
		ui.label('','Rendering in window: ${window}',ui.rect(0,162,500,30),ui.TextStyle{color:0xffffff,align:.center}),
		ui.label('','Ticks observed by entity: ${h.tick_count}',ui.rect(0,204,500,30),ui.TextStyle{color:0xffffff,align:.center}),
		ui.label('','Moves observed by entity: ${h.move_count}',ui.rect(0,246,500,30),ui.TextStyle{color:0xffffff,align:.center}),
		ui.button('move','Move me to a new window',ui.rect(100,288,300,40),ui.BoxStyle{bg:0x4040ff,radius:4},ui.TextStyle{color:0xffffff}),
	])
}
pub fn run_example(entity u64,mut host WindowHost,cancel Cancel) !HelloWorld {
	if !host.load_fonts() {return error('unable to load example fonts')}
	_ = host.open_centered(entity,500,500)!
	view:=new(entity,mut host,cancel)
	host.activate()
	return view
}
