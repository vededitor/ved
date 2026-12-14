// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/project/src/bookmark_store.rs.
module projectbookmarkstore

import sync.arc

pub enum Event { bookmarks_changed label_changed }
pub struct Anchor {
pub:
 id u64
 row u32
 column u32
}
pub struct Point {
pub:
 row u32
 column u32
}
pub struct PointRange {
pub:
 start Point
 end Point
}
pub struct AnchorRange {
pub:
 start Anchor
 end Anchor
}
pub struct Bookmark implements IClone {
pub:
 anchor Anchor
pub mut:
 label string
}
pub struct SerializedBookmark implements IClone {
pub:
 row u32
 label string
}
pub struct NativeResource implements Drop {
pub:
 id u64
 release fn (u64) @[required]
}
@[markused]
fn (mut resource NativeResource) drop() { resource.release(resource.id) }
pub struct Buffer implements Owned,IClone,Drop {
mut:
 owner arc.Arc[NativeResource] @[required]
}
pub fn new_buffer(id u64,release fn (u64)) Buffer { return Buffer{owner:arc.new(NativeResource{id:id,release:release})} }
pub fn (buffer &Buffer) id() u64 { return buffer.owner.get().id }
pub fn (buffer &Buffer) clone() Buffer { return Buffer{owner:buffer.owner.clone()} }
@[markused]
pub fn (mut buffer Buffer) drop() { buffer.owner.drop() }
pub struct PathValue {
pub:
 text string
}
pub struct ProjectBookmark implements Owned {
pub:
 path arc.Arc[PathValue] @[required]
 label string
 buffer Buffer @[required]
 anchor Anchor
}
pub struct Snapshot implements Owned,IClone {
pub:
 lines []string
 anchor_rows map[u64]u32
 anchor_points map[u64]Point
 invalid_anchors map[u64]bool
}
pub fn (snapshot &Snapshot) row(anchor Anchor) u32 {
 if anchor.id!=0 && anchor.id in snapshot.anchor_points {return snapshot.anchor_points[anchor.id].row}
 if anchor.id!=0 && anchor.id in snapshot.anchor_rows {return snapshot.anchor_rows[anchor.id]}
 return anchor.row
}
pub fn (snapshot &Snapshot) can_resolve(anchor Anchor) bool {
 return !snapshot.invalid_anchors[anchor.id] && snapshot.row(anchor) <= snapshot.max_row()
}
pub fn (snapshot &Snapshot) max_row() u32 { return if snapshot.lines.len==0 {u32(0)} else {u32(snapshot.lines.len-1)} }
pub fn (snapshot &Snapshot) text(row u32) string {
 if row>=u32(snapshot.lines.len) {return ''}
 return snapshot.lines[row].clone()
}
pub struct ProjectPath implements IClone {
pub:
 worktree_id u64
 path string
}
// Native subscriptions and buffer/store entities are owned handles. Every supplied
// release function is run once, after the final clone of its handle is destroyed.
pub enum LogLevel { debug warning error }
pub struct Host {
pub:
 log fn (LogLevel,&string) = missing_log
 absolute_path fn (&Buffer) ?string = missing_path
 snapshot fn (&Buffer) !Snapshot = missing_snapshot
 anchor_after fn (&Buffer,Point) !Anchor = missing_anchor
 file_state fn (&Buffer) !FileState = missing_file_state
 subscribe_buffer fn (&Buffer) !Buffer = missing_subscription
 subscribe_worktree fn () !Buffer = missing_worktree_subscription
 find_worktree fn (&string) !ProjectPath = missing_worktree
 open_buffer fn (ProjectPath) !Buffer = missing_open
}
pub struct FileState {
pub:
 present bool
 deleted bool
 exists bool
}
fn missing_log(_ LogLevel,_ &string) {}
fn missing_path(_ &Buffer) ?string {return none}
fn missing_snapshot(_ &Buffer) !Snapshot {return error('missing language.Buffer snapshot adapter')}
fn missing_anchor(_ &Buffer,_ Point) !Anchor {return error('missing BufferSnapshot.anchor_after adapter')}
fn missing_file_state(_ &Buffer) !FileState {return error('missing Buffer file/disk-state adapter')}
fn missing_subscription(_ &Buffer) !Buffer {return error('missing Buffer file-change subscription adapter')}
fn missing_worktree_subscription() !Buffer {return error('missing WorktreeStore subscription adapter')}
fn missing_worktree(_ &string) !ProjectPath {return error('missing WorktreeStore.find_or_create_worktree adapter')}
fn missing_open(_ ProjectPath) !Buffer {return error('missing BufferStore.open_buffer adapter')}

pub struct BufferBookmarks implements Owned,Drop {
mut:
 handles []Buffer
 marks []Bookmark
 subscriptions []Buffer
}
pub fn new_buffer_bookmarks(buffer Buffer, host &Host) !BufferBookmarks {
 subscription:=host.subscribe_buffer(&buffer)!
 return BufferBookmarks{handles:[buffer],subscriptions:[subscription]}
}
pub fn (bookmarks &'a BufferBookmarks) buffer['a]() &'a Buffer {return &bookmarks.handles[0]}
pub fn (bookmarks &'a BufferBookmarks) bookmarks['a]() &'a []Bookmark {return &bookmarks.marks}
pub struct BookmarkEntry implements Owned {
mut:
 is_loaded bool
 data BufferBookmarks
 rows []SerializedBookmark
}
pub fn (entry &BookmarkEntry) is_empty() bool {return if entry.is_loaded {entry.data.marks.len==0} else {entry.rows.len==0}}
pub fn (entry &'a BookmarkEntry) loaded['a]() ?&'a BufferBookmarks {
 if entry.is_loaded {return &entry.data}
 return none
}
struct Entry implements Owned {
 key string
 path arc.Arc[PathValue] @[required]
mut:
 value BookmarkEntry
}
pub struct BookmarkStore implements Owned {
 host arc.Arc[Host] @[required]
 subscription Buffer @[required]
mut:
 entries []Entry
 failed map[string]bool
pub mut:
 events []Event
 notifications u64
}
pub fn new_store(host arc.Arc[Host]) !BookmarkStore {
 subscription:=host.get().subscribe_worktree()!
 return BookmarkStore{host:host,subscription:subscription}
}
fn (store &BookmarkStore) index(path &string) int {
 for i,entry in store.entries {if entry.key==*path {return i}}
 return -1
}
fn (mut store BookmarkStore) insert(path string,value BookmarkEntry) {
 store.entries << Entry{key:path.clone(),path:arc.new(PathValue{text:path}),value:value}
}
pub fn (mut store BookmarkStore) emit_bookmarks_changed() {store.events<<Event.bookmarks_changed;store.notifications++}
pub fn (mut store BookmarkStore) forget_failed_paths() {
 if store.failed.len==0{return}
 store.failed.clear()
 store.emit_bookmarks_changed()
}
pub fn (store &BookmarkStore) is_empty() bool {
 for entry in store.entries {if !entry.value.is_empty(){return false}}
 return true
}
pub fn (store &BookmarkStore) failed_paths() []string {return store.failed.keys()}
pub enum WorktreeEventKind { added updated_entries other }
pub enum PathChange { removed added updated }
pub struct ChangedPath implements IClone {
pub:
 relative string
 change PathChange
}
pub struct WorktreeEvent implements Owned {
pub:
 kind WorktreeEventKind
 absolute_path ?string
 changes []ChangedPath
}
fn path_under(path &string,root &string) bool {
 return *path==*root || path.starts_with(if root.ends_with('/') {root.clone()} else {*root+'/'} )
}
pub fn (mut store BookmarkStore) handle_worktree_store_event(event &WorktreeEvent) {
 if store.failed.len==0 || event.kind==.other {return}
 root:=event.absolute_path or {return}
 mut changed:=false
 for path in store.failed.keys() {
  if !path_under(&path,&root){continue}
  if event.kind==.added {store.failed.delete(path);changed=true;continue}
  relative:=path[root.len..].trim_left('/')
  for entry in event.changes {
   if entry.change!=.removed && entry.relative==relative {store.failed.delete(path);changed=true;break}
  }
 }
 if changed {store.emit_bookmarks_changed()}
}
pub struct SerializedPath implements Owned,IClone {
pub:
 path string
 rows []SerializedBookmark
}
pub fn (mut store BookmarkStore) load_serialized_bookmarks(paths []SerializedPath) {
 store.entries.clear();store.failed.clear()
 for entry in paths {
  if entry.rows.len==0 {continue}
  message:='Stored ${entry.rows.len} unloaded bookmark(s) at ${entry.path}'
  store.host.get().log(.debug,&message)
  store.insert(entry.path.clone(),BookmarkEntry{rows:entry.rows.clone()})
 }
 store.emit_bookmarks_changed()
}
pub fn (store &BookmarkStore) abs_path_from_buffer(buffer &Buffer) ?string {return store.host.get().absolute_path(buffer)}
pub fn (mut store BookmarkStore) resolve_anchors_if_needed(path &string,buffer &Buffer) ! {
 index:=store.index(path)
 if index<0 || store.entries[index].value.is_loaded {return}
 snapshot:=store.host.get().snapshot(buffer)!
 old_count:=store.entries[index].value.rows.len
 mut marks:=[]Bookmark{}
 for row in store.entries[index].value.rows {
  if row.row>snapshot.max_row(){
   message:='Skipping out-of-range bookmark: ${path} row ${row.row} (file has ${snapshot.max_row()} rows)'
   store.host.get().log(.warning,&message)
   continue
  }
  marks<<Bookmark{anchor:store.host.get().anchor_after(buffer,Point{row:row.row})!,label:row.label.clone()}
 }
 was_failed:=store.failed[*path]
 store.failed.delete(*path)
 count:=marks.len
 if count==0 {store.entries.delete(index)} else {
  mut data:=new_buffer_bookmarks(buffer.clone(),store.host.get())!
  data.marks=marks
  store.entries[index].value=BookmarkEntry{is_loaded:true,data:data}
 }
 if was_failed || count<old_count {store.emit_bookmarks_changed()}
}
pub fn (mut store BookmarkStore) toggle_bookmark(buffer Buffer,anchor Anchor,label string) ! {
 path:=store.abs_path_from_buffer(&buffer) or {return}
 store.resolve_anchors_if_needed(&path,&buffer)!
 mut index:=store.index(&path)
 if index<0 {
  store.insert(path.clone(),BookmarkEntry{is_loaded:true,data:new_buffer_bookmarks(buffer.clone(),store.host.get())!})
  index=store.index(&path)
 }
 // Overlapping worktrees can open the same path in different buffers.
 if store.entries[index].value.data.buffer().id()!=buffer.id(){return}
 snapshot:=store.host.get().snapshot(&buffer)!
 mut found:=-1
 for n,bookmark in store.entries[index].value.data.marks {
  if snapshot.row(bookmark.anchor)==snapshot.row(anchor){found=n;break}
 }
 if found>=0 {
  store.entries[index].value.data.marks.delete(found)
  if store.entries[index].value.data.marks.len==0 {store.entries.delete(index)}
 }else{store.entries[index].value.data.marks<<Bookmark{anchor:anchor,label:label}}
 store.emit_bookmarks_changed()
}
pub fn (mut store BookmarkStore) find_bookmark(buffer &Buffer,anchor Anchor) ?&Bookmark {
 path:=store.abs_path_from_buffer(buffer) or {return none}
 store.resolve_anchors_if_needed(&path,buffer) or {return none}
 index:=store.index(&path)
 if index<0 || !store.entries[index].value.is_loaded || store.entries[index].value.data.buffer().id()!=buffer.id(){return none}
 snapshot:=store.host.get().snapshot(buffer) or {return none}
 for n,bookmark in store.entries[index].value.data.marks {
  if snapshot.row(bookmark.anchor)==snapshot.row(anchor){return &store.entries[index].value.data.marks[n]}
 }
 return none
}
pub fn (mut store BookmarkStore) edit_bookmark(buffer &Buffer,anchor Anchor,label string) ! {
 path:=store.abs_path_from_buffer(buffer) or {return}
 store.resolve_anchors_if_needed(&path,buffer)!
 index:=store.index(&path)
 if index<0 || !store.entries[index].value.is_loaded || store.entries[index].value.data.buffer().id()!=buffer.id(){return}
 snapshot:=store.host.get().snapshot(buffer)!
 row:=snapshot.row(anchor)
 for n,bookmark in store.entries[index].value.data.marks {
  if snapshot.row(bookmark.anchor)==row {
   store.entries[index].value.data.marks[n].label=label
   store.events<<Event.label_changed;store.notifications++;return
  }
 }
}
pub fn (mut store BookmarkStore) bookmarks_for_buffer(buffer Buffer,range AnchorRange,snapshot &Snapshot) ![]Bookmark {
 path:=store.abs_path_from_buffer(&buffer) or {return []Bookmark{}}
 store.resolve_anchors_if_needed(&path,&buffer)!
 index:=store.index(&path)
 if index<0 || !store.entries[index].value.is_loaded || store.entries[index].value.data.buffer().id()!=buffer.id(){return []Bookmark{}}
 mut result:=[]Bookmark{}
 for bookmark in store.entries[index].value.data.marks {
  if !snapshot.can_resolve(bookmark.anchor){continue}
  point:=snapshot.point(bookmark.anchor)
  if point_less(point,snapshot.point(range.start))||point_less(snapshot.point(range.end),point){continue}
  result<<bookmark.clone()
 }
 return result
}
pub fn (mut store BookmarkStore) handle_file_changed(buffer Buffer) ! {
 state:=store.host.get().file_state(&buffer)!
 if !state.present||state.deleted {
  for i:=store.entries.len-1;i>=0;i-- {
   if store.entries[i].value.is_loaded && store.entries[i].value.data.buffer().id()==buffer.id(){store.entries.delete(i)}
  }
  store.emit_bookmarks_changed();return
 }
 if new_path:=store.abs_path_from_buffer(&buffer) {
  if store.index(&new_path)>=0{return}
  for i,entry in store.entries {
   if entry.value.is_loaded && entry.value.data.buffer().id()==buffer.id() {
    // Remove transfers this exact entry and subscription, preserving the native buffer owner.
    moved:=store.entries[i].value.clone()
    store.entries.delete(i)
    store.insert(new_path,moved)
    store.emit_bookmarks_changed();return
   }
  }
 }
}
pub fn (mut store BookmarkStore) all_bookmarks() ![]ProjectBookmark {
 store.resolve_all()!
 mut result:=[]ProjectBookmark{}
 for entry_index in store.ordered_indices() {
  entry:=&store.entries[entry_index]
  if !entry.value.is_loaded{continue}
  data:=&entry.value.data
  snapshot:=store.host.get().snapshot(data.buffer())!
  for mark in data.marks {
   label:=if mark.label.len==0 {trim_unicode(snapshot.text(snapshot.row(mark.anchor)))} else {mark.label.clone()}
   result<<ProjectBookmark{path:entry.path.clone(),label:label,buffer:data.buffer().clone(),anchor:mark.anchor}
  }
 }
 return result
}
pub fn (store &BookmarkStore) all_serialized_bookmarks() ![]SerializedPath {
 mut result:=[]SerializedPath{}
 for entry_index in store.ordered_indices() {
  entry:=&store.entries[entry_index]
  mut rows:=[]SerializedBookmark{}
  if !entry.value.is_loaded {rows=entry.value.rows.clone()} else {
   data:=&entry.value.data
   snapshot:=store.host.get().snapshot(data.buffer())!
   for mark in data.marks {
    if snapshot.can_resolve(mark.anchor){rows<<SerializedBookmark{row:snapshot.row(mark.anchor),label:mark.label.clone()}}
   }
  }
  rows.sort(a.row<b.row)
  mut unique:=[]SerializedBookmark{}
  mut previous:=?u32(none)
  for row in rows {
   if p:=previous {if p==row.row{continue}}
   previous=row.row;unique<<row.clone()
  }
  if unique.len>0 {result<<SerializedPath{path:entry.key.clone(),rows:unique}}
 }
 return result
}
pub struct BookmarkLocations implements Owned {
pub:
 buffer Buffer @[required]
pub mut:
 ranges []PointRange
}
pub fn (mut store BookmarkStore) all_bookmark_locations() ![]BookmarkLocations {
 store.resolve_all()!
 mut result:=[]BookmarkLocations{}
 for entry_index in store.ordered_indices() {
  entry:=&store.entries[entry_index]
  if !entry.value.is_loaded||entry.value.data.marks.len==0{continue}
  data:=&entry.value.data
  snapshot:=store.host.get().snapshot(data.buffer())!
  mut ranges:=[]PointRange{}
  for mark in data.marks {row:=snapshot.row(mark.anchor);ranges<<PointRange{start:Point{row:row},end:Point{row:row}}}
  mut existing:=-1
  for i,location in result {if location.buffer.id()==data.buffer().id(){existing=i;break}}
  if existing>=0 {result[existing].ranges<<ranges} else {result<<BookmarkLocations{buffer:data.buffer().clone(),ranges:ranges}}
 }
 return result
}
// Source FuturesUnordered opens may be driven by a caller's executor. This owned
// job retains the native host while opening and transfers its result back once.
pub struct OpenPathJob implements Owned {
 host arc.Arc[Host] @[required]
 path string
}
pub fn (job OpenPathJob) run() !Buffer {return open_path(&job.path,job.host.get())}
pub fn (mut store BookmarkStore) resolve_all() ! {
 mut paths:=[]string{}
 for entry in store.entries {if !entry.value.is_loaded && !store.failed[entry.key]{paths<<entry.key.clone()}}
 if paths.len==0{return}
 // Create every task before consuming results, matching the source's batch.
 mut jobs:=[]OpenPathJob{}
 for path in paths {jobs<<OpenPathJob{host:store.host.clone(),path:path.clone()}}
 for job in jobs {
  path:=job.path.clone()
  buffer:=job.run() or {
   message:='Could not open buffer for bookmarked path ${path}: ${err}'
   store.host.get().log(.warning,&message)
   if store.index(&path)>=0{store.failed[path.clone()]=true};continue
  }
  store.resolve_anchors_if_needed(&path,&buffer)!
 }
 store.notifications++
}
pub fn (mut store BookmarkStore) clear_bookmarks() {store.entries.clear();store.failed.clear();store.emit_bookmarks_changed()}
pub fn open_path(path &string,host &Host) !Buffer {
 project_path:=host.find_worktree(path)!
 buffer:=host.open_buffer(project_path)!
 state:=host.file_state(&buffer)!
 if !state.present||!state.exists{return error('bookmarked file ${path} does not exist on disk')}
 return buffer
}

fn (data &BufferBookmarks) clone() BufferBookmarks {
 mut handles:=[]Buffer{}
 mut subscriptions:=[]Buffer{}
 for handle in data.handles {handles<<handle.clone()}
 for subscription in data.subscriptions {subscriptions<<subscription.clone()}
 return BufferBookmarks{handles:handles,marks:data.marks.clone(),subscriptions:subscriptions}
}
fn (entry &BookmarkEntry) clone() BookmarkEntry {
 return BookmarkEntry{is_loaded:entry.is_loaded,data:entry.data.clone(),rows:entry.rows.clone()}
}
fn (store &BookmarkStore) ordered_indices() []int {
 mut indices:=[]int{}
 for i,entry in store.entries {
  mut at:=indices.len
  for n,index in indices {if entry.key<store.entries[index].key{at=n;break}}
  indices.insert(at,i)
 }
 return indices
}
pub fn (snapshot &Snapshot) point(anchor Anchor) Point {
 if anchor.id!=0 && anchor.id in snapshot.anchor_points{return snapshot.anchor_points[anchor.id]}
 return Point{row:snapshot.row(anchor),column:anchor.column}
}
fn point_less(a Point,b Point) bool {return a.row<b.row || (a.row==b.row && a.column<b.column)}
fn unicode_space(ch rune) bool {
 return ch in [`\t`,`\n`,`\v`,`\f`,`\r`,` `,rune(0x85),rune(0xa0),rune(0x1680),rune(0x2028),rune(0x2029),rune(0x202f),rune(0x205f),rune(0x3000)] || (ch>=0x2000 && ch<=0x200a)
}
fn trim_unicode(text string) string {
 runes:=text.runes()
 mut first:=0
 mut last:=runes.len
 for first<last && unicode_space(runes[first]){first++}
 for last>first && unicode_space(runes[last-1]){last--}
 return runes[first..last].string()
}

@[markused]
pub fn (mut data BufferBookmarks) drop() {
 data.handles=[]Buffer{}
 data.marks=[]Bookmark{}
 data.subscriptions=[]Buffer{}
}
