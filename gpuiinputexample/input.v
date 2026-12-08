// Translation of crates/gpui/examples/input.rs.
module gpuiinputexample

pub struct Range { pub: start int end int }
pub struct Point { pub: x f32 y f32 }
pub struct Bounds { pub: x f32 y f32 width f32 height f32 }
pub struct Utf16Selection { pub: range Range reversed bool }
pub struct InputHost {
pub mut:
 clipboard ?string
 bells int
 virtual_keyboard_requests int
 character_palette_requests int
 selection_notifications int
 input_notifications int
 notifications int
 focused_handle u64
}
pub struct ShapedLine implements IClone {
pub:
 text string
 byte_offsets []int
 positions []f32
}
pub fn (line &ShapedLine) x_for_index(index int) f32 {
 for i,offset in line.byte_offsets { if offset>=index { return line.positions[i] } }
 return if line.positions.len>0 {line.positions.last()} else {f32(0)}
}
pub fn (line &ShapedLine) closest_index_for_x(x f32) int {
 if line.positions.len==0 { return 0 }
 mut best:=0; mut distance:=abs(x-line.positions[0])
 for i,position in line.positions { d:=abs(x-position); if d<distance {distance=d;best=i} }
 return line.byte_offsets[best]
}
fn abs(value f32) f32 { return if value<0 {-value} else {value} }
pub struct TextInput {
pub mut:
 focus_id u64
 content string
 placeholder string
 selected_range Range
 selection_reversed bool
 marked_range ?Range
 last_layout ?ShapedLine
 last_bounds ?Bounds
 is_selecting bool
}
pub fn new_text_input(content string,placeholder string,focus u64) TextInput { return TextInput{content:content,placeholder:placeholder,focus_id:focus} }
pub fn (mut input TextInput) left(mut host InputHost) { if input.selected_range.start==input.selected_range.end { input.move_to(input.previous_boundary(input.cursor_offset()),mut host) } else {input.move_to(input.selected_range.start,mut host)} }
pub fn (mut input TextInput) right(mut host InputHost) { if input.selected_range.start==input.selected_range.end {input.move_to(input.next_boundary(input.selected_range.end),mut host)} else {input.move_to(input.selected_range.end,mut host)} }
pub fn (mut input TextInput) select_left(mut host InputHost) { input.select_to(input.previous_boundary(input.cursor_offset()),mut host) }
pub fn (mut input TextInput) select_right(mut host InputHost) { input.select_to(input.next_boundary(input.cursor_offset()),mut host) }
pub fn (mut input TextInput) select_all(mut host InputHost) {input.move_to(0,mut host);input.select_to(input.content.len,mut host)}
pub fn (mut input TextInput) home(mut host InputHost) {input.move_to(0,mut host)}
pub fn (mut input TextInput) end(mut host InputHost) {input.move_to(input.content.len,mut host)}
pub fn (mut input TextInput) backspace(mut host InputHost) {
 if input.selected_range.start==input.selected_range.end { prev:=input.previous_boundary(input.cursor_offset());if input.cursor_offset()==prev {host.bells++;return};input.select_to(prev,mut host) }
 empty:='';input.replace_text_in_range(none,&empty,mut host)
}
pub fn (mut input TextInput) delete(mut host InputHost) {
 if input.selected_range.start==input.selected_range.end { next:=input.next_boundary(input.cursor_offset());if input.cursor_offset()==next {host.bells++;return};input.select_to(next,mut host) }
 empty:='';input.replace_text_in_range(none,&empty,mut host)
}
pub fn (mut input TextInput) on_mouse_down(point Point,shift bool,mut host InputHost) {input.is_selecting=true;host.virtual_keyboard_requests++;index:=input.index_for_mouse_position(point);if shift {input.select_to(index,mut host)} else {input.move_to(index,mut host)}}
pub fn (mut input TextInput) on_mouse_up() {input.is_selecting=false}
pub fn (mut input TextInput) on_mouse_move(point Point,mut host InputHost) {if input.is_selecting {input.select_to(input.index_for_mouse_position(point),mut host)}}
pub fn (input &TextInput) show_character_palette(mut host InputHost) {host.character_palette_requests++}
pub fn (mut input TextInput) paste(mut host InputHost) { if text:=host.clipboard { single_line:=text.replace('\n',' ');input.replace_text_in_range(none,&single_line,mut host) } }
pub fn (input &TextInput) copy(mut host InputHost) {if input.selected_range.start!=input.selected_range.end {host.clipboard=input.content[input.selected_range.start..input.selected_range.end]}}
pub fn (mut input TextInput) cut(mut host InputHost) {if input.selected_range.start!=input.selected_range.end {input.copy(mut host);empty:='';input.replace_text_in_range(none,&empty,mut host)}}
pub fn (mut input TextInput) move_to(offset int,mut host InputHost) {input.selected_range=Range{start:offset,end:offset};input.selection_reversed=false;host.selection_notifications++;host.notifications++}
pub fn (input &TextInput) cursor_offset() int {return if input.selection_reversed {input.selected_range.start} else {input.selected_range.end}}
pub fn (input &TextInput) index_for_mouse_position(point Point) int {
 if input.content.len==0 {return 0}
 if bounds:=input.last_bounds {if line:=input.last_layout {if point.y<bounds.y {return 0};if point.y>bounds.y+bounds.height {return input.content.len};return line.closest_index_for_x(point.x-bounds.x)}}
 return 0
}
pub fn (mut input TextInput) select_to(offset int,mut host InputHost) {
 mut start:=input.selected_range.start;mut end:=input.selected_range.end
 if input.selection_reversed {start=offset} else {end=offset}
 if end<start {input.selection_reversed=!input.selection_reversed;input.selected_range=Range{start:end,end:start}} else {input.selected_range=Range{start:start,end:end}}
 host.selection_notifications++;host.notifications++
}
pub fn (input &TextInput) offset_from_utf16(offset int) int {mut bytes:=0;mut units:=0;for c in input.content.runes() {if units>=offset {break};units+=if c>0xffff {2} else {1};bytes+=c.str().len};return bytes}
pub fn (input &TextInput) offset_to_utf16(offset int) int {mut bytes:=0;mut units:=0;for c in input.content.runes() {if bytes>=offset {break};bytes+=c.str().len;units+=if c>0xffff {2} else {1}};return units}
pub fn (input &TextInput) range_to_utf16(range Range) Range {return Range{start:input.offset_to_utf16(range.start),end:input.offset_to_utf16(range.end)}}
pub fn (input &TextInput) range_from_utf16(range Range) Range {return Range{start:input.offset_from_utf16(range.start),end:input.offset_from_utf16(range.end)}}
pub fn (input &TextInput) previous_boundary(offset int) int {mut position:=0;mut previous:=0;for grapheme in input.content.graphemes() {if position>=offset {break};previous=position;position+=grapheme.len};return previous}
pub fn (input &TextInput) next_boundary(offset int) int {mut position:=0;for grapheme in input.content.graphemes() {if position>offset {return position};position+=grapheme.len};return input.content.len}
pub fn (mut input TextInput) reset(mut host InputHost) {input.content='';input.selected_range=Range{};input.selection_reversed=false;input.marked_range=none;input.last_layout=none;input.last_bounds=none;input.is_selecting=false;host.input_notifications++;host.notifications++}
pub fn (input &TextInput) text_for_range(range_utf16 Range) (string,Range) {range:=input.range_from_utf16(range_utf16);return input.content[range.start..range.end],input.range_to_utf16(range)}
pub fn (input &TextInput) selected_text_range() Utf16Selection {return Utf16Selection{range:input.range_to_utf16(input.selected_range),reversed:input.selection_reversed}}
pub fn (mut input TextInput) set_selected_text_range(range Range,mut host InputHost) {input.selected_range=input.range_from_utf16(range);input.selection_reversed=false;host.selection_notifications++;host.notifications++}
pub fn (input &TextInput) text_length_utf16() int {return input.offset_to_utf16(input.content.len)}
pub fn (input &TextInput) marked_text_range() ?Range {if range:=input.marked_range {return input.range_to_utf16(range)};return none}
pub fn (mut input TextInput) unmark_text(mut host InputHost) {input.marked_range=none;host.input_notifications++;host.notifications++}
fn (input &TextInput) replacement_range(range_utf16 ?Range) Range {if range:=range_utf16 {return input.range_from_utf16(range)};return input.marked_range or {input.selected_range}}
pub fn (mut input TextInput) replace_text_in_range(range_utf16 ?Range,text &string,mut host InputHost) {
 range:=input.replacement_range(range_utf16)
 input.content=input.content[..range.start]+*text+input.content[range.end..]
 cursor:=range.start+text.len;input.selected_range=Range{start:cursor,end:cursor};input.selection_reversed=false;input.marked_range=none
 host.input_notifications++;host.notifications++
}
pub fn (mut input TextInput) replace_and_mark_text_in_range(range_utf16 ?Range,text &string,selected ?Range,mut host InputHost) {
 range:=input.replacement_range(range_utf16)
 input.content=input.content[..range.start]+*text+input.content[range.end..]
 input.marked_range=if text.len>0 {?Range(Range{start:range.start,end:range.start+text.len})} else {none}
 insertion_start:=input.offset_to_utf16(range.start)
 mut inserted_length:=0;for c in text.runes() {inserted_length+=if c>0xffff {2} else {1}}
 if selection:=selected {input.selected_range=input.range_from_utf16(Range{start:insertion_start+min_int(selection.start,inserted_length),end:insertion_start+min_int(selection.end,inserted_length)})}
 else {cursor:=range.start+text.len;input.selected_range=Range{start:cursor,end:cursor}}
 input.selection_reversed=false;host.input_notifications++;host.notifications++
}
fn min_int(a int,b int) int {return if a<b {a} else {b}}
pub fn (input &TextInput) bounds_for_range(range_utf16 Range,bounds Bounds) ?Bounds {
 if line:=input.last_layout {if line.text!=input.content {return none};range:=input.range_from_utf16(range_utf16);left:=bounds.x+line.x_for_index(range.start);right:=bounds.x+line.x_for_index(range.end);return Bounds{x:left,y:bounds.y,width:right-left,height:bounds.height}}
 return none
}
pub fn (input &TextInput) selection_bounds_for_range(range Range,bounds Bounds) []Bounds {if result:=input.bounds_for_range(range,bounds) {return [result]};return []Bounds{}}
pub fn (input &TextInput) character_index_for_point(point Point) ?int {
 if bounds:=input.last_bounds {if point.x<bounds.x || point.y<bounds.y || point.x>bounds.x+bounds.width || point.y>bounds.y+bounds.height {return none};if line:=input.last_layout {if line.text!=input.content {return none};return input.offset_to_utf16(line.closest_index_for_x(point.x-bounds.x))}}
 return none
}
pub struct TextRun {pub:len int underline bool color u32}
pub type ShapeLine = fn (text &string,font_size f32,runs &[]TextRun) ShapedLine
// Pure fallback for hosts without GPUI's shaping service. Hosts can inject the
// real shaper; selection math consumes its byte-index/x-position contract.
pub fn monospace_shape(text &string,font_size f32,runs &[]TextRun) ShapedLine {
 _=runs
 mut offsets:=[0];mut positions:=[f32(0)];mut bytes:=0;mut x:=f32(0)
 for grapheme in text.graphemes() {bytes+=grapheme.len;x+=font_size*0.6;offsets<<bytes;positions<<x}
 return ShapedLine{text:text.clone(),byte_offsets:offsets,positions:positions}
}
pub struct PaintQuad {pub:bounds Bounds color u32}
pub struct PrepaintState {pub mut:line ?ShapedLine cursor ?PaintQuad selection ?PaintQuad runs []TextRun}
pub struct TextElement {}
pub fn (element &TextElement) id() ?u64 {return none}
pub fn (element &TextElement) source_location() ?string {return none}
pub struct LayoutRequest {pub:relative_width f32=1 height f32}
pub fn (element &TextElement) request_layout(line_height f32) LayoutRequest {return LayoutRequest{height:line_height}}
pub fn (element &TextElement) prepaint(input &TextInput,bounds Bounds,font_size f32,text_color u32,shape ShapeLine) PrepaintState {
 display:=if input.content.len==0 {input.placeholder.clone()} else {input.content.clone()}
 color:=if input.content.len==0 {u32(0x00000033)} else {text_color}
 mut runs:=[]TextRun{}
 if marked:=input.marked_range {for run in [TextRun{len:marked.start,color:color},TextRun{len:marked.end-marked.start,underline:true,color:color},TextRun{len:display.len-marked.end,color:color}] {if run.len>0 {runs<<run}}} else {runs<<TextRun{len:display.len,color:color}}
 line:=shape(&display,font_size,&runs)
 cursor_x:=line.x_for_index(input.cursor_offset())
 if input.selected_range.start==input.selected_range.end {return PrepaintState{line:line,cursor:PaintQuad{bounds:Bounds{x:bounds.x+cursor_x,y:bounds.y,width:2,height:bounds.height},color:0x0000ffff},runs:runs}}
 left:=line.x_for_index(input.selected_range.start);right:=line.x_for_index(input.selected_range.end)
 return PrepaintState{line:line,selection:PaintQuad{bounds:Bounds{x:bounds.x+left,y:bounds.y,width:right-left,height:bounds.height},color:0x3311ff30},runs:runs}
}
pub struct PaintOutput {pub:focus_id u64 input_bounds Bounds quads []PaintQuad text string line_height f32}
pub fn (element &TextElement) paint(mut input TextInput,state PrepaintState,bounds Bounds,line_height f32,focused bool) !PaintOutput {
 mut quads:=[]PaintQuad{}
 if selection:=state.selection {quads<<selection}
 line:=state.line or {return error('text was already painted or no line was prepared')}
 text:=line.text.clone()
 if focused {if cursor:=state.cursor {quads<<cursor}}
 input.last_layout=line;input.last_bounds=bounds
 return PaintOutput{focus_id:input.focus_id,input_bounds:bounds,quads:quads,text:text,line_height:line_height}
}
pub enum Action {backspace delete_key left right select_left select_right select_all home end show_character_palette paste cut copy quit}
pub struct InputRender {pub:key_context string='TextInput' cursor string='IBeam' line_height f32=30 text_size f32=24 outer_background u32=0xeeeeeeff inner_height f32=38 padding f32=4 actions []Action focus_id u64}
pub fn (input &TextInput) render() InputRender {return InputRender{focus_id:input.focus_id,actions:[.backspace,.delete_key,.left,.right,.select_left,.select_right,.select_all,.home,.end,.show_character_palette,.paste,.cut,.copy]}}
pub fn (input &TextInput) focus_handle() u64 {return input.focus_id}
pub struct KeyEvent implements IClone {pub:unparsed string key_char ?string}
pub struct InputExample {pub mut:text_input TextInput recent_keystrokes []KeyEvent focus_id u64 keyboard_layout string notifications int}
pub fn (example &InputExample) focus_handle() u64 {return example.focus_id}
pub fn (mut example InputExample) on_reset_click(mut host InputHost) {example.recent_keystrokes.clear();example.text_input.reset(mut host);example.notifications++}
pub struct ExampleRender {pub:keyboard_label string recent []string input InputRender reset_label string='Reset' background u32=0xaaaaaaff}
pub fn (example &InputExample) render() ExampleRender {
 mut recent:=[]string{}
 for i:=example.recent_keystrokes.len-1;i>=0;i-- {event:=&example.recent_keystrokes[i];suffix:=if ch:=event.key_char {'-> '+quoted(&ch)} else {''};recent<<event.unparsed+' '+suffix}
 return ExampleRender{keyboard_label:'Keyboard '+example.keyboard_layout,recent:recent,input:example.text_input.render()}
}
fn quoted(text &string) string {return '"'+text.replace('\\','\\\\').replace('"','\\"').replace('\n','\\n').replace('\r','\\r').replace('\t','\\t')+'"'}
pub fn (mut example InputExample) observe_keystroke(event KeyEvent) {example.recent_keystrokes<<event;example.notifications++}
pub fn (mut example InputExample) keyboard_layout_changed(layout string) {example.keyboard_layout=layout;example.notifications++}
pub struct BoundAction {pub:keystroke string action Action}
pub struct ApplicationSpec {pub mut:example InputExample bindings []BoundAction bounds Bounds activated bool web_initialized bool quit bool}
pub fn run_example(fonts_loaded bool,keyboard_layout string) ?ApplicationSpec {
 if !fonts_loaded {return none}
 keys:=['backspace','delete','left','right','shift-left','shift-right','cmd-a','cmd-v','cmd-c','cmd-x','home','end','ctrl-cmd-space','cmd-q']
 actions:=[Action.backspace,.delete_key,.left,.right,.select_left,.select_right,.select_all,.paste,.copy,.cut,.home,.end,.show_character_palette,.quit]
 mut bindings:=[]BoundAction{}
 for i,key in keys {bindings<<BoundAction{keystroke:key.clone(),action:actions[i]}}
 return ApplicationSpec{example:InputExample{text_input:new_text_input('','Type here...',1),focus_id:2,keyboard_layout:keyboard_layout},bindings:bindings,bounds:Bounds{width:300,height:300},activated:true}
}
pub fn native_main(fonts_loaded bool,keyboard_layout string) ?ApplicationSpec {return run_example(fonts_loaded,keyboard_layout)}
pub fn start(fonts_loaded bool,keyboard_layout string) ?ApplicationSpec {mut spec:=run_example(fonts_loaded,keyboard_layout) or {return none};spec.web_initialized=true;return spec}
pub fn (mut spec ApplicationSpec) dispatch(action Action,mut host InputHost) {
 match action {
  .backspace {spec.example.text_input.backspace(mut host)} .delete_key {spec.example.text_input.delete(mut host)} .left {spec.example.text_input.left(mut host)} .right {spec.example.text_input.right(mut host)}
  .select_left {spec.example.text_input.select_left(mut host)} .select_right {spec.example.text_input.select_right(mut host)} .select_all {spec.example.text_input.select_all(mut host)} .home {spec.example.text_input.home(mut host)} .end {spec.example.text_input.end(mut host)}
  .show_character_palette {spec.example.text_input.show_character_palette(mut host)} .paste {spec.example.text_input.paste(mut host)} .cut {spec.example.text_input.cut(mut host)} .copy {spec.example.text_input.copy(mut host)} .quit {spec.quit=true}
 }
}
