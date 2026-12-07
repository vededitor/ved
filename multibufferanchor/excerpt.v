// SPDX-License-Identifier: GPL-3.0-or-later
module multibufferanchor

pub fn (anchor ExcerptAnchor) buffer_id() u64 { return anchor.text.buffer_id }
pub fn (anchor ExcerptAnchor) text_anchor() TextAnchor { return anchor.text }
pub fn (anchor ExcerptAnchor) with_diff_base_anchor(diff_base TextAnchor) ExcerptAnchor {
    return ExcerptAnchor{...anchor,diff_base:diff_base}
}
pub fn excerpt_in_buffer(path u64, text TextAnchor) ExcerptAnchor { return ExcerptAnchor{text:text,path:path} }
pub fn anchor_from_excerpt(anchor ExcerptAnchor) Anchor { return Anchor{kind:.excerpt,excerpt:anchor} }

pub fn (anchor ExcerptAnchor) cmp(other ExcerptAnchor, snapshot &Snapshot) Ordering {
    own_path := snapshot.path(anchor.path) or { panic("anchor's path was never added to multibuffer") }
    other_path := snapshot.path(other.path) or { panic("anchor's path was never added to multibuffer") }
    path_order := snapshot.inner.get().api.get().path_cmp(own_path,other_path)
    if path_order != .equal { return path_order }
    // in the case that you removed the buffer containing self,
    // and added the buffer containing other with the same path key
    // (ordering is arbitrary but consistent)
    if anchor.text.buffer_id != other.text.buffer_id { return compare_u64(anchor.text.buffer_id,other.text.buffer_id) }
    // two anchors into the same buffer at the same path
    state := snapshot.state_for_path(anchor.text.buffer_id,own_path) or {
        // buffer no longer exists at the original path (which may have been reused for a different buffer),
        // so no way to compare the anchors
        return .equal
    }
    // two anchors into the same buffer at the same path that still exists at that path in the multibuffer
    text_order := snapshot.inner.get().api.get().text_cmp(anchor.text,other.text,&state.buffer)
    if text_order != .equal { return text_order }
    if anchor.diff_base != none || other.diff_base != none {
        if base := snapshot.diff(anchor.text.buffer_id) {
            if own_diff := anchor.diff_base {
                if other_diff := other.diff_base {
                    if snapshot.inner.get().api.get().can_resolve(own_diff,base) && snapshot.inner.get().api.get().can_resolve(other_diff,base) {
                        return snapshot.inner.get().api.get().text_cmp(own_diff,other_diff,base)
                    }
                    return compare_u64(own_diff.buffer_id,other_diff.buffer_id)
                }
                return if other.text.bias == .left { Ordering.greater } else { Ordering.less }
            }
            if other.diff_base != none {
                return if anchor.text.bias == .left { Ordering.less } else { Ordering.greater }
            }
        }
    }
    return .equal
}
fn (anchor ExcerptAnchor) with_bias(snapshot &Snapshot, bias Bias) ExcerptAnchor {
    if anchor.text.bias == bias { return anchor }
    buffer := snapshot.buffer_for_id(anchor.text.buffer_id) or { return anchor }
    mut result := excerpt_in_buffer(anchor.path,snapshot.inner.get().api.get().text_bias(anchor.text,bias,buffer))
    if diff_anchor := anchor.diff_base {
        if base := snapshot.diff(anchor.text.buffer_id) {
            if snapshot.inner.get().api.get().can_resolve(diff_anchor,base) { return result.with_diff_base_anchor(snapshot.inner.get().api.get().text_bias(diff_anchor,bias,base)) }
        }
        result = result.with_diff_base_anchor(diff_anchor)
    }
    return result
}
pub fn (anchor ExcerptAnchor) bias_left(snapshot &Snapshot) ExcerptAnchor { return anchor.with_bias(snapshot,.left) }
pub fn (anchor ExcerptAnchor) bias_right(snapshot &Snapshot) ExcerptAnchor { return anchor.with_bias(snapshot,.right) }

pub fn (anchor ExcerptAnchor) is_valid(snapshot &Snapshot) bool {
    target := anchor.try_seek_target(snapshot) or { return false }
    buffer := snapshot.buffer_for_id(anchor.buffer_id()) or { return false }
    // Early check to avoid invalid comparisons when seeking
    if !snapshot.inner.get().api.get().can_resolve(anchor.text,buffer) { return false }
    index := snapshot.inner.get().api.get().seek_excerpt(snapshot,target.request(),.left) or { return false }
    assert index >= 0 && index < snapshot.inner.get().excerpts.len
    excerpt := snapshot.inner.get().excerpts[index]
    if excerpt.buffer_id != buffer.remote_id { return false }
    valid := anchor.text == excerpt.context.start || anchor.text == excerpt.context.end || snapshot.inner.get().api.get().text_is_valid(anchor.text,buffer)
    return valid && snapshot.inner.get().api.get().text_cmp(excerpt.context.start,anchor.text,buffer) != .greater && snapshot.inner.get().api.get().text_cmp(excerpt.context.end,anchor.text,buffer) != .less
}
pub fn (anchor ExcerptAnchor) seek_target(snapshot &Snapshot) AnchorSeekTarget {
    return anchor.try_seek_target(snapshot) or { panic('anchor is from different multi-buffer') }
}
pub fn (anchor ExcerptAnchor) try_seek_target(snapshot &Snapshot) ?AnchorSeekTarget { return snapshot.target_for_excerpt(anchor) }
pub fn (snapshot &Snapshot) target_for_excerpt(anchor ExcerptAnchor) ?AnchorSeekTarget {
    path := snapshot.path(anchor.path) or { return none }
    mut index := -1
    for i in 0 .. snapshot.inner.get().buffers.len {
        state := &snapshot.inner.get().buffers[i]
        if state.buffer.remote_id == anchor.buffer_id() && snapshot.inner.get().api.get().path_equal(&state.path_key,path) { index=i; break }
    }
    if index < 0 { return AnchorSeekTarget{kind:.missing,path_index:anchor.path,buffer_id:anchor.buffer_id(),owner:snapshot.clone()} }
    return AnchorSeekTarget{kind:.excerpt,path_index:anchor.path,path_key_index:anchor.path,anchor:anchor.text,buffer_index:index,owner:snapshot.clone()}
}
fn (target &AnchorSeekTarget) request() SeekRequest {
    mut result := SeekRequest{kind:target.kind,path_key_index:target.path_key_index,anchor:target.anchor,buffer_id:target.buffer_id}
    if target.kind != .empty { result = SeekRequest{...result,path_key:*target.path_key()} }
    if target.kind == .excerpt { result = SeekRequest{...result,buffer:*target.buffer_snapshot()} }
    return result
}
pub fn (target &AnchorSeekTarget) debug() string {
    api:=target.owner.inner.get().api.get()
    match target.kind {
        .empty { return 'Empty' }
        .missing { return 'Missing { path_key: ${api.path_debug(target.path_key())}, buffer_id: ${target.buffer_id} }' }
        .excerpt { return 'Excerpt { path_key: ${api.path_debug(target.path_key())}, anchor: ${api.text_debug(target.anchor)} }' }
    }
}
pub fn (anchor ExcerptAnchor) to_offset(snapshot &Snapshot) Offset { return anchor_from_excerpt(anchor).to_offset(snapshot) }
pub fn (anchor ExcerptAnchor) to_offset_utf16(snapshot &Snapshot) OffsetUtf16 { return anchor_from_excerpt(anchor).to_offset_utf16(snapshot) }
pub fn (anchor ExcerptAnchor) to_point(snapshot &Snapshot) Point { return anchor_from_excerpt(anchor).to_point(snapshot) }
pub fn (anchor ExcerptAnchor) to_point_utf16(snapshot &Snapshot) PointUtf16 { return anchor_from_excerpt(anchor).to_point_utf16(snapshot) }
