// SPDX-License-Identifier: GPL-3.0-or-later
module inlays

import modules.editor.inlaymap
import modules.editor.inlayhints
import modules.gpui.gpuicolor
import modules.gpui.gpuiappcontext as context

// The logic responsible for managing inlays in the editor.
// Inlays are "not real" text mixed into the real buffer text. They attach
// to an anchor and display contents between the real text around it.
// Examples: LSP hints, debugger values, edit predictions, document colors,
// and other additions. DisplayMap and InlayMap manage their rendering.

pub type Inlay = inlaymap.Inlay
pub type InlayId = inlaymap.InlayId
pub type Anchor = inlaymap.Anchor

// A splice updates visible inlays. "Visible" also includes inlays ready
// for display after scrolling, pane activation or settings changes.
// Never display directly from the query cache: doing so introduces races
// and synchronization overhead. Splicing avoids flickering and jumps.
pub struct InlaySplice {
pub:
 to_remove []InlayId
 to_insert []Inlay
}
pub fn (splice &InlaySplice) is_empty() bool {
 return splice.to_remove.len == 0 && splice.to_insert.len == 0
}
pub fn hint(id InlayId,position Anchor,source &inlayhints.InlayHint) Inlay {
 mut text := source.text()
 right := source.padding_right && !text.ends_with(' ')
 left := source.padding_left && !text.starts_with(' ')
 if right { text += ' ' }
 if left { text = ' ' + text }
 // TODO: the position could be an ExcerptAnchor.
 return inlaymap.text_inlay(id,position,text)
}
pub fn mock_hint(id u64,position Anchor,text string) Inlay {
 return inlaymap.text_inlay(InlayId{kind:.hint,value:id},position,text)
}
pub fn color(id u64,position Anchor,rgba gpuicolor.Rgba) Inlay {
 hsla := gpuicolor.hsla_from_rgba(rgba)
 return inlaymap.color_inlay(id,position,inlaymap.Color{h:hsla.h,s:hsla.s,l:hsla.l,a:hsla.a})
}
pub fn edit_prediction(id u64,position Anchor,text string) Inlay {
 return inlaymap.text_inlay(InlayId{kind:.edit_prediction,value:id},position,text)
}
pub fn debugger(id u64,position Anchor,text string) Inlay {
 return inlaymap.text_inlay(InlayId{kind:.debugger_value,value:id},position,text)
}
pub fn repl_result(id u64,position Anchor,text string) Inlay {
 return inlaymap.text_inlay(InlayId{kind:.repl_result,value:id},position,text)
}
// InlayMap already stores the color swatch as the U+25FC character.
pub fn text['a](inlay &'a Inlay) &'a string { return &inlay.text }
pub fn get_color(inlay &Inlay) ?inlaymap.Color { return inlay.color }

pub struct InlineValueCache implements Owned {
pub mut:
 enabled bool
 inlays []InlayId
 // No task denotes the Rust Task::ready(None).
 refresh_task ?context.Task
}
pub fn new_inline_value_cache(enabled bool) InlineValueCache {
 return InlineValueCache{enabled:enabled}
}

pub struct Highlight {
pub:
 id InlayId
 start int
 end int
}
pub struct HighlightStyle {
pub:
 foreground ?gpuicolor.Hsla
 background ?gpuicolor.Hsla
 underline bool
}
pub interface EditorHost {
 has_hint_cache() bool
 inline_values_enabled() bool
 all_inlays() []Inlay
mut:
 remove_cached_hint(InlayId)
 pending_edit_targets() []InlayId
 remove_pending_edit(InlayId)
 splice_display(&[]InlayId,[]Inlay)
 highlight_display(string,[]Highlight,HighlightStyle)
 notify()
}
fn same_id(a InlayId,b InlayId) bool { return a.kind == b.kind && a.value == b.value }
fn contains_id(ids &[]InlayId,id InlayId) bool {
 for candidate in ids { if same_id(*candidate,id) { return true } }
 return false
}
fn has_insert(inlays &[]Inlay,id InlayId) bool {
 for candidate in inlays { if same_id(candidate.id,id) { return true } }
 return false
}
// Modify which hints are displayed in the editor.
pub fn splice_inlays(mut editor EditorHost,to_remove &[]InlayId,to_insert []Inlay) {
 if editor.has_hint_cache() {
  for id in to_remove { editor.remove_cached_hint(*id) }
  targets := editor.pending_edit_targets()
  for target in targets {
   if contains_id(to_remove,target) && !has_insert(&to_insert,target) { editor.remove_pending_edit(target) }
  }
 }
 editor.splice_display(to_remove,to_insert)
 editor.notify()
}
pub fn highlight_inlays(mut editor EditorHost,key string,highlights []Highlight,style HighlightStyle) {
 editor.highlight_display(key,highlights,style)
 editor.notify()
}
pub fn inline_values_enabled(editor &EditorHost) bool { return editor.inline_values_enabled() }
pub fn all_inlays(editor &EditorHost) []Inlay { return editor.all_inlays() }
