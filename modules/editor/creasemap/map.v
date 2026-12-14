// SPDX-License-Identifier: GPL-3.0-or-later
module creasemap

pub struct CreaseItem implements IClone {
pub:
 id u64
 crease Crease[Anchor]
}
pub struct CreaseSnapshot implements IClone { items []CreaseItem }
pub struct CreaseMap {
mut:
 state CreaseSnapshot
 next_id u64
 id_to_range map[u64]Range[Anchor]
}
pub struct CreaseRef['a] {
pub:
 id u64
 crease &'a Crease[Anchor]
}
pub struct OffsetItem {
pub:
 id u64
 range Range[Point]
}
pub struct RemovedCrease {
pub:
 id u64
 range Range[Anchor]
}
pub fn new_snapshot(snapshot &MultiBufferSnapshot) CreaseSnapshot {_=snapshot;return CreaseSnapshot{}}
pub fn new_map(snapshot &MultiBufferSnapshot) CreaseMap {return CreaseMap{state:new_snapshot(snapshot)}}
pub fn (s &'a CreaseSnapshot) creases['a]() []CreaseRef['a] {
 mut out:=[]CreaseRef['a]{}
 for i in 0..s.items.len {out << CreaseRef['a]{id:s.items[i].id,crease:&s.items[i].crease}}
 return out
}
/// Returns the first Crease starting on the specified buffer row.
pub fn (s &'a CreaseSnapshot) query_row['a](row u32,snapshot &MultiBufferSnapshot) ?&'a Crease[Anchor] {
 start:=snapshot.anchor_before(Point{row:row})
 for i in 0..s.items.len {
  anchor:=s.items[i].crease.bounds.start
  if snapshot.compare(anchor,start)<0 {continue}
  actual:=snapshot.point(anchor).row
  if actual<row {continue}
  if actual>row {break}
  if snapshot.valid(anchor) {return &s.items[i].crease}
 }
 return none
}
pub fn (s &'a CreaseSnapshot) creases_in_range['a](rows RowRange,snapshot &MultiBufferSnapshot) []CreaseRef['a] {
 start:=snapshot.anchor_before(Point{row:rows.start})
 mut out:=[]CreaseRef['a]{}
 for i in 0..s.items.len {
  bounds:=s.items[i].crease.bounds
  if snapshot.compare(bounds.start,start)<0 {continue}
  first:=snapshot.point(bounds.start)
  last:=snapshot.point(bounds.end)
  if last.row>rows.end {continue}
  if first.row>=rows.start && last.row<rows.end {out << CreaseRef['a]{id:s.items[i].id,crease:&s.items[i].crease}}
 }
 return out
}
pub fn (s &CreaseSnapshot) crease_items_with_offsets(snapshot &MultiBufferSnapshot) []OffsetItem {
 mut out:=[]OffsetItem{}
 for item in s.items {out << OffsetItem{id:item.id,range:Range[Point]{start:snapshot.point(item.crease.bounds.start),end:snapshot.point(item.crease.bounds.end)}}}
 return out
}
pub fn (m &CreaseMap) snapshot() CreaseSnapshot {return m.state.clone()}
// A persistent ordered sequence replaces the external SumTree. Its cursor
// advances monotonically, preserving equal-range left bias and input order.
pub fn (mut m CreaseMap) insert(creases []Crease[Anchor],snapshot &MultiBufferSnapshot) []u64 {
 mut out:=[]CreaseItem{}
 mut ids:=[]u64{}
 mut cursor:=0
 for crease in creases {
  bounds:=crease.bounds
  for cursor<m.state.items.len && compare_ranges(bounds,m.state.items[cursor].crease.bounds,snapshot)>0 {
   out << m.state.items[cursor].clone()
   cursor++
  }
  id:=m.next_id
  m.next_id++
  m.id_to_range[id]=bounds
  out << CreaseItem{id:id,crease:crease.clone()}
  ids << id
 }
 for cursor<m.state.items.len {out << m.state.items[cursor].clone();cursor++}
 m.state=CreaseSnapshot{items:out}
 return ids
}
pub fn (mut m CreaseMap) remove(ids []u64,snapshot &MultiBufferSnapshot) []RemovedCrease {
 _=snapshot
 mut removed:=[]RemovedCrease{}
 mut set:=map[u64]bool{}
 for id in ids {
  if bounds:=m.id_to_range[id] {
   m.id_to_range.delete(id)
   set[id]=true
   removed << RemovedCrease{id:id,range:bounds}
  }
 }
 if set.len>0 {
  mut out:=[]CreaseItem{}
  for item in m.state.items {if item.id !in set {out << item.clone()}}
  m.state=CreaseSnapshot{items:out}
 }
 return removed
}
pub struct ItemSummary { pub mut: range Range[Anchor] }
pub fn default_summary() ItemSummary {return ItemSummary{range:Range[Anchor]{start:Anchor{kind:.minimum},end:Anchor{kind:.minimum}}}}
pub fn zero_summary(snapshot &MultiBufferSnapshot) ItemSummary {_=snapshot;return default_summary()}
pub fn (mut s ItemSummary) add_summary(other &ItemSummary,snapshot &MultiBufferSnapshot) {_=snapshot;s.range=other.range}
pub fn (item &CreaseItem) summary(snapshot &MultiBufferSnapshot) ItemSummary {_=snapshot;return ItemSummary{range:item.crease.bounds}}
/// Implements `SeekTarget` for `Range<Anchor>` to enable seeking within a `SumTree` of `CreaseItem`s.
pub fn compare_ranges(a Range[Anchor],b Range[Anchor],snapshot &MultiBufferSnapshot) int {
 start:=snapshot.compare(a.start,b.start)
 return if start==0 {snapshot.compare(b.end,a.end)} else {start}
}
pub fn range_cmp(value Range[Anchor],location &ItemSummary,snapshot &MultiBufferSnapshot) int {return compare_ranges(value,location.range,snapshot)}
pub fn anchor_cmp(value Anchor,location &ItemSummary,snapshot &MultiBufferSnapshot) int {return snapshot.compare(value,location.range.start)}
