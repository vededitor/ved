// SPDX-License-Identifier: Apache-2.0
module exampleeditor

import sync.arc

pub struct Point {pub: x f32 y f32}
pub struct Bounds {pub: origin Point width f32 height f32}
pub struct Color {pub: h f32 s f32 l f32 a f32 = 1}
pub struct PaintQuad {pub: bounds Bounds color Color}
pub enum FontSizeKind { pixels rem }
pub struct FontSize {pub: kind FontSizeKind value f32}
pub fn (size FontSize) to_pixels(rem_size f32) f32 {return if size.kind==.rem {size.value*rem_size}else{size.value}}
pub struct TextStyle {pub: font string font_size FontSize color Color}
pub struct TextRun {pub: len int font string color Color background_color ?Color underline bool strikethrough bool}
pub struct LayoutStyle {pub: width_fraction f32 height_pixels f32}
pub enum TextAlign { left center right }
// Shaping, native layout, and painting are missing GPUI sibling operations.
// The adapter supplies real glyph positions and native resource ownership.
pub interface Metrics {x_for_index(index int) f32}
pub struct LineMetrics {pub: host Metrics}
pub struct ShapedLine {pub: text string metrics arc.Arc[LineMetrics]}
pub fn (line &ShapedLine) x_for_index(index int) f32 {return line.metrics.get().host.x_for_index(index)}
pub interface RenderHost {
 text_style() TextStyle
 rem_size() f32
 line_height() f32
 request_layout(style LayoutStyle) u64
 shape_line(text string,font_size f32,run TextRun) ShapedLine
 handle_input(focus FocusHandle,bounds Bounds,editor Editor)
 paint_line(line &ShapedLine,origin Point,line_height f32,align TextAlign) !
 paint_quad(quad PaintQuad)
}
// ---------------------------------------------------------------------------
// EditorText — the specialized renderer: shapes the text and paints the cursor.
// ---------------------------------------------------------------------------
pub struct EditorText {editor Editor}
pub struct EditorTextPrepaint {
pub:
 lines []ShapedLine
pub mut:
 cursor ?PaintQuad
}
pub fn (element &EditorText) id() ?string {return none}
pub fn (element &EditorText) source_location() ?string {return none}
pub fn (element &EditorText) request_layout(host &RenderHost) u64 {
 content:=element.editor.text()
 line_count:=content.split('\n').len
 return host.request_layout(LayoutStyle{width_fraction:1,height_pixels:host.line_height()*f32(if line_count>0 {line_count}else{1})})
}
pub fn (element &EditorText) prepaint(bounds Bounds,host &RenderHost) EditorTextPrepaint {
 editor:=&element.editor
 content:=editor.text();status:=editor.status();focused:=editor.state.get().focus.is_focused()
 style:=host.text_style();text_color:=style.color;font_size:=style.font_size.to_pixels(host.rem_size());line_height:=host.line_height()
 is_placeholder:=content.len==0
 mut lines:=[]ShapedLine{}
 if is_placeholder {
  placeholder:='Type here...'
  run:=TextRun{len:placeholder.len,font:style.font.clone(),color:Color{h:0,s:0,l:0.5,a:0.5}}
  lines << host.shape_line(placeholder,font_size,run)
 } else {
  for text in content.split('\n') {
   run:=TextRun{len:text.len,font:style.font.clone(),color:text_color}
   lines << host.shape_line(text.clone(),font_size,run)
  }
 }
 mut cursor:=?PaintQuad(none)
 if focused && status.cursor_visible && !is_placeholder {
  cursor_line,offset:=cursor_line_and_offset(content,status.cursor)
  line:=int_min(cursor_line,if lines.len>0 {lines.len-1}else{0})
  cursor_x:=lines[line].x_for_index(offset)
  cursor=PaintQuad{bounds:Bounds{origin:Point{x:bounds.origin.x+cursor_x,y:bounds.origin.y+line_height*f32(line)},width:1.5,height:line_height},color:text_color}
 } else if focused && status.cursor_visible && is_placeholder {
  cursor=PaintQuad{bounds:Bounds{origin:bounds.origin,width:1.5,height:line_height},color:text_color}
 }
 return EditorTextPrepaint{lines:lines,cursor:cursor}
}
pub fn (element &EditorText) paint(bounds Bounds,mut prepaint EditorTextPrepaint,host &RenderHost) {
 host.handle_input(element.editor.focus_handle(),bounds,element.editor.clone())
 line_height:=host.line_height()
 for i in 0..prepaint.lines.len {
  origin:=Point{x:bounds.origin.x,y:bounds.origin.y+line_height*f32(i)}
  host.paint_line(&prepaint.lines[i],origin,line_height,.left) or {panic(err.msg())}
 }
 if cursor:=prepaint.cursor {prepaint.cursor=none;host.paint_quad(cursor)}
}
pub fn cursor_line_and_offset(content string,cursor int) (int,int) {
 mut line_index:=0;mut line_start:=0;mut index:=0
 for ch in content.runes() {
  if index>=cursor {break}
  if ch==`\n` {line_index++;line_start=index+1}
  index+=ch.str().len
 }
 return line_index,cursor-line_start
}
pub enum Action {left right home end backspace delete}
pub struct ActionHandler {action Action editor Editor}
pub fn (handler &ActionHandler) invoke() {
 match handler.action {
  .left {handler.editor.left()}
  .right {handler.editor.right()}
  .home {handler.editor.home()}
  .end {handler.editor.end()}
  .backspace {handler.editor.backspace()}
  .delete {handler.editor.delete()}
 }
}
pub interface ActionSink {
mut:
 on_action(action Action,handler ActionHandler)
}
pub struct ActionInstaller {editor Editor}
pub fn standard_actions(editor Editor) ActionInstaller {return ActionInstaller{editor:editor}}
// Taking the installer by value preserves Rust FnOnce. Each installed action
// receives its own shared entity owner and can outlive this builder call.
pub fn (installer ActionInstaller) apply(mut element ActionSink) {
 defer {drop_owned(installer)}
 for action in [Action.left,.right,.home,.end,.backspace,.delete] {
  element.on_action(action,ActionHandler{action:action,editor:installer.editor.clone()})
 }
}
