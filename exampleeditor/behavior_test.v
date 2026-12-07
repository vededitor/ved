// vtest vflags: -ownership
module exampleeditor

import sync.arc

struct SubscriptionRecord { id u64 focus u64 focused bool callback FocusCallback }
struct TimerRecord { id u64 interval u64 callback BlinkCallback }
struct Trace {
mut:
 next_id u64
 created []u64
 released []u64
 subscriptions []SubscriptionRecord
 unsubscribed []u64
 timers []TimerRecord
 cancelled []u64
 notifications []u64
 focused map[u64]bool
}
struct TestUi { trace arc.Arc[Trace] }
fn (ui &TestUi) create_focus() u64 {
 mut trace:=unsafe {ui.trace.get()}
 trace.next_id++
 trace.created<<trace.next_id
 return trace.next_id
}
fn (ui &TestUi) release_focus(id u64) {mut trace:=unsafe {ui.trace.get()};trace.released<<id;trace.focused.delete(id)}
fn (ui &TestUi) subscribe_focus(id u64,focused bool,callback FocusCallback) u64 {
 mut trace:=unsafe {ui.trace.get()}
 trace.next_id++
 trace.subscriptions<<SubscriptionRecord{id:trace.next_id,focus:id,focused:focused,callback:callback}
 return trace.next_id
}
fn (ui &TestUi) unsubscribe(id u64) {
 mut trace:=unsafe {ui.trace.get()}
 trace.unsubscribed<<id
 for i in 0..trace.subscriptions.len {if trace.subscriptions[i].id==id {trace.subscriptions.delete(i);return}}
 assert false,'subscription released more than once'
}
fn (ui &TestUi) start_timer(interval_ms u64,callback BlinkCallback) u64 {
 mut trace:=unsafe {ui.trace.get()}
 trace.next_id++
 trace.timers<<TimerRecord{id:trace.next_id,interval:interval_ms,callback:callback}
 return trace.next_id
}
fn (ui &TestUi) cancel_timer(id u64) {
 mut trace:=unsafe {ui.trace.get()}
 trace.cancelled<<id
 for i in 0..trace.timers.len {if trace.timers[i].id==id {trace.timers.delete(i);return}}
 assert false,'timer cancelled more than once'
}
fn (ui &TestUi) notify(id u64) {mut trace:=unsafe {ui.trace.get()};trace.notifications<<id}
fn (ui &TestUi) is_focused(id u64) bool {return ui.trace.get().focused[id]}
fn runtime(trace &arc.Arc[Trace]) arc.Arc[Runtime] {return arc.new(Runtime{host:TestUi{trace:trace.clone()}})}
fn set_focus(trace &arc.Arc[Trace],id u64,focused bool) {mut value:=unsafe {trace.get()};value.focused[id]=focused}
fn focus_callback(trace &arc.Arc[Trace],focused bool) FocusCallback {
 for i in 0..trace.get().subscriptions.len {
  if trace.get().subscriptions[i].focused==focused {return FocusCallback{editor:trace.get().subscriptions[i].callback.editor.clone()}}
 }
 panic('missing focus callback')
}
fn blink_callback(trace &arc.Arc[Trace]) BlinkCallback {
 assert trace.get().timers.len==1
 return BlinkCallback{editor:trace.get().timers[0].callback.editor.clone(),generation:trace.get().timers[0].callback.generation}
}
fn assert_released(trace &arc.Arc[Trace]) {
 assert trace.get().created.len==1
 assert trace.get().released==trace.get().created
 assert trace.get().unsubscribed.len==2 && trace.get().subscriptions.len==0
 assert trace.get().timers.len==0
}

fn test_grapheme_navigation_combining_zwj_and_crlf() {
 combining:='é'
 family:='👩‍👩‍👧‍👦'
 text:='A${combining}${family}\r\nZ'
 boundaries:=[0,1,1+combining.len,1+combining.len+family.len,1+combining.len+family.len+2,text.len]
 for i in 0..boundaries.len-1 {
  assert next_boundary(text,boundaries[i])==boundaries[i+1]
  assert previous_boundary(text,boundaries[i+1])==boundaries[i]
 }
 assert next_boundary(text,2)==1+combining.len
 assert previous_boundary(text,2)==1
 assert next_boundary('',0)==0 && previous_boundary('',0)==0
 assert previous_boundary(text,0)==0 && next_boundary(text,text.len)==text.len
}

fn test_utf16_conversion_surrogates_round_forward_and_clamp() {
 text:='A😀é\nZ'
 assert offset_from_utf16(text,0)==0
 assert offset_from_utf16(text,1)==1
 assert offset_from_utf16(text,2)==5 && offset_from_utf16(text,3)==5
 assert offset_from_utf16(text,4)==7 && offset_from_utf16(text,100)==text.len
 assert offset_to_utf16(text,1)==1
 assert offset_to_utf16(text,2)==3 && offset_to_utf16(text,4)==3
 assert offset_to_utf16(text,6)==4 && offset_to_utf16(text,100)==6
 utf8_range:=range_from_utf16(text,TextRange{start:1,end:2})
 assert utf8_range.start==1 && utf8_range.end==5
 actual:=range_to_utf16(text,utf8_range)
 assert actual.start==1 && actual.end==3
 line,offset:=cursor_line_and_offset('é\n😀x',8)
 assert line==1 && offset==5
}

fn test_shared_text_observer_clamps_immediately_and_notifies_editor() {
 trace:=arc.new(Trace{})
 text:=new_text('ab')
 editor:=over(text.clone(),runtime(&trace))
 editor.end()
 assert editor.status().cursor==2
 notifications:=trace.get().notifications.len
 text.set('😀x')
 assert editor.status().cursor==0
 assert editor.text()=='😀x' && text.read()=='😀x'
 assert trace.get().notifications.len==notifications+1
 editor.end()
 text.set('é')
 assert editor.status().cursor==2
 text.set('')
 assert editor.status().cursor==0
 assert editor.value().read()==''
 drop_owned(editor)
 assert text.cell.get().observers.len==0
 before:=trace.get().notifications.len
 text.set('still shared')
 assert trace.get().notifications.len==before && text.read()=='still shared'
 assert_released(&trace)
}

fn test_movement_deletion_newline_and_boundary_noops() {
 trace:=arc.new(Trace{})
 family:='👩‍👩‍👧‍👦'
 editor:=new_editor('Aé${family}B\r\nC',runtime(&trace))
 editor.left()
 assert editor.status().cursor==0
 editor.right()
 assert editor.status().cursor==1
 editor.right()
 assert editor.status().cursor==4
 editor.right()
 assert editor.status().cursor==4+family.len
 editor.left()
 assert editor.status().cursor==4
 editor.backspace()
 assert editor.text()=='A${family}B\r\nC' && editor.status().cursor==1
 editor.delete()
 assert editor.text()=='AB\r\nC' && editor.status().cursor==1
 editor.right()
 editor.right()
 assert editor.status().cursor==4
 editor.left()
 assert editor.status().cursor==2
 editor.delete()
 assert editor.text()=='ABC'
 editor.home()
 editor.backspace()
 assert editor.text()=='ABC' && editor.status().cursor==0
 editor.end()
 editor.delete()
 editor.right()
 assert editor.status().cursor==3 && editor.text()=='ABC'
 editor.insert_newline()
 assert editor.text()=='ABC\n' && editor.status().cursor==4
 assert editor.status().cursor_visible && trace.get().timers.len==1
 drop_owned(editor)
 assert_released(&trace)
}

struct ActionCapture {mut: actions []Action handlers []ActionHandler}
fn (mut sink ActionCapture) on_action(action Action,handler ActionHandler) {sink.actions<<action;sink.handlers<<handler}
fn (sink &ActionCapture) invoke(action Action) {for i in 0..sink.actions.len {if sink.actions[i]==action {sink.handlers[i].invoke();return}};panic('missing action')}
fn test_standard_actions_own_six_handlers_after_original_is_consumed() {
 trace:=arc.new(Trace{})
 text:=new_text('abc')
 editor:=over(text.clone(),runtime(&trace))
 weak:=editor.state.downgrade()
 installer:=standard_actions(editor)
 mut sink:=ActionCapture{}
 installer.apply(mut sink)
 assert sink.actions==[Action.left,.right,.home,.end,.backspace,.delete]
 assert sink.handlers.len==6
 owner:=weak.upgrade() or {panic('handlers lost editor')}
 assert owner.strong_count()==7
 drop_owned(owner)
 sink.invoke(.end)
 sink.invoke(.left)
 sink.invoke(.backspace)
 assert text.read()=='ac'
 sink.invoke(.home)
 sink.invoke(.right)
 sink.invoke(.delete)
 assert text.read()=='a'
 drop_owned(sink)
 assert weak.upgrade()==none
 assert_released(&trace)
}

fn test_ime_ranges_replacements_marking_and_optional_geometry() {
 trace:=arc.new(Trace{})
 editor:=new_editor('A😀é',runtime(&trace))
 editor.right()
 selection:=editor.selected_text_range(false) or {panic('selection')}
 assert selection.range.start==1 && selection.range.end==1 && !selection.reversed
 selection_ignored:=editor.selected_text_range(true) or {panic('selection')}
 assert selection_ignored.range==selection.range
 result:=editor.text_for_range(TextRange{start:1,end:2}) or {panic('text')}
 assert result.text=='😀' && result.actual_range.start==1 && result.actual_range.end==3
 rounded:=editor.text_for_range(TextRange{start:2,end:3}) or {panic('rounded range')}
 assert rounded.text=='' && rounded.actual_range.start==3 && rounded.actual_range.end==3
 editor.replace_text_in_range(TextRange{start:1,end:3},'xy')
 assert editor.text()=='Axyé' && editor.status().cursor==3
 editor.replace_text_in_range(none,'😀')
 assert editor.text()=='Axy😀é' && editor.status().cursor==7
 editor.replace_and_mark_text_in_range(TextRange{start:0,end:3},'q',TextRange{start:0,end:1})
 assert editor.text()=='q😀é' && editor.status().cursor==1
 assert editor.marked_text_range()==none
 editor.unmark_text()
 assert editor.marked_text_range()==none && editor.text()=='q😀é'
 assert editor.bounds_for_range(TextRange{start:0,end:1},Bounds{width:100,height:20})==none
 assert editor.character_index_for_point(Point{x:10,y:2})==none
 drop_owned(editor)
 assert_released(&trace)
}

fn test_focus_blink_generation_replacement_and_last_owner_cleanup() {
 trace:=arc.new(Trace{})
 shared:=new_text('hi')
 editor:=over(shared.clone(),runtime(&trace))
 weak:=editor.state.downgrade()
 focus:=editor.focus_handle()
 id:=focus.id()
 set_focus(&trace,id,true)
 assert focus.is_focused()
 drop_owned(focus)
 focus_event:=focus_callback(&trace,true)
 blur_event:=focus_callback(&trace,false)
 assert !editor.status().cursor_visible
 assert focus_event.call(true)
 assert editor.status().cursor_visible && trace.get().timers[0].interval==500
 first_id:=trace.get().timers[0].id
 old:=blink_callback(&trace)
 before:=trace.get().notifications.len
 assert old.tick() && !editor.status().cursor_visible
 assert old.tick() && editor.status().cursor_visible
 assert trace.get().notifications.len==before+2
 editor.left()
 assert trace.get().cancelled==[first_id] && trace.get().timers.len==1
 before_stale:=trace.get().notifications.len
 assert !old.tick() && editor.status().cursor_visible
 assert trace.get().notifications.len==before_stale
 assert blur_event.call(false)
 assert !editor.status().cursor_visible && trace.get().timers.len==0
 assert focus_event.call(true)
 latest:=blink_callback(&trace)
 assert editor.status().cursor_visible
 drop_owned(editor)
 assert weak.upgrade()==none && !latest.tick() && !focus_event.call(true) && !blur_event.call(false)
 assert shared.cell.get().observers.len==0
 assert trace.get().cancelled.len==3
 assert_released(&trace)
}

struct ShapeCall {text string font_size f32 run TextRun}
struct PaintedLine {text string origin Point height f32 alignment TextAlign}
struct InputCapture {focus FocusHandle bounds Bounds editor Editor}
// This allocation is separate from Trace. Retained input editors point into
// UiRuntime/Trace; they cannot point back to RenderTrace and create a test cycle.
struct RenderTrace {
mut:
 style TextStyle = TextStyle{font:'Example Sans',font_size:FontSize{kind:.rem,value:1.25},color:Color{h:0.2,s:0.6,l:0.7,a:0.9}}
 rem f32 = 16
 height f32 = 24
 layouts []LayoutStyle
 shapes []ShapeCall
 lines []PaintedLine
 quads []PaintQuad
 inputs []InputCapture
}
struct TestMetrics {}
fn (metrics &TestMetrics) x_for_index(index int) f32 {return f32(index)*7}
struct TestRenderer {trace arc.Arc[RenderTrace]}
fn (host &TestRenderer) text_style() TextStyle {
 value:=&host.trace.get().style
 return TextStyle{font:value.font.clone(),font_size:value.font_size,color:value.color}
}
fn (host &TestRenderer) rem_size() f32 {return host.trace.get().rem}
fn (host &TestRenderer) line_height() f32 {return host.trace.get().height}
fn (host &TestRenderer) request_layout(style LayoutStyle) u64 {mut trace:=unsafe {host.trace.get()};trace.layouts<<style;return 55}
fn (host &TestRenderer) shape_line(text string,font_size f32,run TextRun) ShapedLine {
 mut trace:=unsafe {host.trace.get()}
 trace.shapes<<ShapeCall{text:text.clone(),font_size:font_size,run:run}
 return ShapedLine{text:text,metrics:arc.new(LineMetrics{host:TestMetrics{}})}
}
fn (host &TestRenderer) handle_input(focus FocusHandle,bounds Bounds,editor Editor) {mut trace:=unsafe {host.trace.get()};trace.inputs<<InputCapture{focus:focus,bounds:bounds,editor:editor}}
fn (host &TestRenderer) paint_line(line &ShapedLine,origin Point,line_height f32,align TextAlign) ! {mut trace:=unsafe {host.trace.get()};trace.lines<<PaintedLine{text:line.text.clone(),origin:origin,height:line_height,alignment:align}}
fn (host &TestRenderer) paint_quad(quad PaintQuad) {mut trace:=unsafe {host.trace.get()};trace.quads<<quad}

fn test_renderer_layout_shaping_cursor_paint_once_and_input_owner() {
 ui:=arc.new(Trace{})
 editor:=new_editor('ab\n😀z',runtime(&ui))
 weak:=editor.state.downgrade()
 focus:=editor.focus_handle()
 set_focus(&ui,focus.id(),true)
 drop_owned(focus)
 editor.end()
 element:=editor.render()
 drop_owned(editor)
 trace:=arc.new(RenderTrace{})
 host:=TestRenderer{trace:trace.clone()}
 bounds:=Bounds{origin:Point{x:10,y:20},width:300,height:48}
 assert element.id()==none && element.source_location()==none
 assert element.request_layout(&host)==55
 assert trace.get().layouts[0].width_fraction==1 && trace.get().layouts[0].height_pixels==48
 mut prepaint:=element.prepaint(bounds,&host)
 assert prepaint.lines.len==2 && prepaint.lines[0].text=='ab' && prepaint.lines[1].text=='😀z'
 assert trace.get().shapes.len==2 && trace.get().shapes[1].run.len==5
 assert trace.get().shapes[0].font_size==20 && trace.get().shapes[0].run.font=='Example Sans'
 assert trace.get().shapes[0].run.color==trace.get().style.color
 assert trace.get().shapes[0].run.background_color==none && !trace.get().shapes[0].run.underline && !trace.get().shapes[0].run.strikethrough
 quad:=prepaint.cursor or {panic('cursor')}
 assert quad.bounds.origin==Point{x:45,y:44} && quad.bounds.width==1.5 && quad.bounds.height==24
 assert quad.color==trace.get().style.color
 element.paint(bounds,mut prepaint,&host)
 assert prepaint.cursor==none && trace.get().quads.len==1
 element.paint(bounds,mut prepaint,&host)
 assert trace.get().quads.len==1 && trace.get().lines.len==4 && trace.get().inputs.len==2
 assert trace.get().lines[0].origin==Point{x:10,y:20} && trace.get().lines[1].origin==Point{x:10,y:44}
 assert trace.get().lines[0].alignment==.left && trace.get().lines[0].height==24
 drop_owned(element)
 drop_owned(prepaint)
 assert trace.get().inputs[0].editor.text()=='ab\n😀z'
 assert trace.get().inputs[0].bounds==bounds
 trace.get().inputs[0].editor.home()
 assert trace.get().inputs[1].editor.status().cursor==0
 mut captured:=unsafe {trace.get()}
 for captured.inputs.len>0 {drop_owned(captured.inputs.pop())}
 assert weak.upgrade()==none
 assert_released(&ui)
}

fn test_renderer_placeholder_pixels_focus_hiding_and_empty_layout() {
 ui:=arc.new(Trace{})
 editor:=new_editor('',runtime(&ui))
 focus:=editor.focus_handle()
 id:=focus.id()
 set_focus(&ui,id,true)
 drop_owned(focus)
 element:=editor.render()
 trace:=arc.new(RenderTrace{style:TextStyle{font:'Plain',font_size:FontSize{kind:.pixels,value:14},color:Color{h:0.1,l:0.2}}})
 host:=TestRenderer{trace:trace.clone()}
 bounds:=Bounds{origin:Point{x:3,y:4},width:100,height:24}
 assert element.request_layout(&host)==55 && trace.get().layouts[0].height_pixels==24
 initially:=element.prepaint(bounds,&host)
 assert initially.cursor==none
 drop_owned(initially)
 editor.start_blink()
 painted:=element.prepaint(bounds,&host)
 assert painted.lines.len==1 && painted.lines[0].text=='Type here...'
 assert trace.get().shapes[1].font_size==14 && trace.get().shapes[1].run.len==12
 assert trace.get().shapes[1].run.color==Color{h:0,s:0,l:0.5,a:0.5}
 quad:=painted.cursor or {panic('placeholder cursor')}
 assert quad.bounds.origin==bounds.origin && quad.bounds.width==1.5
 drop_owned(painted)
 set_focus(&ui,id,false)
 hidden:=element.prepaint(bounds,&host)
 assert hidden.cursor==none
 drop_owned(hidden)
 editor.value().set('text')
 unfocused:=element.prepaint(bounds,&host)
 assert unfocused.cursor==none && unfocused.lines[0].text=='text'
 drop_owned(unfocused)
 assert (FontSize{kind:.rem,value:2}).to_pixels(18)==36
 assert (FontSize{kind:.pixels,value:14}).to_pixels(18)==14
 drop_owned(element)
 drop_owned(editor)
 assert_released(&ui)
}
