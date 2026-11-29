// SPDX-License-Identifier: GPL-3.0-or-later
module multibuffer

// V's string and array coordinates use int. These wrappers retain the distinct
// Rust conversion contracts at public boundaries, while the local algorithms
// use explicitly named byte/UTF-16 coordinates and avoid implicit conversions.
pub struct MultiBufferOffset {
pub:
	value int
}

pub struct BufferOffset {
pub:
	value int
}

pub struct MultiBufferOffsetUtf16 {
pub:
	value int
}

pub struct MultiBufferRow {
pub:
	value u32
}

pub interface ToOffset {
	to_offset(snapshot &MultiBufferSnapshot) int
	to_offset_utf16(snapshot &MultiBufferSnapshot) int
}

pub interface ToPoint {
	to_point(snapshot &MultiBufferSnapshot) Point
	to_point_utf16(snapshot &MultiBufferSnapshot) PointUtf16
}

pub fn (offset MultiBufferOffset) str() string { return offset.value.str() }

pub fn (offset MultiBufferOffset) to_offset(snapshot &MultiBufferSnapshot) int {
	assert offset.value <= snapshot.len(), 'offset ${offset.value} is greater than the snapshot.len() ${snapshot.len()}'
	return offset.value
}

pub fn (offset MultiBufferOffset) to_offset_utf16(snapshot &MultiBufferSnapshot) int {
	return snapshot.offset_to_offset_utf16(offset.value)
}

pub fn (offset MultiBufferOffset) to_point(snapshot &MultiBufferSnapshot) Point {
	return snapshot.offset_to_point(offset.value)
}

pub fn (offset MultiBufferOffset) to_point_utf16(snapshot &MultiBufferSnapshot) PointUtf16 {
	return snapshot.offset_to_point_utf16(offset.value)
}

pub fn (offset MultiBufferOffsetUtf16) to_offset(snapshot &MultiBufferSnapshot) int {
	return snapshot.offset_utf16_to_offset(offset.value)
}

pub fn (offset MultiBufferOffsetUtf16) to_offset_utf16(_ &MultiBufferSnapshot) int {
	return offset.value
}

pub fn (point Point) to_offset(snapshot &MultiBufferSnapshot) int {
	return snapshot.point_to_offset(point)
}

pub fn (point Point) to_offset_utf16(snapshot &MultiBufferSnapshot) int {
	return snapshot.point_to_offset_utf16(point)
}

pub fn (point Point) to_point(_ &MultiBufferSnapshot) Point { return point }

pub fn (point Point) to_point_utf16(snapshot &MultiBufferSnapshot) PointUtf16 {
	return snapshot.point_to_point_utf16(point)
}

pub fn (point PointUtf16) to_offset(snapshot &MultiBufferSnapshot) int {
	return snapshot.point_utf16_to_offset(point)
}

pub fn (point PointUtf16) to_offset_utf16(snapshot &MultiBufferSnapshot) int {
	return snapshot.point_utf16_to_offset_utf16(point)
}

pub fn (point PointUtf16) to_point(snapshot &MultiBufferSnapshot) Point {
	return snapshot.point_utf16_to_point(point)
}

pub fn (point PointUtf16) to_point_utf16(_ &MultiBufferSnapshot) PointUtf16 { return point }

pub fn (offset BufferOffset) to_offset(_ &BufferSnapshot) int { return offset.value }

pub fn (offset BufferOffset) to_point(snapshot &BufferSnapshot) Point {
	return snapshot.offset_to_point(offset.value)
}

pub fn (offset BufferOffset) to_point_utf16(snapshot &BufferSnapshot) PointUtf16 {
	return snapshot.offset_to_point_utf16(offset.value)
}

pub fn (offset BufferOffset) to_offset_utf16(snapshot &BufferSnapshot) int {
	return snapshot.offset_to_offset_utf16(offset.value)
}

pub fn (offset BufferOffset) add_usize(other int) BufferOffset {
	return BufferOffset{ value: offset.value + other }
}

pub fn (offset BufferOffset) sub(other BufferOffset) int { return offset.value - other.value }

pub fn (offset MultiBufferOffset) add(other MultiBufferOffset) MultiBufferOffset {
	return MultiBufferOffset{ value: offset.value + other.value }
}

pub fn (offset MultiBufferOffset) add_usize(other int) MultiBufferOffset {
	return MultiBufferOffset{ value: offset.value + other }
}

pub fn (offset MultiBufferOffset) add_isize(other int) MultiBufferOffset {
	return MultiBufferOffset{ value: offset.value + other }
}

pub fn (offset MultiBufferOffset) sub(other MultiBufferOffset) int {
	return offset.value - other.value
}

pub fn (offset MultiBufferOffset) sub_usize(other int) MultiBufferOffset {
	return MultiBufferOffset{ value: offset.value - other }
}

pub fn (offset MultiBufferOffset) saturating_sub(other MultiBufferOffset) int {
	return sat_sub(offset.value, other.value)
}

pub fn (offset MultiBufferOffset) saturating_sub_usize(other int) MultiBufferOffset {
	return MultiBufferOffset{ value: sat_sub(offset.value, other) }
}

pub fn (offset MultiBufferOffsetUtf16) add_usize(other int) MultiBufferOffsetUtf16 {
	return MultiBufferOffsetUtf16{ value: offset.value + other }
}

pub fn (offset MultiBufferOffsetUtf16) sub(other MultiBufferOffsetUtf16) int {
	return offset.value - other.value
}

pub fn (offset MultiBufferOffsetUtf16) sub_units(other int) MultiBufferOffsetUtf16 {
	return MultiBufferOffsetUtf16{ value: offset.value - other }
}

pub fn (row MultiBufferRow) add_usize(other u64) MultiBufferRow {
	return MultiBufferRow{ value: row.value + u32(other) }
}

pub fn row_min() MultiBufferRow { return MultiBufferRow{} }

pub fn row_max() MultiBufferRow { return MultiBufferRow{ value: u32(0xffffffff) } }

pub fn dimension_zero(kind DimensionKind) DimensionValue { return DimensionValue{ kind: kind } }

pub fn (guide IndentGuide) indent_level() int { return guide.depth * guide.tab_size }

pub fn (snapshot &MultiBufferSnapshot) trailing_excerpt_update_count() int {
	return snapshot.trailing_excerpt_update_count
}

pub fn buffer_offset_from_summary(summary MBTextSummary) BufferOffset {
	return BufferOffset{ value: summary.len }
}

pub fn buffer_offset_from_chunk(chunk Chunk) BufferOffset {
	return BufferOffset{ value: chunk.text.len }
}

pub fn buffer_status(buffer &BufferSnapshot) BufferStatus { return buffer.status }

pub fn diff_state_summary_zero() DiffStateSummary { return DiffStateSummary{} }

pub fn diff_transform_summary_zero() DiffTransformSummary { return DiffTransformSummary{} }

pub fn max_buffer_id_zero() ?u64 { return none }

pub fn add_max_buffer_id_summary(current ?u64, summary DiffStateSummary) ?u64 {
	if other := summary.max_buffer_id {
		if value := current { return if other > value { other } else { value } }
		return other
	}
	return current
}

pub fn (state &DiffStateSnapshot) deref() &BufferDiffSnapshot { return &state.diff }

pub fn (snapshots &BufferStateSnapshots) deref() &map[u64]BufferStateSnapshot {
	return &snapshots.snapshots
}

pub fn (state &BufferStateSnapshot) debug_string() string {
	return 'BufferStateSnapshot { path_key: ${state.path_key}, buffer_id: ${state.buffer_snapshot.id} }'
}

pub fn (boundary ExcerptBoundaryInfo) debug_string() string {
	return 'ExcerptBoundaryInfo { buffer_id: ${boundary.buffer_id()}, range: ${boundary.range} }'
}

pub fn (value DimensionValue) equals(other DimensionValue) bool { return value.cmp(other) == 0 }

pub fn (mut value DimensionValue) add_assign(other DimensionValue) { value = value.add(other) }

pub fn (mut value DimensionValue) sub_assign(other DimensionValue) { value = value.sub(other) }

pub fn (mut offset MultiBufferOffset) add_assign(other int) { offset = offset.add_usize(other) }

pub fn (mut offset MultiBufferOffset) sub_assign(other int) { offset = offset.sub_usize(other) }

pub fn (mut offset MultiBufferOffsetUtf16) add_assign(other int) {
	offset = offset.add_usize(other)
}

pub fn (mut offset BufferOffset) add_assign(other int) { offset = offset.add_usize(other) }

pub fn dimension_pair_zero(key DimensionKind, value DimensionKind) DimensionPair {
	return DimensionPair{ key: dimension_zero(key), value: dimension_zero(value) }
}

pub fn diff_transforms_zero(kind DimensionKind) DiffTransforms {
	return DiffTransforms{ output_dimension: dimension_zero(kind), excerpt_dimension: dimension_zero(kind) }
}

pub fn mb_summary_from_text_summary(summary MBTextSummary) MBTextSummary { return summary }

pub fn text_summary_from_mb_summary(summary MBTextSummary) MBTextSummary { return summary }

pub fn (offset BufferOffset) add_summary(summary MBTextSummary) BufferOffset {
	return offset.add_usize(summary.len)
}

pub fn (offset BufferOffset) add_dimension_pair(pair DimensionPair) BufferOffset {
	return offset.add_usize(pair.key.offset)
}

pub fn (offset MultiBufferOffset) add_excerpt_summary(summary ExcerptSummary) MultiBufferOffset {
	return offset.add_usize(summary.text.len)
}

pub fn (offset MultiBufferOffset) add_diff_summary(summary DiffTransformSummary) MultiBufferOffset {
	return offset.add_usize(summary.output.len)
}

pub fn (value DimensionValue) add_excerpt_summary(summary ExcerptSummary) DimensionValue {
	return value.add_mb_text_summary(summary.text)
}

pub fn (value DimensionValue) add_input_summary(summary DiffTransformSummary) DimensionValue {
	return value.add_mb_text_summary(summary.input)
}

pub fn (value DimensionValue) add_output_summary(summary DiffTransformSummary) DimensionValue {
	return value.add_mb_text_summary(summary.output)
}

pub fn (value DimensionValue) cmp_input_summary(summary DiffTransformSummary) int {
	return value.cmp(dimension_from_summary(summary.input, value.kind))
}

pub fn (value DimensionValue) cmp_excerpt_dimension(summary DiffTransforms) int {
	return value.cmp(summary.excerpt_dimension)
}

pub fn (value DimensionValue) cmp_output_dimension(summary DiffTransforms) int {
	return value.cmp(summary.output_dimension)
}

pub fn (path PathKey) add_excerpt_summary(summary ExcerptSummary) PathKey {
	return summary.path_key.clone()
}

pub fn (path PathKey) add_path_summary(summary PathKey) PathKey {
	assert summary.cmp(path) >= 0
	return summary.clone()
}

pub fn (path PathKey) cmp_excerpt_summary(summary ExcerptSummary) int {
	return path.cmp(summary.path_key)
}

pub fn (anchor Anchor) cmp_excerpt_summary(summary ExcerptSummary, snapshot &MultiBufferSnapshot) int {
	if anchor.kind != .normal { return if anchor.kind == .min { -1 } else { 1 } }
	assert int(anchor.path) < snapshot.path_keys.len
	path := snapshot.path_keys[int(anchor.path)]
	if index := summary.path_key_index {
		if index == anchor.path {
			if max_anchor := summary.max_anchor {
				buffer := snapshot.buffer_for_id(max_anchor.buffer_id) or { return 1 }
				return anchor.text_anchor.cmp(max_anchor, buffer)
			}
		}
	}
	comparison := path.cmp(summary.path_key)
	if comparison != 0 { return comparison }
	if max_anchor := summary.max_anchor {
		if anchor.text_anchor.buffer_id < max_anchor.buffer_id { return -1 }
	}
	return 1
}

pub struct MultiBufferOffsetUniformSampler {
pub:
	low       int
	high      int
	inclusive bool
}

pub fn new_offset_sampler(low MultiBufferOffset, high MultiBufferOffset) !MultiBufferOffsetUniformSampler {
	if low.value >= high.value { return error('empty uniform range') }
	return MultiBufferOffsetUniformSampler{ low: low.value, high: high.value }
}

pub fn new_inclusive_offset_sampler(low MultiBufferOffset, high MultiBufferOffset) !MultiBufferOffsetUniformSampler {
	if low.value > high.value { return error('empty uniform range') }
	return MultiBufferOffsetUniformSampler{ low: low.value, high: high.value, inclusive: true }
}

pub fn (sampler MultiBufferOffsetUniformSampler) sample(native_uniform fn (int, int, bool) int) MultiBufferOffset {
	value := native_uniform(sampler.low, sampler.high, sampler.inclusive)
	assert value >= sampler.low && (value < sampler.high || (sampler.inclusive && value == sampler.high))
	return MultiBufferOffset{ value: value }
}

// This demonstration consumes only caller-supplied immutable native projections.
// It does not issue or invent a native editor operation.
pub fn example_summary() string {
	mut runtime := Runtime{}
	buffer := BufferSnapshot{ id: 1, text: 'one\ntwo' }
	path := path_key_sorted(0)
	range := excerpt_range(TextAnchorRange{ start: buffer.anchor_before(0), end: buffer.anchor_after(buffer.len()) })
	excerpt := new_excerpt(path.clone(), 0, &buffer, range, false)
	mut snapshot := MultiBufferSnapshot{ excerpts: [excerpt.clone()], path_keys: [path.clone()], singleton: true, show_deleted_hunks: true }
	snapshot.buffers.insert(1, BufferStateSnapshot{ path_key: path.clone(), buffer_snapshot: buffer.clone() })
	snapshot.diff_transforms = [DiffTransform{ text_summary: excerpt.summary().text }]
	mut multi := new_multibuffer_with_snapshot(.read_write, snapshot.clone(), mut runtime)
	borrowed := multi.read()
	anchor := borrowed.anchor_before(4)
	point := anchor.to_point(borrowed)
	result := 'multibuffer: ${borrowed.text()}, row ${point.row}, offset ${anchor.to_offset(borrowed)}'
	multi.release(mut runtime)
	return result
}
