// SPDX-License-Identifier: GPL-3.0-or-later
module diagnostictoolbar

import ui
import sync.arc

pub enum EditorKind {project_diagnostics buffer_diagnostics other}
pub struct EditorToken {pub: id u64; kind EditorKind}
pub struct DiagnosticEntry implements IClone {pub: start u64; end u64; message string}
pub interface DiagnosticsToolbarEditor {
 // Informs toolbar whether warnings are included.
 include_warnings(u64) bool
 // Indicates whether diagnostics are being updated.
 is_updating(u64) bool
 // Returns diagnostics for the provided buffer ID.
 get_diagnostics_for_buffer(u64,u64) []DiagnosticEntry
mut:
 // Toggle warnings, stop updating or request the latest diagnostics.
 toggle_warnings(u64)
 stop_updating(u64)
 refresh_diagnostics(u64)
 dispatch_action(string)
 notify()
}
pub struct ToolbarControls {
mut:
 editor ?arc.Weak[EditorToken]
}
pub fn new() ToolbarControls {return ToolbarControls{}}
pub enum ToolbarItemLocation {hidden primary_right}
pub fn (mut controls ToolbarControls) set_active_pane_item(item ?arc.Arc[EditorToken]) ToolbarItemLocation {
 if editor:=item {
  if editor.get().kind in [.project_diagnostics,.buffer_diagnostics] {
   controls.editor=editor.downgrade()
   return .primary_right
  }
 }
 controls.editor=none
 return .hidden
}
fn (controls &ToolbarControls) editor_id() ?u64 {
 if weak:=controls.editor {
  editor:=weak.upgrade() or {return none}
  return editor.get().id
 }
 return none
}
pub fn (controls &ToolbarControls) handle(action &string,mut host DiagnosticsToolbarEditor) {
 match *action {
  'toggle_search' {host.dispatch_action('buffer_search::Deploy')}
  'inline_assist' {host.dispatch_action('assistant::InlineAssist')}
  'stop-updating' {
   if id:=controls.editor_id(){host.stop_updating(id);host.notify()}
  }
  'refresh-diagnostics' {if id:=controls.editor_id(){host.refresh_diagnostics(id)}}
  'toggle-warnings' {if id:=controls.editor_id(){host.toggle_warnings(id)}}
  else {}
 }
}
pub fn (controls &ToolbarControls) diagnostics(buffer_id u64,host &DiagnosticsToolbarEditor) []DiagnosticEntry {
 id:=controls.editor_id() or {return []DiagnosticEntry{}}
 return host.get_diagnostics_for_buffer(id,buffer_id)
}
pub struct Theme {pub: warning u32; error_color u32; disabled u32; text u32}
pub struct Control {
pub:
 id string
 icon string
 tooltip string
 color u32
}
pub fn (controls &ToolbarControls) items(agent_enabled bool,theme Theme,host &DiagnosticsToolbarEditor) []Control {
 mut include_warnings:=false
 mut updating:=false
 if id:=controls.editor_id(){include_warnings=host.include_warnings(id);updating=host.is_updating(id)}
 mut items:=[Control{'toggle_search','⌕','Buffer Search',theme.text}]
 if agent_enabled {items << Control{'inline_assist','✧','Inline Assist',theme.text}}
 if updating {items << Control{'stop-updating','■','Stop Diagnostics Update',theme.error_color}}
 else {items << Control{'refresh-diagnostics','↻','Refresh Diagnostics',theme.text}}
 items << Control{'toggle-warnings','⚠',if include_warnings{'Exclude Warnings'}else{'Include Warnings'},if include_warnings{theme.warning}else{theme.disabled}}
 return items
}
pub fn (controls &ToolbarControls) render(frame ui.Rect,agent_enabled bool,theme Theme,host &DiagnosticsToolbarEditor) ui.Element {
 items:=controls.items(agent_enabled,theme,host)
 mut children:=[]ui.Element{}
 for i in 0 .. items.len {
  item:=&items[i]
  children << ui.Element{kind:.button,id:item.id.clone(),action_id:item.id.clone(),text:item.icon.clone(),frame:ui.rect(f64(i)*28,0,24,24),enabled:true}
 }
 // Tooltip and icon color are supplied by the V UI host using items().
 return ui.view('diagnostics-toolbar',frame,ui.BoxStyle{transparent:true},children)
}
