// SPDX-License-Identifier: GPL-3.0-or-later
module quickactionpreview

import ui
import sync.arc
import modules.application.quickactionbar as bar

pub enum PreviewKind {markdown svg tabular_data}
pub struct PreviewTarget {pub: kind PreviewKind; owner arc.Arc[bar.NativeLease]}
pub struct PreviewButton {
pub:
 target PreviewTarget
 workspace arc.Weak[bar.NativeLease]
 item arc.Arc[bar.NativeLease]
}
pub interface Host {
 as_editor(&arc.Arc[bar.NativeLease]) ?arc.Arc[bar.NativeLease]
 as_multi_buffer(&arc.Arc[bar.NativeLease]) ?arc.Arc[bar.NativeLease]
 is_markdown(&arc.Arc[bar.NativeLease]) bool
 is_svg(&arc.Arc[bar.NativeLease]) bool
 is_tabular_data(&arc.Arc[bar.NativeLease]) bool
 alt_click_label() string
mut:
 pane_for(&arc.Arc[bar.NativeLease],&arc.Arc[bar.NativeLease]) ?u64
 open_preview(&arc.Arc[bar.NativeLease],u64,PreviewKind,arc.Arc[bar.NativeLease],bool)
}
// Resolve against this toolbar's own item, not the focused workspace pane.
pub fn target(item &arc.Arc[bar.NativeLease],host &Host) ?PreviewTarget{
 if editor:=host.as_editor(item){
  if host.is_markdown(&editor){return PreviewTarget{kind:.markdown,owner:editor}}
 }
 if buffer:=host.as_multi_buffer(item){
  if host.is_svg(&buffer){return PreviewTarget{kind:.svg,owner:buffer}}
 }
 if editor:=host.as_editor(item){
  if host.is_tabular_data(&editor){return PreviewTarget{kind:.tabular_data,owner:editor}}
 }
 return none
}
pub fn new_button(item &arc.Arc[bar.NativeLease],workspace &arc.Weak[bar.NativeLease],host &Host) ?PreviewButton {
 value:=target(item,host) or {return none}
 return PreviewButton{target:value,workspace:workspace.clone(),item:item.clone()}
}
pub fn (button &PreviewButton) action_id() string{
 return match button.target.kind{.markdown{'toggle-markdown-preview'}.svg{'toggle-svg-preview'}.tabular_data{'toggle-tabular-preview'}}
}
pub fn (button &PreviewButton) tooltip(host &Host) string{
 label:=match button.target.kind{.markdown{'Preview Markdown'}.svg{'Preview SVG'}.tabular_data{'Preview Tabular Data'}}
 return '${label} · ${host.alt_click_label()} to open in a split'
}
pub fn (button &PreviewButton) render(frame ui.Rect,host &Host) ui.Element{
 id:=button.action_id()
 return ui.Element{kind:.button,id:id.clone(),action_id:id,text:'◉',frame:frame,tooltip:button.tooltip(host),accessibility_label:button.tooltip(host),enabled:true}
}
pub fn (button &PreviewButton) click(alt bool,mut host Host){
 workspace:=button.workspace.upgrade() or {return}
 pane:=host.pane_for(&workspace,&button.item) or {return}
 host.open_preview(&workspace,pane,button.target.kind,button.target.owner.clone(),alt)
}
