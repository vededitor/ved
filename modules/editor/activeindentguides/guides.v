// SPDX-License-Identifier: GPL-3.0-or-later
module activeindentguides

import sync.arc

pub struct RowRange {pub: start int; end int}
pub struct Point {pub: row int; column int}
pub struct PointRange {pub: start Point; end Point}
pub struct LineIndent {pub: spaces int; tabs int; empty bool}
pub fn (indent LineIndent) len(tab_size int) int {return indent.spaces+indent.tabs*tab_size}
pub struct IndentGuide {
pub:
 buffer_id u64
 start_row int
 end_row int
 indent_level int
 tab_size int
}
pub struct ActiveIndentedRange {pub: rows RowRange; indent LineIndent}
pub interface Snapshot {
 is_singleton() bool
 max_row() int
 line_indent(int) LineIndent
 enclosing_indent(int) ?ActiveIndentedRange
 folds(RowRange) []PointRange
 guides(RowRange,bool) []IndentGuide
}
pub struct RefreshJob {pub: snapshot arc.Arc[Snapshot]; cursor_row int}
pub fn (job &RefreshJob) resolve() ?ActiveIndentedRange {return job.snapshot.get().enclosing_indent(job.cursor_row)}
pub struct ActiveIndentGuidesState {
pub mut:
 dirty bool
 cursor_row int
 pending_refresh bool
 active_indent_range ?ActiveIndentedRange
}
pub fn (state &ActiveIndentGuidesState) should_refresh() bool {return !state.pending_refresh&&state.dirty}
pub fn should_recalculate_indented_range(previous int,next int,range ActiveIndentedRange,snapshot &Snapshot) bool {
 if previous==next{return false}
 if !snapshot.is_singleton(){return true}
 if next<range.rows.start||next>=range.rows.end{return true}
 old:=snapshot.line_indent(previous)
 new:=snapshot.line_indent(next)
 if old.empty||new.empty||old!=new||snapshot.max_row()==next{return true}
 following:=snapshot.line_indent(next+1)
 return following.empty||following!=old
}
pub interface Host {
mut:
 // Wait at most 200 microseconds on foreground; retain job for background
 // completion if unresolved. Return true if completion was immediate.
 resolve_with_timeout(RefreshJob,int) RefreshResult
 is_buffer_folded(u64) bool
}
pub struct RefreshResult {pub: completed bool; range ?ActiveIndentedRange}
pub fn (mut state ActiveIndentGuidesState) finish_refresh(range ?ActiveIndentedRange) {
 state.active_indent_range=range
 state.pending_refresh=false
}
pub fn (mut state ActiveIndentGuidesState) find_active_indent_guide_indices(guides &[]IndentGuide,snapshot &arc.Arc[Snapshot],cursor int,mut host Host) ?[]int {
 changed:=if range:=state.active_indent_range {should_recalculate_indented_range(state.cursor_row,cursor,range,snapshot.get())}else{state.cursor_row!=cursor}
 if changed {state.dirty=true}else{state.cursor_row=cursor}
 if state.should_refresh(){
  state.cursor_row=cursor
  state.dirty=false
  if guides.len==0{return none}
  // Try briefly on foreground, then move to a background task.
  result:=host.resolve_with_timeout(RefreshJob{snapshot:snapshot.clone(),cursor_row:cursor},200)
  if !result.completed {state.pending_refresh=true;return none}
  state.active_indent_range=result.range
 }
 range:=state.active_indent_range or {return none}
 mut matches:=[]int{}
 for i in 0 .. guides.len{
  guide:=guides[i]
  // Exact, partially visible, or enclosed indent matches.
  if guide.indent_level==range.indent.len(guide.tab_size)&&range.rows.start<=guide.end_row&&guide.start_row<=range.rows.end{matches<<i}
 }
 return matches
}
fn compare(a Point,b Point) int {
 if a.row<b.row{return -1}
 if a.row>b.row{return 1}
 if a.column<b.column{return -1}
 if a.column>b.column{return 1}
 return 0
}
pub fn merged_folds(folds &[]PointRange) []PointRange {
 mut result:=[]PointRange{}
 for i in 0 .. folds.len {
  fold:=folds[i]
  if result.len>0&&compare(result[result.len-1].end,fold.start)>=0{
   if compare(fold.end,result[result.len-1].end)>0{
    previous:=result.pop()
    result<<PointRange{start:previous.start,end:fold.end}
   }
  }else{result<<fold}
 }
 return result
}
pub fn indent_guides_in_range(visible RowRange,ignore_disabled bool,snapshot &Snapshot,mut host Host) []IndentGuide {
 folds:=snapshot.folds(visible)
 merged:=merged_folds(&folds)
 guides:=snapshot.guides(visible,ignore_disabled)
 mut result:=[]IndentGuide{}
 for guide in guides{
  if host.is_buffer_folded(guide.buffer_id){continue}
  mut hidden:=false
  for fold in merged{
   if compare(fold.start,Point{row:guide.start_row})<0&&compare(fold.end,Point{row:guide.end_row})>=0{hidden=true;break}
  }
  if !hidden{result<<guide}
 }
 return result
}
pub fn indent_guides(show_override ?bool,singleton_enabled ?bool,visible RowRange,snapshot &Snapshot,mut host Host) ?[]IndentGuide {
 enabled:=show_override or {singleton_enabled or {true}}
 if !enabled{return none}
 return indent_guides_in_range(visible,show_override==true,snapshot,mut host)
}
