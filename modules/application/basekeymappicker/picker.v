// SPDX-License-Identifier: GPL-3.0-or-later
module basekeymappicker

import ui
import sync.arc
import modules.settings.basekeymapsetting as keymaps
import modules.search.fuzzymatcher
import modules.search.fuzzystrings

// Toggles the base keymap selector modal.
pub const toggle_action='zed::ToggleBaseKeymapSelector'
pub struct SelectorToken {pub: id u64}
pub struct FsToken {pub: id u64}
pub struct BaseKeymapSelectorDelegate {
 selector arc.Weak[SelectorToken]
 fs arc.Arc[FsToken]
mut:
 matches []fuzzystrings.StringMatch
pub mut:
 selected_index int
}
pub fn new(selector arc.Weak[SelectorToken],fs arc.Arc[FsToken],base keymaps.BaseKeymap) BaseKeymapSelectorDelegate {
 mut index:=0
 options:=keymaps.options()
 for i in 0 .. options.len {if options[i].value==base {index=i;break}}
 return BaseKeymapSelectorDelegate{selector:selector,fs:fs,selected_index:index}
}
pub fn name() string {return 'base keymap selector'}
pub fn placeholder_text() string {return 'Select a base keymap...'}
pub fn (delegate &BaseKeymapSelectorDelegate) match_count() int {return delegate.matches.len}
pub fn (mut delegate BaseKeymapSelectorDelegate) set_selected_index(index int) {delegate.selected_index=index}

pub struct MatchJob {pub: query string; cancellation arc.Atomic[bool]}
pub fn (job MatchJob) run(executor &fuzzystrings.Executor) ![]fuzzystrings.StringMatch {
 mut candidates:=[]fuzzymatcher.StringCandidate{}
 names:=keymaps.names()
 for i in 0 .. names.len {candidates << fuzzymatcher.string_candidate(i,names[i].clone())}
 if job.query.len==0 {
  mut result:=[]fuzzystrings.StringMatch{}
  for i in 0 .. candidates.len {result << fuzzystrings.StringMatch{candidate_id:i,string:candidates[i].text.clone()}}
  return result
 }
 return fuzzystrings.match_strings(&candidates,&job.query,false,true,100,&job.cancellation,executor)
}
// The UI executor replaces pending jobs and applies only the current result
// to the weak picker owner.
pub fn update_matches(query string,cancellation arc.Atomic[bool]) MatchJob {
 return MatchJob{query:query,cancellation:cancellation}
}
pub fn (mut delegate BaseKeymapSelectorDelegate) finish_matches(matches []fuzzystrings.StringMatch) {
 delegate.matches=matches
 delegate.selected_index=min(delegate.selected_index,max(0,delegate.matches.len-1))
}
pub interface Host {
mut:
 register_toggle_action()
 toggle_modal()
 telemetry_setting_changed(string,string)
 update_settings_file(arc.Arc[FsToken],keymaps.BaseKeymapContent)
 emit_dismiss(u64)
}
pub fn init(mut host Host) {host.register_toggle_action()}
pub fn toggle(mut host Host) {host.toggle_modal()}
pub fn (delegate &BaseKeymapSelectorDelegate) dismissed(mut host Host) {
 if selector:=delegate.selector.upgrade(){host.emit_dismiss(selector.get().id)}
}
pub fn (delegate &BaseKeymapSelectorDelegate) confirm(mut host Host) {
 if delegate.selected_index>=0 && delegate.selected_index<delegate.matches.len {
  value:=keymaps.from_names(&delegate.matches[delegate.selected_index].string)
  host.telemetry_setting_changed('keymap',value.str())
  host.update_settings_file(delegate.fs.clone(),value.into_content())
 }
 delegate.dismissed(mut host)
}
pub interface HighlightHost {
 highlighted_label(string,[]int,ui.Rect,u32) ui.Element
}
pub fn (delegate &BaseKeymapSelectorDelegate) render_match(index int,selected bool,frame ui.Rect,bg u32,selection u32,text u32,host &HighlightHost) ?ui.Element {
 if index<0||index>=delegate.matches.len{return none}
 item:=&delegate.matches[index]
 return ui.view('keymap-${index}',frame,ui.BoxStyle{bg:if selected{selection}else{bg},radius:4},[
  host.highlighted_label(item.string.clone(),item.positions.clone(),ui.rect(8,0,frame.width-16,frame.height),text)
 ])
}
pub fn (delegate &BaseKeymapSelectorDelegate) render(frame ui.Rect,bg u32,selection u32,text u32,host &HighlightHost) ui.Element {
 mut children:=[]ui.Element{}
 children << ui.label('','Select a base keymap...',ui.rect(12,8,frame.width-24,28),ui.TextStyle{color:text})
 for i in 0 .. delegate.matches.len {
  if row:=delegate.render_match(i,i==delegate.selected_index,ui.rect(8,40+f64(i)*34,frame.width-16,32),bg,selection,text,host){children << row}
 }
 return ui.view('base-keymap-selector',frame,ui.BoxStyle{bg:bg},children)
}
