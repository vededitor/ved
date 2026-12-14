// SPDX-License-Identifier: Apache-2.0
module exampleeditor

import sync.arc

/// An editor that owns its own string internally, seeded with `text`.
/// Nothing to allocate or wire up at the call site.
pub fn new_editor(text string, runtime arc.Arc[Runtime]) Editor { return over(new_text(text),runtime) }
/// An editor over a string *you* own, so the value is shared in and out.
pub fn over(value SharedText, runtime arc.Arc[Runtime]) Editor {
 focus:=FocusHandle{lease:arc.new(FocusLease{id:runtime.get().host.create_focus(),runtime:runtime.clone()})}
 editor:=Editor{state:arc.new(EditorState{value:value,runtime:runtime,focus:focus})}
 state:=editor.state.get()
 focus_id:=state.focus.id()
 focus_sub:=state.runtime.get().host.subscribe_focus(focus_id,true,FocusCallback{editor:editor.state.downgrade()})
 blur_sub:=state.runtime.get().host.subscribe_focus(focus_id,false,FocusCallback{editor:editor.state.downgrade()})
 observer_id:=state.value.observe(editor.state.downgrade())
 mut target:=unsafe {editor.state.get()}
 target.observer_id=observer_id
 target.subscriptions << FocusSubscription{id:focus_sub,runtime:target.runtime.clone()}
 target.subscriptions << FocusSubscription{id:blur_sub,runtime:target.runtime.clone()}
 return editor
}
// The value is shared: anything can write it while we hold a cursor into
// it. Observe it so external writes (a) clamp the cursor back onto a char
// boundary before the next IME round-trip can slice out of bounds, and
// (b) notify us, so an `editor.cached(..)` subtree re-renders — the cache
// is keyed on *our* notify, not the value's.
fn (editor &Editor) value_changed() {
 content:=editor.text()
 mut cursor:=int_min(editor.status().cursor,content.len)
 for cursor>0 && !is_char_boundary(content,cursor) {cursor--}
 editor.set_cursor(cursor)
 editor.notify()
}
/// The current text. Read this from anywhere to get the value out.
pub fn (editor &Editor) text() string {return editor.state.get().value.read()}
pub fn (editor &Editor) start_blink() {
 mut state:=unsafe {editor.state.get()}
 state.guard.mutex.lock()
 state.visible=true
 state.generation++
 generation:=state.generation
 state.guard.mutex.unlock()
 task:=editor.spawn_blink_task(generation)
 state.guard.mutex.lock()
 state.blink_tasks.clear()
 state.blink_tasks << task
 state.guard.mutex.unlock()
}
pub fn (editor &Editor) stop_blink() {
 mut state:=unsafe {editor.state.get()}
 state.guard.mutex.lock()
 state.visible=false
 state.generation++
 state.blink_tasks.clear()
 state.guard.mutex.unlock()
 editor.notify()
}
fn (editor &Editor) spawn_blink_task(generation u64) BlinkTask {
 state:=editor.state.get()
 id:=state.runtime.get().host.start_timer(500,BlinkCallback{editor:editor.state.downgrade(),generation:generation})
 return BlinkTask{id:id,runtime:state.runtime.clone()}
}
fn (editor &Editor) reset_blink() {editor.start_blink()}
pub fn (editor &Editor) left() {
 content:=editor.text();cursor:=editor.status().cursor
 if cursor>0 {editor.set_cursor(previous_boundary(content,cursor))}
 editor.reset_blink();editor.notify()
}
pub fn (editor &Editor) right() {
 content:=editor.text();cursor:=editor.status().cursor
 if cursor<content.len {editor.set_cursor(next_boundary(content,cursor))}
 editor.reset_blink();editor.notify()
}
pub fn (editor &Editor) home() {editor.set_cursor(0);editor.reset_blink();editor.notify()}
pub fn (editor &Editor) end() {editor.set_cursor(editor.text().len);editor.reset_blink();editor.notify()}
pub fn (editor &Editor) backspace() {
 content:=editor.text();cursor:=editor.status().cursor
 if cursor>0 {
  prev:=previous_boundary(content,cursor)
  editor.state.get().value.set(content[..prev]+content[cursor..])
  editor.set_cursor(prev)
 }
 editor.reset_blink();editor.notify()
}
pub fn (editor &Editor) delete() {
 content:=editor.text();cursor:=editor.status().cursor
 if cursor<content.len {
  next:=next_boundary(content,cursor)
  editor.state.get().value.set(content[..cursor]+content[next..])
 }
 editor.reset_blink();editor.notify()
}
pub fn (editor &Editor) insert_newline() {
 content:=editor.text();cursor:=editor.status().cursor
 editor.state.get().value.set(content[..cursor]+'\n'+content[cursor..])
 editor.set_cursor(cursor+1)
 editor.reset_blink();editor.notify()
}
pub fn previous_boundary(content string, offset int) int {
 mut index:=0;mut previous:=0
 for cluster in content.graphemes() {
  if index>=offset {break}
  previous=index;index+=cluster.len
 }
 return previous
}
pub fn next_boundary(content string, offset int) int {
 mut index:=0
 for cluster in content.graphemes() {if index>offset {return index};index+=cluster.len}
 return content.len
}
pub fn offset_from_utf16(content string, offset int) int {
 mut utf8_offset:=0;mut utf16_count:=0
 for ch in content.runes() {
  if utf16_count>=offset {break}
  utf16_count+=if ch>0xffff {2}else{1}
  utf8_offset+=ch.str().len
 }
 return utf8_offset
}
pub fn offset_to_utf16(content string, offset int) int {
 mut utf16_offset:=0;mut utf8_count:=0
 for ch in content.runes() {
  if utf8_count>=offset {break}
  utf8_count+=ch.str().len
  utf16_offset+=if ch>0xffff {2}else{1}
 }
 return utf16_offset
}
pub struct TextRange {pub: start int end int}
pub fn range_to_utf16(content string, range TextRange) TextRange {return TextRange{start:offset_to_utf16(content,range.start),end:offset_to_utf16(content,range.end)}}
pub fn range_from_utf16(content string, range TextRange) TextRange {return TextRange{start:offset_from_utf16(content,range.start),end:offset_from_utf16(content,range.end)}}
pub fn (editor &Editor) focus_handle() FocusHandle {return editor.state.get().focus.clone()}
pub struct TextForRange {pub: text string actual_range TextRange}
pub fn (editor &Editor) text_for_range(range_utf16 TextRange) ?TextForRange {
 content:=editor.text();range:=range_from_utf16(content,range_utf16)
 return TextForRange{text:content[range.start..range.end].clone(),actual_range:range_to_utf16(content,range)}
}
pub struct Utf16Selection {pub: range TextRange reversed bool}
pub fn (editor &Editor) selected_text_range(_ignore_disabled_input bool) ?Utf16Selection {
 content:=editor.text();cursor:=offset_to_utf16(content,editor.status().cursor)
 return Utf16Selection{range:TextRange{start:cursor,end:cursor},reversed:false}
}
pub fn (editor &Editor) marked_text_range() ?TextRange {return none}
pub fn (editor &Editor) unmark_text() {}
pub fn (editor &Editor) replace_text_in_range(range_utf16 ?TextRange,new_text string) {
 content:=editor.text();cursor:=editor.status().cursor
 range:=if r:=range_utf16 {range_from_utf16(content,r)}else{TextRange{start:cursor,end:cursor}}
 next:=content[..range.start]+new_text+content[range.end..]
 editor.set_cursor(range.start+new_text.len)
 editor.state.get().value.set(next)
 editor.reset_blink();editor.notify()
}
pub fn (editor &Editor) replace_and_mark_text_in_range(range_utf16 ?TextRange,new_text string,_new_selected_range_utf16 ?TextRange) {editor.replace_text_in_range(range_utf16,new_text)}
pub fn (editor &Editor) bounds_for_range(_range TextRange,_bounds Bounds) ?Bounds {return none}
pub fn (editor &Editor) character_index_for_point(_point Point) ?int {return none}
pub fn (editor &Editor) render() EditorText {return EditorText{editor:editor.clone()}}
fn int_min(a int,b int) int {return if a<b {a}else{b}}
fn is_char_boundary(content string,index int) bool {return index==content.len || (index>=0 && index<content.len && (content[index]&u8(0xc0))!=u8(0x80))}
