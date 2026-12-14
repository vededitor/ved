module editorsignaturehelp

import math
import sync.arc

pub enum HiddenBy { auto_close escape selection }
pub struct Range {
pub:
 start int
 end int
}
pub struct BracketPair {
pub:
 start Range
 end Range
}
pub struct BufferSnapshot {
pub:
 text string
 brackets []BracketPair
}
pub struct Markdown {
pub:
 text string
}
pub struct HighlightStyle {
pub:
 color ?u32
 background ?u32
 bold bool
 italic bool
 underline bool
}
pub struct Highlight {
pub:
 range Range
 style HighlightStyle
}
pub struct TextStyle implements IClone {
pub:
 color u32
 font_family string
 font_fallbacks []string
 font_features []string
 font_size f32 = 14
 font_weight int = 400
 line_height f32 = 1.5
}
pub struct SignatureParameter implements IClone {
pub:
 documentation ?arc.Arc[Markdown]
}
pub struct ServerSignature implements IClone {
pub:
 label arc.Arc[string]
 documentation ?arc.Arc[Markdown]
 highlights []Highlight
 active_parameter ?int
 parameters []SignatureParameter
}
pub struct ServerHelp implements IClone {
pub:
 signatures []ServerSignature
 active_signature int
}
pub struct SignatureHelp implements IClone {
pub:
 label arc.Arc[string]
 documentation ?arc.Arc[Markdown]
 highlights []Highlight
 active_parameter ?int
 parameter_documentation ?arc.Arc[Markdown]
}
pub struct SignatureHelpPopover {
pub mut:
 style TextStyle
 signatures []SignatureHelp
 current_signature int
 scroll_offset f64
}
pub struct TaskStatus {
pub:
 cancelled arc.Atomic[bool]
 completed arc.Atomic[bool]
}
pub struct SignatureTask implements Drop {
pub:
 id u64
 ready_at_ms i64
 status arc.Arc[TaskStatus]
}
pub fn (mut task SignatureTask) drop() {
 if !task.status.get().completed.load() { task.status.get().cancelled.store(true) }
 task.status.drop()
}
pub struct SignatureHelpState {
pub mut:
 task ?SignatureTask
 popover_value SignatureHelpPopover
 shown bool
 hidden_by ?HiddenBy
}
pub struct LspRequest {
pub:
 id u64
 position int
}
pub struct LabelHighlights implements IClone {
pub:
 label string
 highlights []Highlight
}
pub struct Editor {
pub mut:
 auto_signature_help ?bool
 global_auto_signature_help bool = true
 signature_help_state SignatureHelpState
 selection_head int
 selection_tail int
 selection_empty bool = true
 buffer BufferSnapshot
 pending_rename bool
 visible_completions bool
 has_text_anchor bool = true
 has_lsp_store bool = true
 hover_delay_ms i64 = 300
 clock_ms i64
 next_task_id u64
 requests []LspRequest
 notifications int
 language_highlights []LabelHighlights
 theme_style TextStyle
}
pub struct Size {
pub:
 width f32
 height f32
}
pub struct MarkdownSection {
pub:
 document arc.Arc[Markdown]
 separator bool = true
 copy_button_hidden bool = true
 wrap_button_hidden bool = true
 code_border bool
}
pub struct RenderedPopover {
pub mut:
 url_target ?arc.Weak[EditorEntity]
pub:
 empty bool
 label string
 style TextStyle
 highlights []Highlight
 sections []MarkdownSection
 max_size Size
 scroll_offset f64
 scrollbar bool = true
 controls bool
 page string
 previous_action string
 next_action string
 previous_tooltip string
 next_tooltip string
 stop_left_mouse_down bool = true
 stop_mouse_move bool = true
 elevation int = 2
}
pub fn new_editor(text string, brackets []BracketPair) Editor {
 return Editor{buffer: BufferSnapshot{text, brackets}, theme_style: TextStyle{font_family: 'monospace'.to_owned()}}
}
pub fn new_signature(label string) ServerSignature { return ServerSignature{label: arc.new(label)} }
pub fn (mut editor Editor) toggle_auto_signature_help_menu() {
 enabled := editor.auto_signature_help_enabled()
 editor.auto_signature_help = !enabled
 if !enabled { editor.show_signature_help() } else { editor.hide_signature_help(.auto_close) }
}
pub fn (mut editor Editor) hide_signature_help(reason HiddenBy) bool {
 if !editor.signature_help_state.is_shown() { return false }
 editor.signature_help_state.task = none
 editor.signature_help_state.hide(reason)
 editor.notifications++
 return true
}
pub fn (editor &Editor) auto_signature_help_enabled() bool { return editor.auto_signature_help or { editor.global_auto_signature_help } }
fn (buffer &BufferSnapshot) clip_offset(offset int, right bool) int {
 mut clipped := math.min(math.max(offset, 0), buffer.text.len)
 for clipped > 0 && clipped < buffer.text.len && buffer.text[clipped] & 0xc0 == 0x80 {
  if right { clipped++ } else { clipped-- }
 }
 return clipped
}
fn (buffer &BufferSnapshot) bracket_range(position int) Range {
 start := if position == 0 { 0 } else { position - 1 }
 end := math.min(position + 1, buffer.text.len)
 return Range{buffer.clip_offset(start, false), buffer.clip_offset(end, true)}
}
fn (buffer &BufferSnapshot) enclosing(position int) ?BracketPair {
 search := buffer.bracket_range(position)
 mut found := ?BracketPair(none)
 mut length := int(0x7fffffff)
 for pair in buffer.brackets {
  if pair.start.start < 0 || pair.start.end > buffer.text.len || pair.end.start < 0 || pair.end.end > buffer.text.len { continue }
  first := buffer.text[pair.start.start..pair.start.end]
  last := buffer.text[pair.end.start..pair.end.end]
  mut quote_like := false
  for quote in ["'", '"', '`'] { if first == quote || last == quote { quote_like = true } }
  if quote_like { continue }
  if pair.start.start > search.start || pair.end.end < search.end { continue }
  if pair.start.start == position || pair.end.end == position { continue }
  span := pair.end.end - pair.start.start
  if span < length { found = pair; length = span }
 }
 return found
}
pub fn (mut editor Editor) should_open_signature_help_automatically(old_cursor_position int) bool {
 if !(editor.signature_help_state.is_shown() || editor.auto_signature_help_enabled()) { return false }
 if !editor.selection_empty && editor.selection_head != editor.selection_tail {
  editor.signature_help_state.hide(.selection)
  return false
 }
 previous := editor.buffer.enclosing(old_cursor_position)
 current := editor.buffer.enclosing(editor.selection_head)
 if current == none {
  editor.signature_help_state.hide(.auto_close)
  return false
 }
 if previous == none { return true }
 condition := editor.signature_help_state.hidden_by_selection() || previous != current || (previous == current && editor.signature_help_state.is_shown())
 if !condition { editor.signature_help_state.hide(.auto_close) }
 return condition
}
pub fn (mut editor Editor) show_signature_help() { editor.show_signature_help_impl(false) }
pub fn (mut editor Editor) show_signature_help_auto() { editor.show_signature_help_impl(true) }
pub fn (mut editor Editor) show_signature_help_impl(use_delay bool) {
 if editor.pending_rename || editor.visible_completions { return }
 editor.signature_help_state.task = none
 if !editor.has_text_anchor || !editor.has_lsp_store { return }
 editor.next_task_id++
 id := editor.next_task_id
 editor.requests << LspRequest{id, editor.selection_head}
 delay := if use_delay { editor.hover_delay_ms } else { 0 }
 task := SignatureTask{id: id, ready_at_ms: editor.clock_ms + delay, status: arc.new(TaskStatus{cancelled: arc.new_atomic(false), completed: arc.new_atomic(false)})}
 editor.signature_help_state.set_task(task)
}
pub fn (state &SignatureHelpState) task_status() ?arc.Arc[TaskStatus] {
 if state.task != none { return state.task.status.clone() }
 return none
}
fn (signature &ServerSignature) clone_documentation() ?arc.Arc[Markdown] {
 if signature.documentation != none { return signature.documentation.clone() }
 return none
}
fn (parameter &SignatureParameter) clone_documentation() ?arc.Arc[Markdown] {
 if parameter.documentation != none { return parameter.documentation.clone() }
 return none
}
pub fn (mut editor Editor) complete_signature_help(id u64, responses []ServerHelp, failed bool) bool {
 if editor.signature_help_state.task == none { return false }
 if editor.signature_help_state.task.id != id || editor.clock_ms < editor.signature_help_state.task.ready_at_ms || editor.signature_help_state.task.status.get().cancelled.load() { return false }
 editor.signature_help_state.task.status.get().completed.store(true)
 if failed || responses.len == 0 { editor.signature_help_state.hide(.auto_close); return true }
 response := &responses[0]
 mut signatures := []SignatureHelp{}
 for signature in response.signatures {
  mut highlights := signature.highlights.clone()
  for syntax in editor.language_highlights {
   if syntax.label == *signature.label.get() { highlights = combine_highlights(&highlights, &syntax.highlights) }
  }
  mut parameter_doc := ?arc.Arc[Markdown](none)
  if index := signature.active_parameter {
   if index >= 0 && index < signature.parameters.len { parameter_doc = signature.parameters[index].clone_documentation() }
  }
  signatures << SignatureHelp{
   label: signature.label.clone()
   documentation: signature.clone_documentation()
   highlights: highlights
   active_parameter: signature.active_parameter
   parameter_documentation: parameter_doc
  }
 }
 if signatures.len == 0 { editor.signature_help_state.hide(.auto_close); return true }
 current := math.min(response.active_signature, signatures.len - 1)
 editor.signature_help_state.set_popover(SignatureHelpPopover{style: editor.theme_style.clone(), signatures: signatures, current_signature: current})
 editor.notifications++
 return true
}
pub fn (mut state SignatureHelpState) set_task(task SignatureTask) { state.task = task; state.hidden_by = none }
// Keep mutable access inside a scoped visit: an optional returned reference is
// not reliably constrained by the current ownership compiler.
pub interface PopoverUpdate {
mut:
 apply(mut SignatureHelpPopover)
}
pub fn (mut state SignatureHelpState) popover_mut(mut update PopoverUpdate) bool {
 if !state.shown { return false }
 update.apply(mut state.popover_value)
 return true
}
pub fn (mut state SignatureHelpState) set_popover(popover SignatureHelpPopover) { state.popover_value = popover; state.shown = true; state.hidden_by = none }
pub fn (mut state SignatureHelpState) hide(reason HiddenBy) {
 if state.hidden_by != none { return }
 state.popover_value = SignatureHelpPopover{}
 state.shown = false
 state.hidden_by = reason
}
pub fn (state &SignatureHelpState) hidden_by_selection() bool { if reason := state.hidden_by { return reason == .selection }; return false }
pub fn (state &SignatureHelpState) is_shown() bool { return state.shown }
pub fn (state &SignatureHelpState) has_multiple_signatures() bool { return state.shown && state.popover_value.signatures.len > 1 }
fn merged_style(a HighlightStyle, b HighlightStyle) HighlightStyle {
 return HighlightStyle{color: if b.color != none { b.color } else { a.color }, background: if b.background != none { b.background } else { a.background }, bold: a.bold || b.bold, italic: a.italic || b.italic, underline: a.underline || b.underline}
}
fn combine_highlights(first &[]Highlight, second &[]Highlight) []Highlight {
 mut boundaries := []int{}
 for item in first { boundaries << [item.range.start, item.range.end] }
 for item in second { boundaries << [item.range.start, item.range.end] }
 boundaries.sort()
 mut result := []Highlight{}
 for i in 0 .. math.max(0, boundaries.len - 1) {
  left := boundaries[i]
  right := boundaries[i + 1]
  if left == right { continue }
  mut style := HighlightStyle{}
  mut covered := false
  for item in first { if item.range.start <= left && item.range.end >= right { style = merged_style(style, item.style); covered = true } }
  for item in second { if item.range.start <= left && item.range.end >= right { style = merged_style(style, item.style); covered = true } }
  if covered { result << Highlight{Range{left, right}, style} }
 }
 return result
}
pub fn (popover &SignatureHelpPopover) render(max_size Size) RenderedPopover {
 if popover.current_signature < 0 || popover.current_signature >= popover.signatures.len { return RenderedPopover{empty: true} }
 signature := &popover.signatures[popover.current_signature]
 mut sections := []MarkdownSection{}
 if signature.parameter_documentation != none { sections << MarkdownSection{document: signature.parameter_documentation.clone()} }
 if signature.documentation != none { sections << MarkdownSection{document: signature.documentation.clone()} }
 multiple := popover.signatures.len > 1
 return RenderedPopover{
  label: signature.label.get().clone()
  style: popover.style.clone()
  highlights: signature.highlights.clone()
  sections: sections
  max_size: max_size
  scroll_offset: popover.scroll_offset
  controls: multiple
  page: if multiple { '${popover.current_signature + 1}/${popover.signatures.len}' } else { '' }
  previous_action: if multiple { 'SignatureHelpPrevious' } else { '' }
  next_action: if multiple { 'SignatureHelpNext' } else { '' }
  previous_tooltip: if multiple { 'Previous Signature' } else { '' }
  next_tooltip: if multiple { 'Next Signature' } else { '' }
 }
}

pub struct EditorEntity {
pub:
 workspace ?u64
}
pub struct RenderContext {
pub:
 editor ?arc.Weak[EditorEntity]
}
pub struct UrlOpenRequest {
pub:
 workspace ?u64
 link string
}
pub fn (popover &SignatureHelpPopover) render_with_context(max_size Size, context &RenderContext) RenderedPopover {
 mut rendered := popover.render(max_size)
 if context.editor != none { rendered.url_target = context.editor.clone() }
 return rendered
}
pub fn (rendered &RenderedPopover) on_url_click(link string) UrlOpenRequest {
 mut workspace := ?u64(none)
 if rendered.url_target != none {
  if editor := rendered.url_target.upgrade() { workspace = editor.get().workspace }
 }
 return UrlOpenRequest{workspace: workspace, link: link}
}
