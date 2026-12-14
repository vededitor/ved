// SPDX-License-Identifier: GPL-3.0-or-later
module diagnosticset

import modules.language.languagediagnostic
import sync.arc

pub enum Bias { left right }
pub enum AnchorLimit { ordinary minimum maximum }
// Text's stable coordinate is a value, not an owning pointer. The snapshot
// adapter interprets its timestamp/replica/offset and compares across edits.
pub struct Anchor implements Copy {
pub:
 buffer_id u64
 replica_id u32
 timestamp u64
 offset u64
 bias Bias
 limit AnchorLimit
}
pub struct PointUtf16 implements Copy {
pub:
 row u64
 column u64
}
pub struct SnapshotResource implements Drop {
pub:
 id u64
 release fn (u64) = inactive_release
mut:
 active bool
}
fn inactive_release(_ u64) {}
pub fn snapshot_resource(id u64, release fn (u64)) SnapshotResource { return SnapshotResource{id:id,release:release,active:true} }
@[markused]
pub fn (mut resource SnapshotResource) drop() { if resource.active { resource.active=false; resource.release(resource.id) } }
pub struct SnapshotFunctions {
pub:
 compare fn (u64,&Anchor,&Anchor) int = missing_compare
 anchor_point fn (u64,PointUtf16,Bias) Anchor = missing_anchor_point
 anchor_offset fn (u64,u64,Bias) Anchor = missing_anchor_offset
 point fn (u64,&Anchor) PointUtf16 = missing_point
 offset fn (u64,&Anchor) u64 = missing_offset
}
pub struct BufferSnapshot implements Owned {
pub:
 resource arc.Arc[SnapshotResource] = arc.new(SnapshotResource{})
 remote_id u64
 functions SnapshotFunctions
}
fn missing_compare(_ u64,_ &Anchor,_ &Anchor) int { panic('missing text.Anchor.cmp adapter') }
fn missing_anchor_point(_ u64,_ PointUtf16,_ Bias) Anchor { panic('missing text.BufferSnapshot.anchor_before(PointUtf16) adapter') }
fn missing_anchor_offset(_ u64,_ u64,_ Bias) Anchor { panic('missing text.BufferSnapshot.anchor_at(ToOffset) adapter') }
fn missing_point(_ u64,_ &Anchor) PointUtf16 { panic('missing text.FromAnchor<PointUtf16> adapter') }
fn missing_offset(_ u64,_ &Anchor) u64 { panic('missing text.FromAnchor<usize> adapter') }
pub fn (buffer &BufferSnapshot) compare(left &Anchor,right &Anchor) int { return buffer.functions.compare(buffer.resource.get().id,left,right) }
pub fn (buffer &BufferSnapshot) anchor_before_point(point PointUtf16) Anchor { return buffer.functions.anchor_point(buffer.resource.get().id,point,.left) }
pub fn (buffer &BufferSnapshot) anchor_at_offset(offset u64,bias Bias) Anchor { return buffer.functions.anchor_offset(buffer.resource.get().id,offset,bias) }
pub fn offset_from_anchor(anchor &Anchor,buffer &BufferSnapshot) u64 { return buffer.functions.offset(buffer.resource.get().id,anchor) }
pub fn point_from_anchor(anchor &Anchor,buffer &BufferSnapshot) PointUtf16 { return buffer.functions.point(buffer.resource.get().id,anchor) }
pub fn anchor_from_anchor(anchor &Anchor,_ &BufferSnapshot) Anchor { return *anchor }
pub fn offset_to_offset(value &u64,_ &BufferSnapshot) u64 { return *value }
pub fn point_to_offset(value &PointUtf16,buffer &BufferSnapshot) u64 { anchor:=buffer.anchor_before_point(*value); return offset_from_anchor(&anchor,buffer) }
pub fn anchor_to_offset(value &Anchor,buffer &BufferSnapshot) u64 { return offset_from_anchor(value,buffer) }
pub fn (buffer &BufferSnapshot) min_anchor() Anchor { return Anchor{buffer_id:buffer.remote_id,limit:.minimum} }
pub fn (buffer &BufferSnapshot) max_anchor() Anchor { return Anchor{buffer_id:buffer.remote_id,limit:.maximum} }

fn compare_point(left PointUtf16,right PointUtf16) int {
 if left.row != right.row { return if left.row < right.row { -1 } else { 1 } }
 if left.column == right.column { return 0 }
 return if left.column < right.column { -1 } else { 1 }
}
pub fn range_to_lsp(range &languagediagnostic.Range[PointUtf16]) !languagediagnostic.Range[languagediagnostic.Position] {
 maximum := u64(0xffffffff)
 if range.start.row > maximum || range.start.column > maximum || range.end.row > maximum || range.end.column > maximum { return error('buffer coordinates exceed LSP u32 positions') }
 return languagediagnostic.Range[languagediagnostic.Position]{start:languagediagnostic.Position{line:u32(range.start.row),character:u32(range.start.column)},end:languagediagnostic.Position{line:u32(range.end.row),character:u32(range.end.column)}}
}

pub fn (buffer &BufferSnapshot) clone() BufferSnapshot { return BufferSnapshot{resource:buffer.resource.clone(),remote_id:buffer.remote_id,functions:buffer.functions} }
