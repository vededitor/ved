// Zed crates/git_ui/src/picker_prompt.rs.
module gitpickerprompt
import ui
pub struct Hit { pub: candidate_id int text string positions []int score f64 }
pub interface Host {
	match_strings(options &[]string,query &string,limit int) []Hit
	truncate(text &string,max_chars int) string
	highlight(text &string,positions &[]int,frame ui.Rect) ui.Element
mut:
	open_modal(workspace u64,delegate Delegate,width_rem f64)
	send(sender u64,index int)
	dismiss()
}
pub type Release = fn (u64)
fn noop(_ u64) {}
pub struct Delegate implements Drop {
pub:
	prompt string
	options []string
	max_match_length int
mut:
	matches []Hit
	selected int
	tx u64
	release Release = noop
}
pub fn new(prompt string,options []string,tx u64,max_chars int,release Release) Delegate {
	return Delegate{prompt:prompt,options:options,tx:tx,max_match_length:max_chars,release:release}
}
pub fn (mut d Delegate) drop() {if d.tx!=0 {d.release(d.tx);d.tx=0}}
pub struct PromptResult { pub: ready bool index ?int }
pub fn prompt(text string,options []string,workspace u64,tx u64,release Release,mut host Host) PromptResult {
	if options.len==0 {return PromptResult{ready:true}}
	if options.len==1 {return PromptResult{ready:true,index:0}}
	// Modal branch picker has a longer trailoff than a popover one.
	host.open_modal(workspace,new(text,options,tx,70,release),34)
	return PromptResult{}
}
pub fn name() string {return 'picker prompt'}
pub fn (d &Delegate) placeholder_text() string {return d.prompt.clone()}
pub fn (d &Delegate) match_count() int {return d.matches.len}
pub fn (d &Delegate) selected_index() int {return d.selected}
pub fn (mut d Delegate) set_selected_index(ix int) {d.selected=ix}
pub fn (mut d Delegate) update_matches(query &string,host &Host) {
	mut matches:=[]Hit{}
	if query.len==0 {
		for i in 0 .. d.options.len {matches << Hit{candidate_id:i,text:d.options[i].clone()}}
	} else {matches=host.match_strings(&d.options,query,10000)}
	d.matches=matches
	if d.matches.len==0 {d.selected=0} else if d.selected>=d.matches.len {d.selected=d.matches.len-1}
}
pub fn (mut d Delegate) confirm(mut host Host) {
	if d.selected<0 || d.selected>=d.matches.len {return}
	if d.tx!=0 {sender:=d.tx;d.tx=0;host.send(sender,d.matches[d.selected].candidate_id)}
	host.dismiss()
}
pub fn dismissed(mut host Host) {host.dismiss()}
pub fn (d &Delegate) render_match(ix int,selected bool,frame ui.Rect,host &Host) ?ui.Element {
	if ix<0 || ix>=d.matches.len {return none}
	hit:=&d.matches[ix]
	text:=host.truncate(&hit.text,d.max_match_length)
	mut highlights:=[]int{}
	for index in hit.positions {if index<d.max_match_length {highlights << index}}
	return ui.view('picker-prompt-menu-${ix}',frame,ui.BoxStyle{bg:0x383838,transparent:!selected},[host.highlight(&text,&highlights,ui.rect(8,0,frame.width-16,frame.height))])
}
// The V UI modal host wires focus, dismissal subscription and outside-click cancellation.
pub fn (d &Delegate) render(frame ui.Rect,host &Host) ui.Element {
	mut children:=[]ui.Element{}
	children << ui.text_field_with_change('picker-query',d.prompt.clone(),'',ui.rect(0,0,frame.width,28),ui.BoxStyle{},ui.TextStyle{},0)
	for i in 0 .. d.matches.len {if row:=d.render_match(i,i==d.selected,ui.rect(0,28+f64(i)*28,frame.width,28),host) {children << row}}
	return ui.view('picker-prompt',frame,ui.BoxStyle{bg:0x252525},children)
}
