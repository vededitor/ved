// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/editor/src/bookmarks.rs.
module editorbookmarks

import modules.project.projectbookmarkstore as bookmarks
import sync.arc

pub struct StoreState {
mut:
 value bookmarks.BookmarkStore @[required]
}
pub struct SharedStore {
mut:
 state shared StoreState
}
pub fn share_store(store bookmarks.BookmarkStore) arc.Arc[SharedStore] {
 return arc.new(SharedStore{state:StoreState{value:store}})
}
fn (store &SharedStore) has(buffer &bookmarks.Buffer,anchor bookmarks.Anchor) bool {
 lock store.state {return store.state.value.find_bookmark(buffer,anchor)!=none}
}
fn (store &SharedStore) label(buffer &bookmarks.Buffer,anchor bookmarks.Anchor) ?string {
 lock store.state {
  mark:=store.state.value.find_bookmark(buffer,anchor) or {return none}
  return mark.label.clone()
 }
}
fn (store &SharedStore) toggle(buffer bookmarks.Buffer,anchor bookmarks.Anchor,label string) ! {
 lock store.state {store.state.value.toggle_bookmark(buffer,anchor,label)!}
}
fn (store &SharedStore) edit(buffer &bookmarks.Buffer,anchor bookmarks.Anchor,label string) ! {
 lock store.state {store.state.value.edit_bookmark(buffer,anchor,label)!}
}
fn (store &SharedStore) forget_failed() {lock store.state {store.state.value.forget_failed_paths()}}
fn (store &SharedStore) empty() bool {rlock store.state {return store.state.value.is_empty()}}
fn (store &SharedStore) locations() ![]bookmarks.BookmarkLocations {lock store.state {return store.state.value.all_bookmark_locations()}}
fn (store &SharedStore) in_range(buffer bookmarks.Buffer,range bookmarks.AnchorRange,snapshot &bookmarks.Snapshot) ![]bookmarks.Bookmark {
 lock store.state {return store.state.value.bookmarks_for_buffer(buffer,range,snapshot)}
}
pub struct Anchor {
pub:
 offset u64
 row u32
 column u32
 maximum bool
}
pub struct Range {
pub:
 start Anchor
 end Anchor
}
pub struct OffsetRange {
pub:
 start u64
 end u64
}
pub struct Selection {
pub:
 id u64
 head Anchor
}
pub struct Snapshot implements Owned {
pub:
 selections []Selection
 length u64
 max_row u32
 max_column u32
}
pub struct BookmarkTarget implements Owned,IClone {
pub:
 buffer bookmarks.Buffer @[required]
 anchor Anchor
 buffer_anchor bookmarks.Anchor
}
pub struct BufferRange implements Owned {
pub:
 buffer bookmarks.Buffer @[required]
 range bookmarks.AnchorRange
 snapshot bookmarks.Snapshot
}
pub struct Item {
pub:
 id u64
 activation u64
 bookmarks_tab bool
}
pub enum Direction { next previous }
pub enum Scroll { none center }
pub struct Host {
pub:
 snapshot fn () !Snapshot = missing_snapshot
 anchor_before_row fn (u32) !Anchor = missing_row
 target fn (Anchor) ?BookmarkTarget = missing_target
 display_row fn (u32) !u32 = missing_display_row
 buffer_ranges fn (OffsetRange) ![]BufferRange = missing_ranges
 map_anchor fn (&bookmarks.Buffer,bookmarks.Anchor) ?Anchor = missing_map
 can_resolve fn (Anchor) bool = missing_resolve
 unfold fn (Range,bool,bool) ! = missing_unfold
 select fn (Range,Scroll,bool) ! = missing_select
 items fn () ![]Item = missing_items
 activate fn (u64,bool,bool) !bool = missing_activate
 existing_paths fn () ![]string = missing_paths
 path_key fn (&bookmarks.Buffer) !string = missing_path_key
 set_excerpts fn (string,bookmarks.Buffer,[]bookmarks.PointRange,u32) ! = missing_set_excerpts
 inside_range fn (&bookmarks.Buffer,bookmarks.PointRange) !bookmarks.AnchorRange = missing_inside_range
 remove_excerpts fn (string) ! = missing_remove_excerpts
 open_tab fn (arc.Arc[BookmarksTabState],?Range) ! = missing_open_tab
 subscribe_store fn (&arc.Arc[SharedStore]) !bookmarks.Buffer = missing_store_subscription
 subscribe_multibuffer fn () !bookmarks.Buffer = missing_multibuffer_subscription
 emit_populated fn (&[]Range) ! = missing_emit
 context_lines u32 = 2
}
fn missing_snapshot() !Snapshot {return error('missing editor snapshot adapter')}
fn missing_row(_ u32) !Anchor {return error('missing multibuffer anchor_before adapter')}
fn missing_target(_ Anchor) ?BookmarkTarget {return none}
fn missing_display_row(_ u32) !u32 {return error('missing display-to-buffer point adapter')}
fn missing_ranges(_ OffsetRange) ![]BufferRange {return error('missing multibuffer range mapping adapter')}
fn missing_map(_ &bookmarks.Buffer,_ bookmarks.Anchor) ?Anchor {return none}
fn missing_resolve(_ Anchor) bool {return false}
fn missing_unfold(_ Range,_ bool,_ bool) ! {return error('missing editor unfold adapter')}
fn missing_select(_ Range,_ Scroll,_ bool) ! {return error('missing editor selection adapter')}
fn missing_items() ![]Item {return error('missing workspace items/activation history adapter')}
fn missing_activate(_ u64,_ bool,_ bool) !bool {return error('missing workspace activate_item adapter')}
fn missing_paths() ![]string {return error('missing multibuffer paths adapter')}
fn missing_path_key(_ &bookmarks.Buffer) !string {return error('missing PathKey.for_buffer adapter')}
fn missing_set_excerpts(_ string,_ bookmarks.Buffer,_ []bookmarks.PointRange,_ u32) ! {return error('missing multibuffer set_excerpts_for_path adapter')}
fn missing_inside_range(_ &bookmarks.Buffer,_ bookmarks.PointRange) !bookmarks.AnchorRange {return error('missing BufferSnapshot.anchor_range_inside adapter')}
fn missing_remove_excerpts(_ string) ! {return error('missing multibuffer remove_excerpts adapter')}
fn missing_open_tab(_ arc.Arc[BookmarksTabState],_ ?Range) ! {return error('missing workspace bookmarks editor creation adapter')}
fn missing_store_subscription(_ &arc.Arc[SharedStore]) !bookmarks.Buffer {return error('missing bookmark store subscription adapter')}
fn missing_multibuffer_subscription() !bookmarks.Buffer {return error('missing multibuffer edited subscription adapter')}
fn missing_emit(_ &[]Range) ! {return error('missing BookmarksTabEvent::Populated adapter')}

pub struct EditBlock implements Owned {
pub:
 target BookmarkTarget @[required]
 label string
 placeholder string = 'Enter bookmark label (Optional)'
 editing bool
 store arc.Arc[SharedStore] @[required]
}
pub fn (block EditBlock) commit(label string) ! {
 if block.editing {block.store.get().edit(&block.target.buffer,block.target.buffer_anchor,label)!}
 else {block.store.get().toggle(block.target.buffer.clone(),block.target.buffer_anchor,label)!}
}
pub struct Editor implements Owned {
 host arc.Arc[Host] @[required]
mut:
 stores []arc.Arc[SharedStore]
 tabs []arc.Arc[BookmarksTabState]
 edit_blocks []EditBlock
pub mut:
 project_present bool = true
 show_bookmarks ?bool
 notifications u64
 highlights []Range
}
pub fn new_editor(host arc.Arc[Host],store ?arc.Arc[SharedStore]) Editor {
 mut stores:=[]arc.Arc[SharedStore]{}
 if value:=store {stores<<value.clone()}
 return Editor{host:host,stores:stores}
}
pub fn (editor &Editor) bookmark_exists_for_target(store &arc.Arc[SharedStore],target &BookmarkTarget) bool {return store.get().has(&target.buffer,target.buffer_anchor)}
pub fn (mut editor Editor) set_show_bookmarks(show bool) {editor.show_bookmarks=show;editor.notifications++}
pub fn (mut editor Editor) toggle_bookmark() ! {editor.toggle_bookmark_impl(false)!}
pub fn (mut editor Editor) toggle_bookmark_with_label() ! {editor.toggle_bookmark_impl(true)!}
pub fn (mut editor Editor) toggle_bookmark_impl(with_label bool) ! {
 if editor.stores.len==0||!editor.project_present{return}
 store:=editor.stores[0].clone()
 snapshot:=editor.host.get().snapshot()!
 mut selections:=snapshot.selections.clone()
 selections.sort_with_compare(compare_selection)
 mut present:=[]BookmarkTarget{}
 mut absent:=[]BookmarkTarget{}
 mut previous:=?u32(none)
 for selection in selections {
  if row:=previous {if row==selection.head.row{continue}}
  previous=selection.head.row
  anchor:=editor.host.get().anchor_before_row(selection.head.row)!
  if target:=editor.host.get().target(anchor) {
   if editor.bookmark_exists_for_target(&store,&target){present<<target.clone()}else{absent<<target.clone()}
  }
 }
 if absent.len==0 {
  // All cursors are on existing bookmarks, remove all bookmarks.
  editor.toggle_bookmarks(present,'')!
 }else if with_label{
  // Only add new ones (prompting for a label) and leave existing ones unchanged.
  editor.add_toggle_bookmark_blocks(absent,store)
 }else{
  // Only add new (unnamed) bookmarks and leave existing ones unchanged.
  editor.toggle_bookmarks(absent,'')!
 }
}
pub fn (mut editor Editor) toggle_bookmark_at_row(row u32) ! {
 buffer_row:=editor.host.get().display_row(row)!
 anchor:=editor.host.get().anchor_before_row(buffer_row)!
 editor.toggle_bookmark_at_anchor(anchor)!
}
pub fn (mut editor Editor) toggle_bookmark_at_anchor(anchor Anchor) ! {
 if target:=editor.host.get().target(anchor) {
  if editor.stores.len>0 {editor.stores[0].get().toggle(target.buffer.clone(),target.buffer_anchor,'')!}
 }
}
fn newest(snapshot &Snapshot) ?Selection {
 if snapshot.selections.len==0{return none}
 mut selected:=snapshot.selections[0]
 for selection in snapshot.selections {if selection.id>selected.id{selected=selection}}
 return selected
}
pub fn (mut editor Editor) edit_bookmark() ! {
 snapshot:=editor.host.get().snapshot()!
 selection:=newest(&snapshot) or {return}
 anchor:=editor.host.get().anchor_before_row(selection.head.row)!
 editor.edit_bookmark_at_anchor(anchor)
}
pub fn (mut editor Editor) edit_bookmark_at_anchor(anchor Anchor) {
 if editor.stores.len==0||!editor.project_present{return}
 store:=editor.stores[0].clone()
 target:=editor.host.get().target(anchor) or {return}
 label:=store.get().label(&target.buffer,target.buffer_anchor) or {return}
 editor.add_edit_bookmark_block(target.clone(),&label,store)
}
pub fn (mut editor Editor) add_edit_bookmark_block(target BookmarkTarget,label &string,store arc.Arc[SharedStore]) {
 editor.edit_blocks<<EditBlock{target:target,label:label.clone(),store:store,editing:true}
}
pub fn (mut editor Editor) add_toggle_bookmark_blocks(targets []BookmarkTarget,store arc.Arc[SharedStore]) {
 for target in targets {editor.edit_blocks<<EditBlock{target:target.clone(),store:store.clone()}}
}
pub fn (mut editor Editor) take_edit_blocks() []EditBlock {
 mut out:=[]EditBlock{}
 for editor.edit_blocks.len>0{out<<editor.edit_blocks.pop_left()}
 return out
}
pub fn (mut editor Editor) toggle_bookmarks(targets []BookmarkTarget,label string) ! {
 if editor.stores.len==0{return}
 for target in targets {editor.stores[0].get().toggle(target.buffer.clone(),target.buffer_anchor,label.clone())!}
}
pub fn (mut editor Editor) go_to_next_bookmark() ! {editor.go_to_bookmark_impl(.next)!}
pub fn (mut editor Editor) go_to_previous_bookmark() ! {editor.go_to_bookmark_impl(.previous)!}
pub fn (mut editor Editor) go_to_bookmark_impl(direction Direction) ! {
 if !editor.project_present||editor.stores.len==0{return}
 snapshot:=editor.host.get().snapshot()!
 selection:=newest(&snapshot) or {return}
 mut anchors:=editor.bookmarks_in_range(OffsetRange{end:snapshot.length})!
 anchors.sort(a.offset<b.offset)
 if anchors.len==0{return}
 mut selected:=if direction==.next {anchors[0]}else{anchors.last()}
 if direction==.next{
  for anchor in anchors{if anchor.offset>selection.head.offset{selected=anchor;break}}
 }else{
  for i:=anchors.len-1;i>=0;i--{if anchors[i].offset<selection.head.offset{selected=anchors[i];break}}
 }
 range:=Range{start:selected,end:selected}
 editor.host.get().unfold(range,true,false)!
 editor.host.get().select(range,.center,false)!
}
pub fn activate_bookmarks_tab(host &Host) !bool {
 items:=host.items()!
 mut best:=?Item(none)
 for item in items {
  if !item.bookmarks_tab{continue}
  if current:=best {if item.activation<current.activation || (item.activation==current.activation && item.id<current.id){continue}}
  best=item
 }
 if item:=best{return host.activate(item.id,true,true)}
 return false
}
pub fn view_bookmarks(store &arc.Arc[SharedStore],host arc.Arc[Host]) ! {
 store.get().forget_failed()
 if activate_bookmarks_tab(host.get())!{return}
 if store.get().empty(){return}
 locations:=store.get().locations()!
 if locations.len==0{return}
 if activate_bookmarks_tab(host.get())!{return}
 tab:=new_tab(store.clone(),host.clone(),locations)!
 ranges:=tab.get().populated_ranges()
 first:=if ranges.len>0 {?Range(ranges[0])}else{?Range(none)}
 host.get().open_tab(tab,first)!
}
pub fn (mut editor Editor) set_bookmarks_tab_state(state arc.Arc[BookmarksTabState]) ! {
 ranges:=state.get().populated_ranges()
 editor.tabs=[state]
 editor.on_bookmarks_populated(&ranges)!
}
pub fn (mut editor Editor) on_bookmarks_populated(ranges &[]Range) ! {
 editor.highlights.clear()
 snapshot:=editor.host.get().snapshot()!
 for range in ranges {
  if !editor.host.get().can_resolve(range.start){continue}
  row:=range.start.row
  start:=editor.host.get().anchor_before_row(row)!
  end:=if row>=snapshot.max_row{
   if snapshot.max_column==0{Anchor{maximum:true}}else{Anchor{row:snapshot.max_row,column:snapshot.max_column,offset:snapshot.length}}
  }else{editor.host.get().anchor_before_row(row+1)!}
  editor.highlights<<Range{start:start,end:end}
 }
 editor.notifications++
}
pub fn (editor &Editor) bookmarks_in_range(range OffsetRange) ![]Anchor {
 if !editor.project_present||editor.stores.len==0{return []Anchor{}}
 mappings:=editor.host.get().buffer_ranges(range)!
 mut result:=[]Anchor{}
 for mapping in mappings {
  marks:=editor.stores[0].get().in_range(mapping.buffer.clone(),mapping.range,&mapping.snapshot)!
  for mark in marks{if anchor:=editor.host.get().map_anchor(&mapping.buffer,mark.anchor){result<<anchor}}
 }
 return result
}
pub struct TabData {
mut:
 ranges []Range
 refresh_tokens u64
 emit_scheduled bool
}
pub struct BookmarksTabState {
 store arc.Arc[SharedStore] @[required]
 host arc.Arc[Host] @[required]
 subscriptions []bookmarks.Buffer
mut:
 data shared TabData
}
pub fn new_tab(store arc.Arc[SharedStore],host arc.Arc[Host],locations []bookmarks.BookmarkLocations) !arc.Arc[BookmarksTabState] {
 store_subscription:=host.get().subscribe_store(&store)!
 multibuffer_subscription:=host.get().subscribe_multibuffer()!
 ranges:=set_bookmark_excerpts(locations,host.get().context_lines,host.get())!
 return arc.new(BookmarksTabState{store:store,host:host,subscriptions:[store_subscription,multibuffer_subscription],data:TabData{ranges:ranges}})
}
pub fn (tab &BookmarksTabState) populated_ranges() []Range {rlock tab.data{return tab.data.ranges.clone()}}
pub fn (tab &BookmarksTabState) schedule_refresh() {lock tab.data{tab.data.refresh_tokens++}}
pub fn (tab &BookmarksTabState) on_store_event(event bookmarks.Event) {if event==.bookmarks_changed{tab.schedule_refresh()}}
pub fn (tab &BookmarksTabState) schedule_populated_emit() bool {
 lock tab.data{if tab.data.emit_scheduled{return false};tab.data.emit_scheduled=true;return true}
}
pub fn (tab &BookmarksTabState) process_refresh() !bool {
 lock tab.data{if tab.data.refresh_tokens==0{return false};tab.data.refresh_tokens=0}
 locations:=tab.store.get().locations()!
 ranges:=set_bookmark_excerpts(locations,tab.host.get().context_lines,tab.host.get())!
 lock tab.data{tab.data.ranges=ranges}
 tab.schedule_populated_emit()
 return true
}
pub struct DeferredEmit implements Owned {
 tab arc.Weak[BookmarksTabState] @[required]
}
pub fn defer_populated(tab &arc.Arc[BookmarksTabState]) ?DeferredEmit {
 if !tab.get().schedule_populated_emit(){return none}
 return DeferredEmit{tab:tab.downgrade()}
}
pub fn (job DeferredEmit) run() ! {
 if owner:=job.tab.upgrade(){
  tab:=owner.get()
  mut ranges:=[]Range{}
  lock tab.data{if !tab.data.emit_scheduled{return};tab.data.emit_scheduled=false;ranges=tab.data.ranges.clone()}
  tab.host.get().emit_populated(&ranges)!
 }
}
pub fn set_bookmark_excerpts(locations []bookmarks.BookmarkLocations,context_lines u32,host &Host) ![]Range {
 mut stale:=map[string]bool{}
 for path in host.existing_paths()!{stale[path.clone()]=true}
 mut result:=[]Range{}
 for location in locations {
  mut ranges:=location.ranges.clone()
  ranges.sort_with_compare(compare_range)
  key:=host.path_key(&location.buffer)!
  stale.delete(key)
  host.set_excerpts(key.clone(),location.buffer.clone(),ranges.clone(),context_lines)!
  for range in ranges {
   text:=host.inside_range(&location.buffer,range)!
   start:=host.map_anchor(&location.buffer,text.start) or {continue}
   end:=host.map_anchor(&location.buffer,text.end) or {continue}
   result<<Range{start:start,end:end}
  }
 }
 for path in stale.keys(){host.remove_excerpts(path.clone())!}
 mut resolved:=[]Range{}
 for range in result {if host.can_resolve(range.start)&&host.can_resolve(range.end){resolved<<range}}
 resolved.sort(a.start.offset<b.start.offset)
 return resolved
}

fn compare_selection(a &Selection,b &Selection) int {
 if a.head.row!=b.head.row{return if a.head.row<b.head.row{-1}else{1}}
 if a.head.column!=b.head.column{return if a.head.column<b.head.column{-1}else{1}}
 return 0
}
fn compare_range(a &bookmarks.PointRange,b &bookmarks.PointRange) int {
 if a.start.row!=b.start.row{return if a.start.row<b.start.row{-1}else{1}}
 if a.start.column!=b.start.column{return if a.start.column<b.start.column{-1}else{1}}
 if a.end.row!=b.end.row{return if a.end.row>b.end.row{-1}else{1}}
 if a.end.column!=b.end.column{return if a.end.column>b.end.column{-1}else{1}}
 return 0
}
pub fn refresh(tab &arc.Arc[BookmarksTabState]) ![]DeferredEmit {
 if !tab.get().process_refresh()!{return []DeferredEmit{}}
 return [DeferredEmit{tab:tab.downgrade()}]
}
