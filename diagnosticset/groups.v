// SPDX-License-Identifier: GPL-3.0-or-later
module diagnosticset

import sync.arc

pub struct ServerGroup implements Owned {
pub:
 language_server_id u64
 group DiagnosticGroup[Anchor]
}
struct PendingGroup implements Owned {
 indices []int
 primary_ix int
 primary_start Anchor
 language_server_id u64
}
pub fn (set &DiagnosticSet) groups(language_server_id u64,mut output []ServerGroup,buffer &BufferSnapshot) {
 mut grouped:=map[u64][]int{}
 for index in 0 .. set.data.get().entries.len {
  id:=set.data.get().entries[index].diagnostic.borrow().group_id
  append_group_index(mut grouped,id,index)
 }
 mut pending:=[]PendingGroup{}
 mut order:=[]int{}
 for _,indices in grouped {
  mut ordered:=indices.clone()
  sort_entry_indices(mut ordered,0,ordered.len-1,set.data.get(),buffer)
  mut primary_ix:=-1
  for position,index in ordered {
   if set.data.get().entries[index].diagnostic.borrow().is_primary { primary_ix=position; break }
  }
  if primary_ix>=0 {
   start:=set.data.get().entries[ordered[primary_ix]].range.start
   order << pending.len
   pending << PendingGroup{indices:ordered,primary_ix:primary_ix,primary_start:start,language_server_id:language_server_id}
  }
 }
 sort_pending_indices(mut order,0,order.len-1,&pending,buffer)
 // Sorting the new groups before appending has exactly the source's effect:
 // existing output entries keep their order and only this call's suffix sorts.
 for index in order {
  selected:=pending_at(&pending,index)
  mut entries:=[]DiagnosticEntryRef[Anchor]{}
  for item_index in selected.indices { entries << resolve_entry(&set.data.get().entries[item_index],buffer,anchor_from_anchor) }
  output << ServerGroup{language_server_id:language_server_id,group:DiagnosticGroup[Anchor]{entries:entries,primary_ix:selected.primary_ix}}
 }
}
fn append_group_index(mut grouped map[u64][]int,id u64,index int) {
 mut values:=grouped[id] or { []int{} }
 values << index
 grouped[id]=values
}
fn sort_entry_indices(mut indices []int,first int,last int,data &SetData,buffer &BufferSnapshot) {
 if first>=last { return }
 pivot:=data.entries[indices[first+(last-first)/2]].range.start
 mut left:=first
 mut right:=last
 for left<=right {
  for buffer.compare(&data.entries[indices[left]].range.start,&pivot)<0 { left++ }
  for buffer.compare(&data.entries[indices[right]].range.start,&pivot)>0 { right-- }
  if left<=right { indices[left],indices[right]=indices[right],indices[left]; left++; right-- }
 }
 if first<right { sort_entry_indices(mut indices,first,right,data,buffer) }
 if left<last { sort_entry_indices(mut indices,left,last,data,buffer) }
}
fn pending_order(pending &PendingGroup,anchor Anchor,id u64,buffer &BufferSnapshot) int {
 cmp:=buffer.compare(&pending.primary_start,&anchor)
 if cmp!=0 { return cmp }
 if pending.language_server_id==id { return 0 }
 return if pending.language_server_id<id { -1 } else { 1 }
}
fn sort_pending_indices(mut order []int,first int,last int,pending &[]PendingGroup,buffer &BufferSnapshot) {
 if first>=last { return }
 middle:=order[first+(last-first)/2]
 anchor:=pending[middle].primary_start
 id:=pending[middle].language_server_id
 mut left:=first
 mut right:=last
 for left<=right {
  for pending_order(&(*pending)[order[left]],anchor,id,buffer)<0 { left++ }
  for pending_order(&(*pending)[order[right]],anchor,id,buffer)>0 { right-- }
  if left<=right { order[left],order[right]=order[right],order[left]; left++; right-- }
 }
 if first<right { sort_pending_indices(mut order,first,right,pending,buffer) }
 if left<last { sort_pending_indices(mut order,left,last,pending,buffer) }
}
pub struct GroupIterator[T] implements Owned {
 data arc.Arc[SetData]
 buffer BufferSnapshot
 group_id u64
 convert fn (&Anchor,&BufferSnapshot) T @[required]
mut:
 position int
}
pub fn (set &DiagnosticSet) group[O](group_id u64,buffer &BufferSnapshot,convert fn (&Anchor,&BufferSnapshot) O) GroupIterator[O] {
 return GroupIterator[O]{data:set.data.clone(),buffer:buffer.clone(),group_id:group_id,convert:convert}
}
pub fn (mut iterator GroupIterator[T]) next[T]() ?DiagnosticEntryRef[T] {
 for iterator.position<iterator.data.get().entries.len {
  index:=iterator.position
  iterator.position++
  entry:=&iterator.data.get().entries[index]
  if entry.diagnostic.borrow().group_id==iterator.group_id { return resolve_entry(entry,&iterator.buffer,iterator.convert) }
 }
 return none
}

fn pending_at['a](pending &'a []PendingGroup,index int) &'a PendingGroup { return &(*pending)[index] }
