// SPDX-License-Identifier: GPL-3.0-or-later
module foldmap

import modules.text.textrope
import sync.arc

pub type Point = textrope.Point
pub type TextSummary = textrope.TextSummary
pub type Bitmap = textrope.Bitmap

pub enum Bias {
	left
	right
}

pub struct OffsetRange implements Copy {
pub mut:
	start int
	end   int
}

pub struct FoldId implements Copy {
pub:
	value u64
}

pub struct FoldOffset implements Copy {
pub mut:
	value int
}

pub struct InlayOffset implements Copy {
pub mut:
	value int
}

pub struct MultiBufferOffset implements Copy {
pub mut:
	value int
}

pub struct FoldPoint implements Copy {
pub mut:
	point Point
}

pub struct InlayPoint implements Copy {
pub mut:
	point Point
}

pub struct PointRange implements Copy {
pub:
	start FoldPoint
	end   FoldPoint
}

pub struct Edit implements Copy {
pub mut:
	old OffsetRange
	new OffsetRange
}

pub type FoldEdit = Edit
pub type InlayEdit = Edit

pub struct TransformSummary implements Copy {
pub mut:
	input  TextSummary
	output TextSummary
}

pub fn zero_transform_summary() TransformSummary { return TransformSummary{} }

pub fn (mut summary TransformSummary) add_summary(other &TransformSummary) {
	summary.input.add_assign(&other.input)
	summary.output.add_assign(&other.output)
}

pub fn new_fold_point(row u32, column u32) FoldPoint { return FoldPoint{Point{row, column}} }

pub fn (point &FoldPoint) row() u32 { return point.point.row }

pub fn (point &FoldPoint) column() u32 { return point.point.column }

pub fn (mut point FoldPoint) row_mut() &u32 { return &point.point.row }

pub fn zero_fold_point() FoldPoint { return FoldPoint{} }

pub fn (mut point FoldPoint) add_summary(summary &TransformSummary) {
	point.point.add_assign(&summary.output.lines)
}

pub fn zero_inlay_point() InlayPoint { return InlayPoint{} }

pub fn (mut point InlayPoint) add_summary(summary &TransformSummary) {
	point.point.add_assign(&summary.input.lines)
}

pub fn zero_fold_offset() FoldOffset { return FoldOffset{} }

pub fn (mut offset FoldOffset) add_summary(summary &TransformSummary) {
	offset.value += summary.output.len
}

pub fn zero_inlay_offset() InlayOffset { return InlayOffset{} }

pub fn (mut offset InlayOffset) add_summary(summary &TransformSummary) {
	offset.value += summary.input.len
}

pub fn (offset &FoldOffset) add(other FoldOffset) FoldOffset {
	return FoldOffset{offset.value + other.value}
}

pub fn (offset &FoldOffset) sub(other FoldOffset) int {
	assert offset.value >= other.value
	return offset.value - other.value
}

pub fn (offset &FoldOffset) add_bytes(other int) FoldOffset {
	return FoldOffset{offset.value + other}
}

pub fn (mut offset FoldOffset) sub_assign(other int) {
	assert offset.value >= other
	offset.value -= other
}

pub fn (mut offset FoldOffset) add_assign(other FoldOffset) { offset.value += other.value }

pub fn (mut offset FoldOffset) add_assign_bytes(other int) { offset.value += other }

pub fn (id FoldId) element_id() u64 { return id.value }

pub enum AnchorKind {
	minimum
	normal
	maximum
}

pub struct Anchor implements Copy {
pub:
	kind  AnchorKind = .normal
	token u64
}

pub struct AnchorRange implements Copy {
pub mut:
	start Anchor
	end   Anchor
}

pub struct FoldRange implements Copy {
pub mut:
	range AnchorRange
}

pub fn default_fold_range() FoldRange {
	return FoldRange{AnchorRange{Anchor{ kind: .minimum }, Anchor{ kind: .maximum }}}
}

pub fn (range &'a FoldRange) deref['a]() &'a AnchorRange { return &range.range }

pub fn (mut range FoldRange) deref_mut() &AnchorRange { return &range.range }

pub fn zero_fold_range() FoldRange { return default_fold_range() }

pub fn (mut range FoldRange) add_summary(summary &FoldSummary) {
	range.range = AnchorRange{summary.start, summary.end}
}

pub fn (range &FoldRange) cmp(other &FoldRange, buffer &InlaySnapshot) int {
	start := buffer.compare_anchors(range.range.start, other.range.start)
	if start != 0 { return start }
	return -buffer.compare_anchors(range.range.end, other.range.end)
}

pub fn (offset &MultiBufferOffset) cmp_range(range &FoldRange, buffer &InlaySnapshot) int {
	return cmp_int(offset.value, buffer.resolve(range.range.start))
}

pub fn zero_buffer_offset() MultiBufferOffset { return MultiBufferOffset{} }

pub fn (mut offset MultiBufferOffset) add_summary(summary &FoldSummary) {
	offset.value += summary.count
}

pub struct FoldSummary implements Copy {
pub mut:
	start     Anchor = Anchor{ kind: .minimum }
	end       Anchor = Anchor{ kind: .maximum }
	min_start Anchor = Anchor{ kind: .maximum }
	max_end   Anchor = Anchor{ kind: .minimum }
	count     int
}

pub fn default_fold_summary() FoldSummary { return FoldSummary{} }

pub fn zero_fold_summary() FoldSummary { return FoldSummary{} }

pub fn (mut summary FoldSummary) add_summary(other &FoldSummary, buffer &InlaySnapshot) {
	if buffer.compare_anchors(other.min_start, summary.min_start) < 0 {
		summary.min_start = other.min_start
	}
	if buffer.compare_anchors(other.max_end, summary.max_end) > 0 {
		summary.max_end = other.max_end
	}
	$if debug {
		comparison := buffer.compare_anchors(summary.start, other.start)
		assert comparison <= 0
		if comparison == 0 {
			assert buffer.compare_anchors(summary.end, other.end) >= 0
		}
	}
	summary.start = other.start
	summary.end = other.end
	summary.count += other.count
}

pub struct Fold implements Owned, IClone, Drop {
pub:
	id          FoldId
	range       FoldRange
	placeholder FoldPlaceholder
}

pub fn (fold &Fold) clone() Fold {
	return Fold{ id: fold.id, range: fold.range, placeholder: fold.placeholder.clone() }
}

@[markused]
pub fn (mut fold Fold) drop() { fold.placeholder.drop() }

pub fn (fold &Fold) summary() FoldSummary {
	return FoldSummary{ start: fold.range.range.start, end: fold.range.range.end, min_start: fold.range.range.start, max_end: fold.range.range.end, count: 1 }
}

pub struct FoldMetadata implements Copy {
pub:
	range FoldRange
	width ?f32
}

pub enum RendererKind {
	fold
	inlay
}

pub struct ChunkRendererId implements Copy {
pub:
	kind       RendererKind
	value      u64
	inlay_kind u32
}

pub struct FoldInput implements Owned, IClone, Drop {
pub:
	range       OffsetRange
	placeholder FoldPlaceholder
}

@[markused]
pub fn (mut input FoldInput) drop() { input.placeholder.drop() }

pub fn (input &FoldInput) clone() FoldInput {
	return FoldInput{ range: input.range, placeholder: input.placeholder.clone() }
}

pub struct WidthUpdate implements Copy {
pub:
	id    ChunkRendererId
	width f32
}

pub struct Transform implements Owned, IClone, Drop {
pub mut:
	value TransformSummary
	// Zero or one owned placeholder avoids unsafe optional-owner projections.
	placeholders []TransformPlaceholder
}

pub struct TransformPlaceholder implements Owned, IClone, Drop {
pub:
	text     string
	chars    Bitmap
	renderer ChunkRenderer
}

pub fn (transform &Transform) is_fold() bool { return transform.placeholders.len != 0 }

pub fn (transform &Transform) summary() TransformSummary { return transform.value }

pub fn (transform &Transform) clone() Transform {
	return Transform{ value: transform.value, placeholders: transform.placeholders.clone() }
}

pub fn (placeholder &TransformPlaceholder) clone() TransformPlaceholder {
	return TransformPlaceholder{ text: placeholder.text.clone(), chars: placeholder.chars, renderer: placeholder.renderer.clone() }
}

@[markused]
pub fn (mut placeholder TransformPlaceholder) drop() {
	placeholder.renderer.drop()
	unsafe { placeholder.text.free() }
}

@[markused]
pub fn (mut transform Transform) drop() {
	transform.placeholders.clear()
	unsafe { transform.placeholders.free() }
}

pub struct FoldSnapshot implements Owned, IClone, Drop {
pub mut:
	version u64
mut:
	inlay_snapshot InlaySnapshot
	transforms     []Transform
	folds          []Fold
	metadata       map[u64]FoldMetadata
}

pub fn (snapshot &FoldSnapshot) clone() FoldSnapshot {
	return FoldSnapshot{ inlay_snapshot: snapshot.inlay_snapshot.clone(), transforms: snapshot.transforms.clone(), folds: snapshot.folds.clone(), metadata: snapshot.metadata.clone(), version: snapshot.version }
}

@[markused]
pub fn (mut snapshot FoldSnapshot) drop() {
	snapshot.inlay_snapshot.drop()
	snapshot.transforms.clear()
	snapshot.folds.clear()
	unsafe {
		snapshot.transforms.free()
		snapshot.folds.free()
		snapshot.metadata.free()
	}
}

pub fn (snapshot &'a FoldSnapshot) deref['a]() &'a InlaySnapshot { return &snapshot.inlay_snapshot }

pub fn (snapshot &'a FoldSnapshot) buffer['a]() &'a InlaySnapshot {
	return &snapshot.inlay_snapshot
}

pub struct FoldMap implements Owned, Drop {
mut:
	snapshot     FoldSnapshot
	next_fold_id u64
}

@[markused]
pub fn (mut state FoldMap) drop() { state.snapshot.drop() }

pub struct FoldMapWriter implements Owned, Drop {
mut:
	state FoldMap
}

@[markused]
pub fn (mut writer FoldMapWriter) drop() { writer.state.drop() }

pub struct SyncResult implements Owned, Drop {
pub mut:
	snapshot FoldSnapshot
	edits    []FoldEdit
}

@[markused]
pub fn (mut result SyncResult) drop() {
	result.snapshot.drop()
	unsafe { result.edits.free() }
}

fn cmp_int(a int, b int) int {
	return if a < b {
		-1
	} else if a > b {
		1
	} else {
		0
	}
}

fn min_int(a int, b int) int { return if a < b { a } else { b } }

fn max_int(a int, b int) int { return if a > b { a } else { b } }

fn min_point(a Point, b Point) Point { return if a.cmp(&b) <= 0 { a } else { b } }

// Native callbacks and renderer captures retain real shared owners.
pub struct NativeResource implements Owned, Drop {
pub:
	id      u64
	release fn (u64) = no_release
}

fn no_release(_ u64) {}

@[markused]
pub fn (mut resource NativeResource) drop() { resource.release(resource.id) }

pub struct Resource implements Owned, IClone, Drop {
mut:
	owner arc.Arc[NativeResource] = arc.new(NativeResource{})
}

pub fn new_resource(id u64, release fn (u64)) Resource {
	return Resource{ owner: arc.new(NativeResource{ id: id, release: release }) }
}

pub fn (resource &Resource) clone() Resource { return Resource{ owner: resource.owner.clone() } }

pub fn (resource &'a Resource) get['a]() &'a NativeResource { return resource.owner.get() }

pub fn (resource &Resource) strong_count() u64 { return resource.owner.strong_count() }

@[markused]
pub fn (mut resource Resource) drop() { resource.owner.drop() }
