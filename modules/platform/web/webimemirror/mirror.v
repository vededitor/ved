// Translation of crates/gpui_web/src/ime_mirror.rs.
module webimemirror

pub const context_chars = 512
pub const min_edge_chars = 64
pub struct Range { pub: start int end int }
pub enum Autocapitalize { none words sentences characters }
pub enum InputAction { unspecified enter done go next previous search send }
pub struct Configuration {
pub:
 suggestions bool
 autocorrect bool
 autocapitalize Autocapitalize
 input_action InputAction
}
// The browser adapter applies this element state. Fields are private so only
// sync changes the app's value and selection; observe_browser_edit imports a
// browser-originated mutation without writing it back to the DOM.
pub struct Textarea {
mut:
 value string
 selection_start ?int = 0
 selection_end ?int = 0
 focused bool
 read_only bool
 removed bool
 spellcheck bool
 attributes map[string]string
 style map[string]string
 value_writes int
 selection_writes int
}
pub struct ImeMirror {
mut:
 element Textarea
 text string
 selection Range
 window_hint int
 sync_scheduled bool
 selection_import_rejected bool
 generation u64
}
// The native host owns both the mirror and event queue. A task is an owned,
// one-shot dispatch ticket; stale/cancelled tickets cannot mutate a mirror.
pub struct SyncTask implements Owned { generation u64 }
pub struct Document {
pub:
 text string
 selection ?Range
 editable_range ?Range
 composing bool
}
pub fn new(touch_input bool) ImeMirror {
 mut mirror := ImeMirror{element: Textarea{style: {'position':'fixed','top':'0','left':'0','width':'1px','height':'1px','opacity':'0','font-size':'16px'}, attributes: map[string]string{}}}
 focus_element(mut mirror.element)
 if touch_input { mirror.element.attributes['inputmode'] = 'none' }
 mirror.apply_configuration(Configuration{})
 return mirror
}
pub fn (mut mirror ImeMirror) apply_configuration(config Configuration) {
 mirror.element.spellcheck = config.suggestions
 mirror.element.attributes['autocomplete'] = if config.suggestions { 'on' } else { 'off' }
 mirror.element.attributes['autocorrect'] = if config.autocorrect { 'on' } else { 'off' }
 mirror.element.attributes['autocapitalize'] = match config.autocapitalize { .none { 'off' } .words { 'words' } .sentences { 'sentences' } .characters { 'characters' } }
 if config.input_action == .unspecified { mirror.element.attributes.delete('enterkeyhint') }
 else { mirror.element.attributes['enterkeyhint'] = config.input_action.str() }
}
pub fn (mirror &'a ImeMirror) event_target['a]() &'a Textarea { return &mirror.element }
pub fn (mut mirror ImeMirror) focus() { focus_element(mut mirror.element) }
fn focus_element(mut element Textarea) { if !element.removed { element.focused = true } }
pub fn (mirror &ImeMirror) is_focused() bool { return mirror.element.focused && !mirror.element.removed }
pub fn (mut mirror ImeMirror) blur() { mirror.element.focused = false }
pub fn (mirror &ImeMirror) virtual_keyboard_enabled() bool { return mirror.element.attributes['inputmode'] != 'none' }
pub fn (mut mirror ImeMirror) set_read_only(value bool) { mirror.element.read_only = value }
pub fn (mut mirror ImeMirror) set_virtual_keyboard_enabled(enabled bool) { mirror.element.attributes['inputmode'] = if enabled { 'text' } else { 'none' } }
pub fn (mut mirror ImeMirror) remove() { mirror.element.removed = true; mirror.element.focused = false; mirror.sync_scheduled = false; mirror.generation++ }
pub fn (mirror &ImeMirror) value() string { return mirror.element.value.clone() }
pub fn (mirror &ImeMirror) selection_start() ?int { return mirror.element.selection_start }
pub fn (mirror &ImeMirror) element_selection_end() ?int { return mirror.element.selection_end }
pub fn (mirror &ImeMirror) stored_text() string { return mirror.text.clone() }
pub fn (mirror &ImeMirror) stored_selection() Range { return mirror.selection }
pub fn (mirror &ImeMirror) window_start_hint() int { return mirror.window_hint }
pub fn (mirror &ImeMirror) writes() (int,int) { return mirror.element.value_writes, mirror.element.selection_writes }
pub fn (mirror &ImeMirror) attribute(name &string) ?string { if *name in mirror.element.attributes { return mirror.element.attributes[*name].clone() }; return none }
pub fn (mirror &ImeMirror) style(name &string) ?string { if *name in mirror.element.style { return mirror.element.style[*name].clone() }; return none }
pub fn (mut mirror ImeMirror) observe_browser_edit(text string, selection Range) {
 mirror.element.value = text
 length := utf16_len(&mirror.element.value)
 mirror.element.selection_start = clamp_index(selection.start, length)
 mirror.element.selection_end = clamp_index(selection.end, length)
}
pub fn (mut mirror ImeMirror) adopt_element_state() {
 mirror.text = mirror.element.value.clone()
 start := mirror.selection_start() or { 0 }
 end := mirror.element_selection_end() or { start }
 mirror.selection = Range{start: start, end: end}
}
pub fn (mut mirror ImeMirror) reject_selection_import() { mirror.selection_import_rejected = true }
pub fn (mut mirror ImeMirror) schedule_sync() ?SyncTask {
 if mirror.sync_scheduled || mirror.element.removed { return none }
 mirror.sync_scheduled = true
 mirror.generation++
 return SyncTask{generation: mirror.generation}
}
// Only the host's next-event-loop-turn dispatcher may consume a ticket.
pub fn (mut mirror ImeMirror) run_scheduled(task SyncTask, doc &Document) {
 if !mirror.sync_scheduled || task.generation != mirror.generation || mirror.element.removed { return }
 mirror.sync_scheduled = false
 mirror.sync(doc)
}
fn (mut mirror ImeMirror) sync(doc &Document) {
 if doc.composing { return }
 rejected := mirror.selection_import_rejected
 mirror.selection_import_rejected = false
 if !rejected && mirror.text == mirror.element.value {
  start := mirror.selection_start() or { 0 }
  end := mirror.element_selection_end() or { start }
  if start != mirror.selection.start || end != mirror.selection.end { return }
 }
 selection := doc.selection or {
  if mirror.text.len > 0 { mirror.set_value(''); mirror.text = '' }
  mirror.selection = Range{}
  return
 }
 if mirror.is_consistent(doc, selection, doc.editable_range, min_edge_chars) { return }
 if mirror.move_selection_within_window(doc, selection, doc.editable_range, min_edge_chars) { return }
 mut start := int_max(selection.start-context_chars, 0)
 mut end := selection.end + context_chars
 if editable := doc.editable_range { start = int_max(start,editable.start); end = int_max(int_min(end,editable.end),start) }
 text, adjusted := text_for_range(&doc.text, Range{start:start,end:end})
 if mirror.text != text || mirror.element.value != text { mirror.set_value(text.clone()); mirror.text = text }
 mirror.window_hint = adjusted.start
 selection_start := int_max(selection.start-adjusted.start,0)
 selection_end := int_max(selection.end-adjusted.start,0)
 if mirror.element.selection_start != ?int(selection_start) || mirror.element.selection_end != ?int(selection_end) { mirror.set_selection_range(selection_start, selection_end) }
 mirror.selection = Range{start: mirror.element.selection_start or { selection_start }, end: mirror.element.selection_end or { selection_end }}
}
fn (mut mirror ImeMirror) set_value(text string) { mirror.element.value = text; mirror.element.value_writes++ }
fn (mut mirror ImeMirror) set_selection_range(start int, end int) {
 length := utf16_len(&mirror.element.value)
 mirror.element.selection_start = clamp_index(start,length)
 mirror.element.selection_end = clamp_index(end,length)
 mirror.element.selection_writes++
}
pub fn (mut mirror ImeMirror) move_selection_within_window(doc &Document, selected Range, editable ?Range, min_edge int) bool {
 length := utf16_len(&mirror.text)
 if length == 0 || mirror.element.value != mirror.text { return false }
 start := mirror.window_hint
 if range := editable { if start < range.start || start+length > range.end { return false } }
 left_boundary := if range := editable { range.start } else { 0 }
 if selected.start < start { return false }
 sel_start := selected.start-start
 sel_end := sel_start+selected.end-selected.start
 if sel_end > length || sel_end < sel_start { return false }
 if sel_start < min_edge && start > left_boundary { return false }
 document_text,_ := text_for_range(&doc.text,Range{start:start,end:start+length+1})
 document_length := utf16_len(&document_text)
 at_right := document_length == length || if range := editable { start+length >= range.end } else { false }
 if sel_end+min_edge > length && !at_right { return false }
 if !document_text.starts_with(mirror.text) || document_length > length+1 { return false }
 mirror.set_selection_range(sel_start,sel_end)
 if mirror.element.selection_start != ?int(sel_start) || mirror.element.selection_end != ?int(sel_end) { return false }
 mirror.selection = Range{start:sel_start,end:sel_end}
 return true
}
pub fn (mirror &ImeMirror) is_consistent(doc &Document, selected Range, editable ?Range, min_edge int) bool {
 start := mirror.selection.start
 end := mirror.selection.end
 length := utf16_len(&mirror.text)
 if length == 0 { return false }
 if mirror.element.selection_start != ?int(start) || mirror.element.selection_end != ?int(end) { return false }
 if selected.start < start { return false }
 window_start := selected.start-start
 if range := editable { if window_start < range.start || window_start+length > range.end { return false } }
 left_boundary := if range := editable { range.start } else { 0 }
 has_left := start >= min_edge || window_start <= left_boundary
 right_context := int_max(length-end,0)
 if !has_left || right_context < min_edge {
  window_end := window_start+length
  at_right := if range := editable { window_end >= range.end } else { text,_ := text_for_range(&doc.text,Range{start:window_end,end:window_end+1}); text.len == 0 }
  if !has_left || !at_right { return false }
 }
 document_text,_ := text_for_range(&doc.text,Range{start:window_start,end:window_start+length})
 if document_text != mirror.text || mirror.element.value != mirror.text { return false }
 return selected.end >= window_start && selected.end-window_start == end
}
pub fn utf16_len(text &string) int { mut n:=0; for c in text.runes() { n += if c > 0xffff {2} else {1} }; return n }
fn int_min(a int,b int) int { return if a<b {a} else {b} }
fn int_max(a int,b int) int { return if a>b {a} else {b} }
fn clamp_index(index int,length int) int { return int_min(int_max(index,0),length) }
// GPUI's TextInputHandler is an external boundary. This concrete in-memory
// adapter clips/widens UTF-16 ranges to scalar boundaries and reports its actual
// range exactly as the native handler does via its adjusted-range output.
pub fn text_for_range(text &string, range Range) (string,Range) {
 mut units:=0; mut bytes:=0; mut start_byte:=text.len; mut end_byte:=text.len
 mut actual_start:=0; mut actual_end:=0; mut found_start:=false; mut found_end:=false
 requested_start:=int_max(range.start,0)
 requested_end:=int_max(range.end,requested_start)
 for c in text.runes() {
  width:=if c>0xffff {2} else {1}
  if !found_start && units+width>requested_start { start_byte=bytes; actual_start=units; found_start=true }
  if !found_end && units>=requested_end { end_byte=bytes; actual_end=units; found_end=true }
  bytes += c.str().len
  units += width
 }
 if !found_start { actual_start=units }
 if !found_end { actual_end=units }
 if requested_end == requested_start && requested_start <= units {
  if found_start { end_byte=start_byte; actual_end=actual_start } else { end_byte=text.len }
 }
 if end_byte<start_byte { end_byte=start_byte; actual_end=actual_start }
 return text[start_byte..end_byte], Range{start:actual_start,end:actual_end}
}
