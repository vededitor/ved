// SPDX-License-Identifier: GPL-3.0-or-later
module creasemap

import sync.arc

pub struct Point {
pub:
 row u32
 column u32
}
pub enum AnchorKind { minimum position maximum }
// Anchor resolution is supplied by the owning MultiBuffer snapshot adapter.
pub struct Anchor {
pub:
 kind AnchorKind = .position
 id u64
 point Point
 bias int
}
pub struct Range[T] {
pub:
 start T
 end T
}
pub struct RowRange {
pub:
 start u32
 end u32
}
// A typed boundary for the sibling multi_buffer module. Ordering and validity
// are evaluated against the same immutable snapshot as the Rust implementation.
pub interface SnapshotHost {
 point(anchor Anchor) Point
 compare(a Anchor, b Anchor) int
 anchor_before(point Point) Anchor
 valid(anchor Anchor) bool
}
pub struct MultiBufferSnapshot {
pub:
 host SnapshotHost
}
pub fn (s &MultiBufferSnapshot) point(a Anchor) Point { return s.host.point(a) }
pub fn (s &MultiBufferSnapshot) compare(a Anchor, b Anchor) int { return s.host.compare(a, b) }
pub fn (s &MultiBufferSnapshot) anchor_before(p Point) Anchor { return s.host.anchor_before(p) }
pub fn (s &MultiBufferSnapshot) valid(a Anchor) bool { return s.host.valid(a) }
// A fixed-position snapshot for isolated callers. Live editor adapters resolve
// stable anchors after edits rather than copying positions into this fixture.
pub struct FixedSnapshot implements IClone {
pub:
 invalid_ids []u64
}
pub fn (s &FixedSnapshot) point(a Anchor) Point { return a.point }
pub fn (s &FixedSnapshot) anchor_before(p Point) Anchor { return Anchor{point:p,bias:-1} }
pub fn (s &FixedSnapshot) valid(a Anchor) bool { return a.id !in s.invalid_ids }
pub fn (s &FixedSnapshot) compare(a Anchor,b Anchor) int {
 if a.kind != b.kind { return if int(a.kind)<int(b.kind) {-1} else {1} }
 if a.kind != .position { return 0 }
 if a.point.row != b.point.row { return if a.point.row<b.point.row {-1} else {1} }
 if a.point.column != b.point.column { return if a.point.column<b.point.column {-1} else {1} }
 return if a.bias<b.bias {-1} else if a.bias>b.bias {1} else {0}
}
pub struct FoldPlaceholder implements IClone { pub: text string }
pub enum BlockStyle { fixed flex sticky }
pub struct Element implements IClone { pub: name string }
pub struct Window { pub mut: redraws int }
pub struct App { pub mut: notifications int }
// GPUI callbacks retain captured state through actual Arc owners. Cloning a
// crease shares each callback allocation, just as cloning the Rust Arc does.
pub interface ToggleHandler { toggle(folded bool, mut window Window, mut app App) }
pub interface ToggleRenderer {
 render(row u32, folded bool, toggle arc.Arc[ToggleHandler], mut window Window, mut app App) Element
}
pub interface TrailerRenderer { render(row u32, folded bool, mut window Window, mut app App) Element }
pub interface BlockRenderer { render(mut window Window, mut app App) Element }
pub enum CreaseKind { inline block }
/// Metadata about a [`Crease`], that is used for serialization.
pub struct CreaseMetadata implements IClone {
pub:
 icon_path string
 label string
}
pub struct Crease[T] implements IClone {
pub:
 kind CreaseKind
 bounds Range[T]
 placeholder FoldPlaceholder
 block_height u32
 block_style BlockStyle
 block_priority u64
 render_toggle ?arc.Arc[ToggleRenderer]
 render_trailer ?arc.Arc[TrailerRenderer]
 render_block ?arc.Arc[BlockRenderer]
 metadata_value ?CreaseMetadata
}
pub fn simple[T](bounds Range[T], placeholder FoldPlaceholder) Crease[T] {
 return Crease[T]{bounds:bounds,placeholder:placeholder}
}
pub fn block[T](bounds Range[T],height u32,style BlockStyle,render arc.Arc[BlockRenderer]) Crease[T] {
 return Crease[T]{kind:.block,bounds:bounds,block_height:height,block_style:style,render_block:render}
}
pub fn inline_crease[T](bounds Range[T],placeholder FoldPlaceholder,toggle ToggleRenderer,trailer TrailerRenderer) Crease[T] {
 return Crease[T]{bounds:bounds,placeholder:placeholder,render_toggle:arc.new(toggle),render_trailer:arc.new(trailer)}
}
pub fn (crease Crease[T]) with_metadata[T](metadata CreaseMetadata) Crease[T] {
 return Crease[T]{...crease,metadata_value:if crease.kind==.inline {metadata} else {none}}
}
pub fn (crease &'a Crease[T]) range['a,T]() &'a Range[T] { return &crease.bounds }
pub fn (crease &'a Crease[T]) metadata['a,T]() ?&'a CreaseMetadata {
 if crease.kind==.block {return none}
 if value:=crease.metadata_value {return &value}
 return none
}
pub fn (crease &Crease[T]) debug[T]() string {
 if crease.kind==.inline {return 'Crease::Inline { range: ${crease.bounds}, metadata: ${crease.metadata_value}, .. }'}
 return 'Crease::Block { range: ${crease.bounds}, height: ${crease.block_height}, .. }'
}

// Clone only the Arc owner when a caller needs to retain a callback.
pub fn (crease &Crease[T]) clone_toggle[T]() ?arc.Arc[ToggleRenderer] {
 if value:=crease.render_toggle {return value.clone()}
 return none
}
