// SPDX-License-Identifier: GPL-3.0-or-later
module multibufferanchor

pub fn min_anchor() Anchor { return Anchor{kind:.min} }
pub fn max_anchor() Anchor { return Anchor{kind:.max} }
pub fn (anchor Anchor) is_min() bool { return anchor.kind == .min }
pub fn (anchor Anchor) is_max() bool { return anchor.kind == .max }
pub fn in_buffer(path u64, text TextAnchor) Anchor { return anchor_from_excerpt(excerpt_in_buffer(path,text)) }
pub fn range_in_buffer(path u64, range TextRange) AnchorRange { return AnchorRange{in_buffer(path,range.start),in_buffer(path,range.end)} }
pub fn (anchor Anchor) cmp(other Anchor, snapshot &Snapshot) Ordering {
    if (anchor.kind == .min && other.kind == .min) || (anchor.kind == .max && other.kind == .max) { return .equal }
    if anchor.kind == .min || other.kind == .max { return .less }
    if anchor.kind == .max || other.kind == .min { return .greater }
    return anchor.excerpt.cmp(other.excerpt,snapshot)
}
pub fn (anchor Anchor) bias() Bias {
    return match anchor.kind { .min { .left } .max { .right } .excerpt { anchor.excerpt.text.bias } }
}
pub fn (anchor Anchor) bias_left(snapshot &Snapshot) Anchor {
    return match anchor.kind { .min { anchor } .max { snapshot.inner.get().api.get().anchor_before(snapshot,snapshot.inner.get().max_point) } .excerpt { anchor_from_excerpt(anchor.excerpt.bias_left(snapshot)) } }
}
pub fn (anchor Anchor) bias_right(snapshot &Snapshot) Anchor {
    return match anchor.kind { .max { anchor } .min { snapshot.inner.get().api.get().anchor_after(snapshot,Point{}) } .excerpt { anchor_from_excerpt(anchor.excerpt.bias_right(snapshot)) } }
}
pub fn (anchor Anchor) summary[T](snapshot &Snapshot, dimension &Dimension[T]) T {
    return dimension.summary(snapshot,snapshot.inner.get().api.get(),anchor)
}
pub fn (anchor Anchor) is_valid(snapshot &Snapshot) bool { return anchor.kind != .excerpt || anchor.excerpt.is_valid(snapshot) }
pub fn (anchor Anchor) to_excerpt_anchor(snapshot &Snapshot) ?ExcerptAnchor {
    match anchor.kind {
        .excerpt { return anchor.excerpt }
        .min {
            if snapshot.inner.get().excerpts.len == 0 { return none }
            first := snapshot.inner.get().excerpts[0]
            return excerpt_in_buffer(first.path_key_index,first.context.start)
        }
        .max {
            if snapshot.inner.get().excerpts.len == 0 { return none }
            last := snapshot.inner.get().excerpts[snapshot.inner.get().excerpts.len-1]
            return excerpt_in_buffer(last.path_key_index,last.context.end)
        }
    }
}
pub fn (anchor Anchor) seek_target(snapshot &Snapshot) AnchorSeekTarget {
    excerpt := anchor.to_excerpt_anchor(snapshot) or { return AnchorSeekTarget{kind:.empty,owner:snapshot.clone()} }
    return excerpt.seek_target(snapshot)
}
pub fn (anchor Anchor) excerpt_anchor() ?ExcerptAnchor { if anchor.kind == .excerpt { return anchor.excerpt }; return none }
pub fn (anchor Anchor) buffer_id() ?u64 { excerpt := anchor.excerpt_anchor()?; return excerpt.buffer_id() }
pub fn (anchor Anchor) text_anchor() ?TextAnchor { excerpt := anchor.excerpt_anchor()?; return excerpt.text_anchor() }
pub fn (anchor Anchor) opaque_id(api &NativeApi) ?[20]u8 { text := anchor.text_anchor()?; return api.opaque_id(text) }
pub fn (anchor Anchor) raw_text_anchor() ?TextAnchor { excerpt := anchor.excerpt_anchor()?; return excerpt.text }
pub fn (anchor Anchor) try_seek_target(snapshot &Snapshot) ?AnchorSeekTarget {
    excerpt := anchor.to_excerpt_anchor(snapshot) or { return AnchorSeekTarget{kind:.empty,owner:snapshot.clone()} }
    return excerpt.try_seek_target(snapshot)
}
pub fn (anchor Anchor) text_anchor_in(buffer &BufferSnapshot, api &NativeApi) TextAnchor {
    match anchor.kind {
        .min { return api.min_for_buffer(buffer.remote_id) }
        .max { return api.max_for_buffer(buffer.remote_id) }
        .excerpt { text := anchor.excerpt.text; assert text.buffer_id == buffer.remote_id; return text }
    }
}
pub fn (anchor Anchor) diff_base_anchor() ?TextAnchor { excerpt := anchor.excerpt_anchor()?; return excerpt.diff_base }
pub fn (anchor Anchor) expect_text_anchor() TextAnchor { excerpt := anchor.excerpt_anchor() or { panic('called Option::unwrap() on a None value') }; return excerpt.text }
pub fn (anchor Anchor) with_diff_base_anchor(diff TextAnchor) Anchor {
    if anchor.kind != .excerpt { return anchor }
    return anchor_from_excerpt(anchor.excerpt.with_diff_base_anchor(diff))
}
pub fn (anchor Anchor) to_offset(snapshot &Snapshot) Offset { return snapshot.inner.get().api.get().summary_for_anchor(snapshot,anchor).offset }
pub fn (anchor Anchor) to_offset_utf16(snapshot &Snapshot) OffsetUtf16 { return snapshot.inner.get().api.get().summary_for_anchor(snapshot,anchor).utf16 }
pub fn (anchor Anchor) to_point(snapshot &Snapshot) Point { return snapshot.inner.get().api.get().summary_for_anchor(snapshot,anchor).point }
pub fn (anchor Anchor) to_point_utf16(snapshot &Snapshot) PointUtf16 { return snapshot.inner.get().api.get().summary_for_anchor(snapshot,anchor).point_utf16 }
pub fn (anchor Anchor) debug(api &NativeApi) string {
    match anchor.kind {
        .min { return 'Anchor::Min' }
        .max { return 'Anchor::Max' }
        .excerpt {
            text := api.text_debug(anchor.excerpt.text)
            diff := if value := anchor.excerpt.diff_base { 'Some(${api.text_debug(value)})' } else { 'None' }
            return 'ExcerptAnchor { text_anchor: ${text}, path: PathKeyIndex(${anchor.excerpt.path}), diff_base_anchor: ${diff} }'
        }
    }
}
pub fn (range AnchorRange) cmp(other AnchorRange, snapshot &Snapshot) Ordering {
    first := range.start.cmp(other.start,snapshot)
    return if first == .equal { other.end.cmp(range.end,snapshot) } else { first }
}
pub fn (range AnchorRange) includes(other AnchorRange, snapshot &Snapshot) bool {
    return range.start.cmp(other.start,snapshot) != .greater && other.end.cmp(range.end,snapshot) != .greater
}
pub fn (range AnchorRange) overlaps(other AnchorRange, snapshot &Snapshot) bool {
    return range.end.cmp(other.start,snapshot) != .less && range.start.cmp(other.end,snapshot) != .greater
}
pub fn (range AnchorRange) to_offset(snapshot &Snapshot) OffsetRange { return OffsetRange{range.start.to_offset(snapshot),range.end.to_offset(snapshot)} }
pub fn (range AnchorRange) to_point(snapshot &Snapshot) PointRange { return PointRange{range.start.to_point(snapshot),range.end.to_point(snapshot)} }
