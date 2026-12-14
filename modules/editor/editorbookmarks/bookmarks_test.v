// vtest vflags: -ownership
module editorbookmarks

import modules.project.projectbookmarkstore as bookmarks
import sync.arc

fn native_release(_ u64) {}
fn buffer() bookmarks.Buffer{return bookmarks.new_buffer(1,native_release)}
fn store_path(_ &bookmarks.Buffer) ?string{return '/a'}
fn store_snapshot(_ &bookmarks.Buffer) !bookmarks.Snapshot{return bookmarks.Snapshot{lines:['a','b','c','d']}}
fn store_anchor(_ &bookmarks.Buffer,p bookmarks.Point) !bookmarks.Anchor{return bookmarks.Anchor{row:p.row,column:p.column}}
fn store_file(_ &bookmarks.Buffer) !bookmarks.FileState{return bookmarks.FileState{present:true,exists:true}}
fn store_sub(_ &bookmarks.Buffer) !bookmarks.Buffer{return bookmarks.new_buffer(10,native_release)}
fn store_work_sub() !bookmarks.Buffer{return bookmarks.new_buffer(11,native_release)}
fn shared_store() arc.Arc[SharedStore]{
 native:=arc.new(bookmarks.Host{absolute_path:store_path,snapshot:store_snapshot,anchor_after:store_anchor,file_state:store_file,subscribe_buffer:store_sub,subscribe_worktree:store_work_sub})
 return share_store(bookmarks.new_store(native) or {panic(err)})
}
fn editor_snapshot() !Snapshot{return Snapshot{length:40,max_row:3,max_column:1,selections:[Selection{id:1,head:Anchor{row:0}},Selection{id:3,head:Anchor{row:2,offset:20}},Selection{id:2,head:Anchor{row:2,column:1,offset:21}}]}}
fn before_row(row u32) !Anchor{return Anchor{row:row,offset:u64(row)*10}}
fn target_at(anchor Anchor) ?BookmarkTarget{return BookmarkTarget{buffer:buffer(),anchor:anchor,buffer_anchor:bookmarks.Anchor{row:anchor.row,column:anchor.column}}}
fn buffer_ranges(_ OffsetRange) ![]BufferRange{b:=buffer();snap:=store_snapshot(&b)!;return [BufferRange{buffer:b,range:bookmarks.AnchorRange{end:bookmarks.Anchor{row:3}},snapshot:snap}]}
fn mapped(_ &bookmarks.Buffer,anchor bookmarks.Anchor) ?Anchor{return Anchor{row:anchor.row,column:anchor.column,offset:u64(anchor.row)*10+anchor.column}}
fn resolvable(anchor Anchor) bool{return !anchor.maximum && anchor.row<=3}
fn unfold(range Range,inclusive bool,autoscroll bool) ! {assert range.start==range.end;assert inclusive && !autoscroll}
fn select_range(range Range,scroll Scroll,_ bool) ! {assert range.start.offset==0 || range.start.offset==20;assert scroll==.center}
fn paths() ![]string{return ['/stale']}
fn path_key(_ &bookmarks.Buffer) !string{return '/a'}
fn set_excerpts(path string,_ bookmarks.Buffer,ranges []bookmarks.PointRange,context u32) ! {assert path=='/a';assert context==2;for i in 1..ranges.len{assert ranges[i-1].start.row<=ranges[i].start.row}}
fn inside(_ &bookmarks.Buffer,range bookmarks.PointRange) !bookmarks.AnchorRange{return bookmarks.AnchorRange{start:bookmarks.Anchor{row:range.start.row,column:range.start.column},end:bookmarks.Anchor{row:range.end.row,column:range.end.column}}}
fn remove(path string) ! {assert path=='/stale'}
fn tab_subscription(_ &arc.Arc[SharedStore]) !bookmarks.Buffer{return bookmarks.new_buffer(20,native_release)}
fn fixture_multibuffer_subscription() !bookmarks.Buffer{return bookmarks.new_buffer(21,native_release)}
fn empty_items() ![]Item{return []Item{}}
fn no_emit(_ &[]Range) ! {}
fn fixture_host() arc.Arc[Host]{return arc.new(Host{snapshot:editor_snapshot,anchor_before_row:before_row,target:target_at,buffer_ranges:buffer_ranges,map_anchor:mapped,can_resolve:resolvable,unfold:unfold,select:select_range,existing_paths:paths,path_key:path_key,set_excerpts:set_excerpts,inside_range:inside,remove_excerpts:remove,subscribe_store:tab_subscription,subscribe_multibuffer:fixture_multibuffer_subscription,items:empty_items,emit_populated:no_emit})}
fn test_multicursor_toggle_mixed_rows_and_prompt_owner() {
 store:=shared_store()
 store.get().toggle(buffer(),bookmarks.Anchor{row:0},'keep') or {panic(err)}
 mut editor:=new_editor(fixture_host(),store.clone())
 editor.toggle_bookmark_with_label() or {panic(err)}
 mut blocks:=editor.take_edit_blocks()
 assert blocks.len==1
 block:=blocks.pop()
 assert block.target.anchor.row==2 && !block.editing
 block.commit('added') or {panic(err)}
 b:=buffer()
 assert store.get().label(&b,bookmarks.Anchor{row:0}) or {panic('label')} == 'keep'
 assert store.get().label(&b,bookmarks.Anchor{row:2}) or {panic('label')} == 'added'
 editor.toggle_bookmark() or {panic(err)}
 assert store.get().empty()
}
fn test_navigation_wrap_and_row_highlights() {
 store:=shared_store()
 store.get().toggle(buffer(),bookmarks.Anchor{row:0},'first') or {panic(err)}
 store.get().toggle(buffer(),bookmarks.Anchor{row:2},'third') or {panic(err)}
 mut editor:=new_editor(fixture_host(),store.clone())
 editor.go_to_next_bookmark() or {panic(err)}
 editor.go_to_previous_bookmark() or {panic(err)}
 editor.on_bookmarks_populated(&[Range{start:Anchor{row:2}},Range{start:Anchor{row:3}},Range{start:Anchor{row:9}}]) or {panic(err)}
 assert editor.highlights.len==2
 assert editor.highlights[0].end.row==3
 assert editor.highlights[1].end.column==1
 editor.set_show_bookmarks(false)
 assert (editor.show_bookmarks or {panic('show')})==false
}
fn test_tab_refresh_coalescing_and_weak_defer() {
 store:=shared_store()
 store.get().toggle(buffer(),bookmarks.Anchor{row:2},'third') or {panic(err)}
 store.get().toggle(buffer(),bookmarks.Anchor{row:0},'first') or {panic(err)}
 host:=fixture_host()
 tab:=new_tab(store.clone(),host.clone(),store.get().locations() or {panic(err)}) or {panic(err)}
 ranges:=tab.get().populated_ranges()
 assert ranges.len==2 && ranges[0].start.row==0
 tab.get().on_store_event(.label_changed)
 assert (refresh(&tab) or {panic(err)}).len==0
 tab.get().schedule_refresh();tab.get().schedule_refresh()
 mut jobs:=refresh(&tab) or {panic(err)}
 assert jobs.len==1
 jobs.pop().run() or {panic(err)}
 assert (refresh(&tab) or {panic(err)}).len==0
 first:=defer_populated(&tab) or {panic('first')}
 assert defer_populated(&tab)==none
 first.run() or {panic(err)}
}
fn test_activation_uses_recency_then_entity_id() {
 host:=Host{
  items:fn () ![]Item{return [Item{id:3,activation:2,bookmarks_tab:true},Item{id:8,activation:2,bookmarks_tab:true},Item{id:99,activation:99}]}
  activate:fn (id u64,focus bool,local bool) !bool{assert id==8 && focus && local;return true}
 }
 assert activate_bookmarks_tab(&host) or {panic(err)}
}
