// SPDX-License-Identifier: GPL-3.0-or-later
module diagnosticset

import modules.language.languagediagnostic
import sync.arc

pub struct Summary implements Copy {
pub mut:
 start Anchor
 end Anchor
 min_start Anchor
 max_end Anchor
 count int
}
pub fn entry_summary(entry &DiagnosticEntry[Anchor]) Summary {
 return Summary{start:entry.range.start,end:entry.range.end,min_start:entry.range.start,max_end:entry.range.end,count:1}
}
pub fn zero_summary(buffer &BufferSnapshot) Summary {
 return Summary{start:buffer.min_anchor(),end:buffer.max_anchor(),min_start:buffer.max_anchor(),max_end:buffer.min_anchor()}
}
pub fn (mut summary Summary) add_summary(other &Summary,buffer &BufferSnapshot) {
 if buffer.compare(&other.min_start,&summary.min_start)<0 { summary.min_start=other.min_start }
 if buffer.compare(&other.max_end,&summary.max_end)>0 { summary.max_end=other.max_end }
 summary.start=other.start
 summary.end=other.end
 summary.count+=other.count
}
struct Node implements Copy {
 summary Summary
 left int = -1
 right int = -1
 item int = -1
}
struct SetData implements Owned {
 entries []DiagnosticEntry[Anchor]
 nodes []Node
 root int = -1
 summary Summary
}
pub struct DiagnosticSet implements Owned {
 data arc.Arc[SetData]
}
pub fn (set &DiagnosticSet) clone() DiagnosticSet { return DiagnosticSet{data:set.data.clone()} }
// This source only constructs and reads SumTree. A balanced immutable arena
// keeps its cheap Arc clones and summary-pruned lazy traversal.
pub fn from_sorted_entries(entries []DiagnosticEntry[Anchor],buffer &BufferSnapshot) DiagnosticSet {
 mut nodes:=[]Node{}
 root:=build_nodes(&entries,0,entries.len,mut nodes,buffer)
 summary:=if root>=0 { nodes[root].summary } else { zero_summary(buffer) }
 return DiagnosticSet{data:arc.new(SetData{entries:entries,nodes:nodes,root:root,summary:summary})}
}
fn build_nodes(entries &[]DiagnosticEntry[Anchor],first int,last int,mut nodes []Node,buffer &BufferSnapshot) int {
 if first==last { return -1 }
 if last-first==1 { index:=nodes.len; nodes << Node{summary:entry_summary(&(*entries)[first]),item:first}; return index }
 middle:=first+(last-first)/2
 left:=build_nodes(entries,first,middle,mut nodes,buffer)
 right:=build_nodes(entries,middle,last,mut nodes,buffer)
 mut summary:=zero_summary(buffer)
 summary.add_summary(&nodes[left].summary,buffer)
 summary.add_summary(&nodes[right].summary,buffer)
 index:=nodes.len
 nodes << Node{summary:summary,left:left,right:right}
 return index
}
struct AnchorMapper { functions SnapshotFunctions; resource_id u64 }
fn map_to_anchors(mut mapper AnchorMapper,range &languagediagnostic.Range[PointUtf16]) languagediagnostic.Range[Anchor] {
 return languagediagnostic.Range[Anchor]{start:mapper.functions.anchor_point(mapper.resource_id,range.start,.left),end:mapper.functions.anchor_point(mapper.resource_id,range.end,.left)}
}
fn compare_utf16_entries(left &DiagnosticEntry[PointUtf16],right &DiagnosticEntry[PointUtf16]) int {
 first:=compare_point(left.range.start,right.range.start)
 return if first!=0 { first } else { -compare_point(left.range.end,right.range.end) }
}
pub fn new_set['a](entries []DiagnosticEntry[PointUtf16],buffer &'a BufferSnapshot) DiagnosticSet {
 mut input:=take_point_entries(entries)
 input.sort_with_compare(compare_utf16_entries)
 input.reverse_in_place()
 mut converted:=[]DiagnosticEntry[Anchor]{}
 mut mapper:=AnchorMapper{functions:buffer.functions,resource_id:buffer.resource.get().id}
 for input.len>0 { converted << map_coordinates(input.pop(),mut mapper,map_to_anchors) }
 return from_sorted_entries(converted,buffer)
}
pub fn (set &DiagnosticSet) len() int { return set.data.get().summary.count }
pub fn (set &DiagnosticSet) is_empty() bool { return set.len()==0 }
pub fn (set &'a DiagnosticSet) summary['a]() &'a Summary { return &set.data.get().summary }
// Leases retain the tree owner; borrowed entry pointers are only exposed by
// this concrete method, whose lifetime is tied to the lease itself.
pub struct EntryLease implements Owned {
 data arc.Arc[SetData]
 index int
}
pub fn (lease &'a EntryLease) borrow['a]() &'a DiagnosticEntry[Anchor] { return &lease.data.get().entries[lease.index] }
pub struct EntryIterator implements Owned {
 data arc.Arc[SetData]
mut:
 position int
}
pub fn (set &DiagnosticSet) iter() EntryIterator { return EntryIterator{data:set.data.clone()} }
pub fn (mut iterator EntryIterator) next() ?EntryLease {
 if iterator.position>=iterator.data.get().entries.len { return none }
 index:=iterator.position
 iterator.position++
 return EntryLease{data:iterator.data.clone(),index:index}
}
struct AnchorRange implements Copy { start Anchor; end Anchor }
pub struct RangeIterator implements Owned {
 data arc.Arc[SetData]
 buffer BufferSnapshot
 range AnchorRange
 inclusive bool
 reversed bool
mut:
 stack []int
}
fn intersects(summary &Summary,query AnchorRange,buffer &BufferSnapshot,inclusive bool) bool {
 start_cmp:=buffer.compare(&query.start,&summary.max_end)
 end_cmp:=buffer.compare(&query.end,&summary.min_start)
 return if inclusive { start_cmp<=0 && end_cmp>=0 } else { start_cmp<0 && end_cmp>0 }
}
pub fn (set &DiagnosticSet) entries_in_range[T](range languagediagnostic.Range[T],buffer &BufferSnapshot,inclusive bool,reversed bool,to_offset fn (&T,&BufferSnapshot) u64) RangeIterator {
 defer { drop_owned(range) }
 start:=buffer.anchor_at_offset(to_offset(&range.start,buffer),.left)
 end:=buffer.anchor_at_offset(to_offset(&range.end,buffer),if inclusive { .right } else { .left })
 stack:=if set.data.get().root>=0 { [set.data.get().root] } else { []int{} }
 return RangeIterator{data:set.data.clone(),buffer:buffer.clone(),range:AnchorRange{start:start,end:end},inclusive:inclusive,reversed:reversed,stack:stack}
}
pub fn (mut iterator RangeIterator) next() ?EntryLease {
 for iterator.stack.len>0 {
  index:=iterator.stack.pop()
  node:=iterator.data.get().nodes[index]
  if !intersects(&node.summary,iterator.range,&iterator.buffer,iterator.inclusive) { continue }
  if node.item>=0 { return EntryLease{data:iterator.data.clone(),index:node.item} }
  if iterator.reversed { iterator.stack << node.left; iterator.stack << node.right }
  else { iterator.stack << node.right; iterator.stack << node.left }
 }
 return none
}
pub struct ResolvedIterator[T] implements Owned {
 convert fn (&Anchor,&BufferSnapshot) T @[required]
mut:
 iterator RangeIterator
}
pub fn (set &DiagnosticSet) range[T,O](range languagediagnostic.Range[T],buffer &BufferSnapshot,inclusive bool,reversed bool,to_offset fn (&T,&BufferSnapshot) u64,convert fn (&Anchor,&BufferSnapshot) O) ResolvedIterator[O] {
 return ResolvedIterator[O]{iterator:set.entries_in_range(range,buffer,inclusive,reversed,to_offset),convert:convert}
}
pub fn (mut iterator ResolvedIterator[T]) next[T]() ?DiagnosticEntryRef[T] {
 lease:=iterator.iterator.next() or { return none }
 defer { drop_owned(lease) }
 return resolve_entry(lease.borrow(),&iterator.iterator.buffer,iterator.convert)
}

fn take_point_entries(entries []DiagnosticEntry[PointUtf16]) []DiagnosticEntry[PointUtf16] { return entries }
