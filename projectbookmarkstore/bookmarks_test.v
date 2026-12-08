// vtest vflags: -ownership
module projectbookmarkstore

import sync.arc

fn release_native(_ u64) {}
fn fixture_path(buffer &Buffer) ?string {
 return match buffer.id(){1,9 {'/project/a'} 2 {'/project/b'} 10 {'/project/deleted'} else {none}}
}
fn fixture_snapshot(_ &Buffer) !Snapshot {
 return Snapshot{lines:['  first  ','second','\u00a0third\u3000','last'],anchor_points:{u64(77):Point{row:1,column:4}}}
}
fn fixture_anchor(_ &Buffer,p Point) !Anchor {return Anchor{row:p.row,column:p.column}}
fn fixture_state(buffer &Buffer) !FileState {return FileState{present:true,deleted:buffer.id()==10,exists:buffer.id()!=10}}
fn fixture_subscribe(buffer &Buffer) !Buffer {return new_buffer(buffer.id()+100,release_native)}
fn fixture_worktree_subscription() !Buffer {return new_buffer(500,release_native)}
fn fixture_worktree(path &string) !ProjectPath {return ProjectPath{worktree_id:1,path:path.clone()}}
fn fixture_open(path ProjectPath) !Buffer {
 return match path.path {'/project/a' {new_buffer(1,release_native)} '/project/b' {new_buffer(2,release_native)} else {return error('file unavailable')}}
}
fn fixture_host() arc.Arc[Host] {return arc.new(Host{absolute_path:fixture_path,snapshot:fixture_snapshot,anchor_after:fixture_anchor,file_state:fixture_state,subscribe_buffer:fixture_subscribe,subscribe_worktree:fixture_worktree_subscription,find_worktree:fixture_worktree,open_buffer:fixture_open})}
fn test_unloaded_resolution_toggle_edit_range_and_aliases() {
 mut store:=new_store(fixture_host()) or {panic(err)}
 store.load_serialized_bookmarks([SerializedPath{path:'/project/a',rows:[SerializedBookmark{row:2},SerializedBookmark{row:8,label:'bad'}]}])
 buffer:=new_buffer(1,release_native)
 path:='/project/a'
 store.resolve_anchors_if_needed(&path,&buffer) or {panic(err)}
 assert store.events.len==2
 snapshot:=fixture_snapshot(&buffer) or {panic(err)}
 marks:=store.bookmarks_for_buffer(buffer.clone(),AnchorRange{start:Anchor{},end:Anchor{row:3}},&snapshot) or {panic(err)}
 assert marks.len==1 && marks[0].anchor.row==2
 store.edit_bookmark(&buffer,Anchor{row:2},'name') or {panic(err)}
 assert store.events.last()==.label_changed
 {
  mark:=store.find_bookmark(&buffer,Anchor{row:2}) or {panic('missing')}
  assert mark.label=='name'
 }
 // Another entity for an overlapping worktree must not modify this entry.
 store.toggle_bookmark(new_buffer(9,release_native),Anchor{row:2},'other') or {panic(err)}
 assert !store.is_empty()
 store.toggle_bookmark(buffer.clone(),Anchor{row:2},'') or {panic(err)}
 assert store.is_empty()
}
fn test_sorted_serialization_dedup_and_unicode_default_label() {
 mut store:=new_store(fixture_host()) or {panic(err)}
 store.load_serialized_bookmarks([SerializedPath{path:'/project/b',rows:[SerializedBookmark{row:3},SerializedBookmark{row:1,label:'one'},SerializedBookmark{row:1,label:'duplicate'}]},SerializedPath{path:'/project/a',rows:[SerializedBookmark{row:2}]}])
 serialized:=store.all_serialized_bookmarks() or {panic(err)}
 assert serialized[0].path=='/project/a'
 assert serialized[1].rows.len==2 && serialized[1].rows[0].row==1
 all:=store.all_bookmarks() or {panic(err)}
 assert all[0].label=='third'
 assert all[0].path.get().text=='/project/a'
 locations:=store.all_bookmark_locations() or {panic(err)}
 assert locations.len==2 && locations[0].ranges[0].start.row==2
}
fn test_failed_paths_retry_only_on_relevant_changes() {
 mut store:=new_store(fixture_host()) or {panic(err)}
 store.load_serialized_bookmarks([SerializedPath{path:'/project/missing',rows:[SerializedBookmark{row:0}]}])
 store.resolve_all() or {panic(err)}
 assert store.failed_paths()==['/project/missing']
 before:=store.events.len
 store.handle_worktree_store_event(&WorktreeEvent{kind:.updated_entries,absolute_path:'/project',changes:[ChangedPath{relative:'missing',change:.removed}]})
 assert store.events.len==before
 store.handle_worktree_store_event(&WorktreeEvent{kind:.updated_entries,absolute_path:'/project',changes:[ChangedPath{relative:'missing',change:.added}]})
 assert store.failed_paths().len==0
 store.resolve_all() or {panic(err)}
 store.handle_worktree_store_event(&WorktreeEvent{kind:.added,absolute_path:'/project'})
 assert store.failed_paths().len==0
 store.clear_bookmarks()
 assert store.is_empty()
}
fn test_column_range_and_native_owner_release() {
 mut store:=new_store(fixture_host()) or {panic(err)}
 b:=new_buffer(1,release_native)
 store.toggle_bookmark(b.clone(),Anchor{id:77,row:0},'moving') or {panic(err)}
 snapshot:=fixture_snapshot(&b) or {panic(err)}
 excluded:=store.bookmarks_for_buffer(b.clone(),AnchorRange{start:Anchor{row:1,column:5},end:Anchor{row:2}},&snapshot) or {panic(err)}
 assert excluded.len==0
 counter:=arc.new_atomic(0)
 {
  captured:=counter.clone()
  first:=new_buffer(7,fn [captured] (_ u64) {captured.add(1)})
  second:=first.clone()
  assert second.id()==7
  assert first.owner.strong_count()==2
 }
 assert counter.load()==1
}
