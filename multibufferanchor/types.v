// SPDX-License-Identifier: GPL-3.0-or-later
module multibufferanchor

import sync.arc

pub enum Ordering { less equal greater }
pub enum Bias { left right }
pub enum AnchorKind { min excerpt max }
pub enum TargetKind { missing excerpt empty }
pub struct Point { pub: row u32 column u32 }
pub struct PointUtf16 { pub: row u32 column u32 }
pub struct Offset { pub: value u64 }
pub struct OffsetUtf16 { pub: value u64 }
pub struct Summary { pub: offset Offset utf16 OffsetUtf16 point Point point_utf16 PointUtf16 }

// Tokens identify sibling values retained by the owned NativeApi payload.
// They are never cast to pointers or dereferenced by this module.
pub struct PathKey { pub: token u64 }
pub struct BufferSnapshot { pub: remote_id u64 token u64 }
pub struct TextAnchor { pub: buffer_id u64 token u64 bias Bias }
pub struct BufferState { pub: path_key PathKey buffer BufferSnapshot }
pub struct DiffState { pub: buffer_id u64 base_text BufferSnapshot }
pub struct TextRange { pub: start TextAnchor end TextAnchor }
pub struct Excerpt { pub: buffer_id u64 path_key_index u64 context TextRange }
pub struct ExcerptAnchor { pub: text TextAnchor path u64 diff_base ?TextAnchor }
pub struct Anchor { pub: kind AnchorKind excerpt ExcerptAnchor }
pub struct AnchorRange { pub: start Anchor end Anchor }
pub struct OffsetRange { pub: start Offset end Offset }
pub struct PointRange { pub: start Point end Point }

pub struct SnapshotState implements Owned, Drop {
mut:
    api arc.Arc[NativeApi]
    paths []PathKey
    buffers []BufferState
    diffs []DiffState
    excerpts []Excerpt
    max_point Point
}
fn (mut data SnapshotState) drop() {
    data.api.drop()
    unsafe { data.paths.free() data.buffers.free() data.diffs.free() data.excerpts.free() }
}
pub struct Snapshot implements Owned, Drop { mut: inner arc.Arc[SnapshotState] }
fn (mut snapshot Snapshot) drop() { snapshot.inner.drop() }
pub fn (snapshot &Snapshot) clone() Snapshot { return Snapshot{inner:snapshot.inner.clone()} }
pub fn (snapshot &Snapshot) downgrade() arc.Weak[SnapshotState] { return snapshot.inner.downgrade() }
pub fn (snapshot &Snapshot) strong_count() u64 { return snapshot.inner.strong_count() }

// The erased payload must own every native snapshot identified by the tokens,
// contain no borrowed local references, and release its resources in Drop.
// NativeApi calls are synchronous. Interface erasure currently loses borrowed
// field provenance, so admission is deliberately unsafe; source-local lifetimes
// are never admitted through this boundary.
@[unsafe]
pub fn snapshot(paths []PathKey, buffers []BufferState, diffs []DiffState, excerpts []Excerpt, max_point Point, api NativeApi) Snapshot {
    return Snapshot{inner:arc.new(SnapshotState{paths:paths,buffers:buffers,diffs:diffs,excerpts:excerpts,max_point:max_point,api:arc.new(api)})}
}
pub fn snapshot_without_native(paths []PathKey, buffers []BufferState, diffs []DiffState, excerpts []Excerpt, max_point Point) Snapshot {
    return unsafe { snapshot(paths,buffers,diffs,excerpts,max_point,MissingNative{}) }
}
pub fn (data &Snapshot) excerpt_count() int { return data.inner.get().excerpts.len }
pub fn (data &Snapshot) excerpt_at(index int) Excerpt { return data.inner.get().excerpts[index] }
pub fn (data &Snapshot) path_count() int { return data.inner.get().paths.len }

// Rust's borrowed seek target becomes an owned immutable snapshot lease. It
// retains exactly the same path/native snapshot without copying their contents.
// Named-lifetime accessors borrow the lease's actual Drop owner. This also keeps
// an escaped target safe on V versions that accept aggregate borrow returns.
pub struct AnchorSeekTarget implements Owned, Drop {
mut:
    owner Snapshot
    path_index u64
    buffer_index int
pub:
    kind TargetKind
    path_key_index u64
    anchor TextAnchor
    buffer_id u64
}
fn (mut target AnchorSeekTarget) drop() { target.owner.drop() }
pub fn (target &'a AnchorSeekTarget) path_key['a]() &'a PathKey {
    assert target.kind != .empty
    return &target.owner.inner.get().paths[int(target.path_index)]
}
pub fn (target &'a AnchorSeekTarget) buffer_snapshot['a]() &'a BufferSnapshot {
    assert target.kind == .excerpt
    return &target.owner.inner.get().buffers[target.buffer_index].buffer
}

// Cursor traversal, native text anchors, and dimensions belong to sibling
// modules. Calls are synchronous and retain none of the borrowed arguments.
pub interface NativeApi {
    path_cmp(left &PathKey, right &PathKey) Ordering
    path_equal(left &PathKey, right &PathKey) bool
    path_debug(key &PathKey) string
    text_debug(anchor TextAnchor) string
    text_cmp(left TextAnchor, right TextAnchor, buffer &BufferSnapshot) Ordering
    can_resolve(anchor TextAnchor, buffer &BufferSnapshot) bool
    text_is_valid(anchor TextAnchor, buffer &BufferSnapshot) bool
    text_bias(anchor TextAnchor, bias Bias, buffer &BufferSnapshot) TextAnchor
    seek_excerpt(data &Snapshot, request SeekRequest, bias Bias) ?int
    summary_for_anchor(data &Snapshot, anchor Anchor) Summary
    anchor_before(data &Snapshot, point Point) Anchor
    anchor_after(data &Snapshot, point Point) Anchor
    min_for_buffer(buffer_id u64) TextAnchor
    max_for_buffer(buffer_id u64) TextAnchor
    opaque_id(anchor TextAnchor) [20]u8
}
pub struct SeekRequest { pub: kind TargetKind path_key PathKey path_key_index u64 anchor TextAnchor buffer_id u64 buffer BufferSnapshot }
pub interface Dimension[T] { summary(data &Snapshot, api &NativeApi, anchor Anchor) T }
pub struct MissingNative {}
fn (_ &MissingNative) path_cmp(_ &PathKey, _ &PathKey) Ordering { panic('PathKey ordering adapter unavailable') }
fn (_ &MissingNative) path_equal(_ &PathKey, _ &PathKey) bool { panic('PathKey equality adapter unavailable') }
fn (_ &MissingNative) path_debug(_ &PathKey) string { panic('PathKey formatter unavailable') }
fn (_ &MissingNative) text_debug(_ TextAnchor) string { panic('text anchor formatter unavailable') }
fn (_ &MissingNative) text_cmp(_ TextAnchor, _ TextAnchor, _ &BufferSnapshot) Ordering { panic('text anchor comparison unavailable') }
fn (_ &MissingNative) can_resolve(_ TextAnchor, _ &BufferSnapshot) bool { panic('text anchor resolution unavailable') }
fn (_ &MissingNative) text_is_valid(_ TextAnchor, _ &BufferSnapshot) bool { panic('text anchor validity unavailable') }
fn (_ &MissingNative) text_bias(_ TextAnchor, _ Bias, _ &BufferSnapshot) TextAnchor { panic('text anchor bias adapter unavailable') }
fn (_ &MissingNative) seek_excerpt(_ &Snapshot, _ SeekRequest, _ Bias) ?int { panic('excerpt sum-tree cursor unavailable') }
fn (_ &MissingNative) summary_for_anchor(_ &Snapshot, _ Anchor) Summary { panic('multibuffer dimensions unavailable') }
fn (_ &MissingNative) anchor_before(_ &Snapshot, _ Point) Anchor { panic('anchor_before adapter unavailable') }
fn (_ &MissingNative) anchor_after(_ &Snapshot, _ Point) Anchor { panic('anchor_after adapter unavailable') }
fn (_ &MissingNative) min_for_buffer(_ u64) TextAnchor { panic('minimum native text anchor unavailable') }
fn (_ &MissingNative) max_for_buffer(_ u64) TextAnchor { panic('maximum native text anchor unavailable') }
fn (_ &MissingNative) opaque_id(_ TextAnchor) [20]u8 { panic('native anchor opaque identifier unavailable') }

fn (snapshot &'a Snapshot) path['a](index u64) ?&'a PathKey {
    if index >= u64(snapshot.inner.get().paths.len) { return none }
    return &snapshot.inner.get().paths[int(index)]
}
fn (snapshot &'a Snapshot) buffer_for_id['a](id u64) ?&'a BufferSnapshot {
    for i in 0 .. snapshot.inner.get().buffers.len {
        if snapshot.inner.get().buffers[i].buffer.remote_id == id { return &snapshot.inner.get().buffers[i].buffer }
    }
    return none
}
fn (snapshot &'a Snapshot) state_for_path['a](id u64, path &PathKey) ?&'a BufferState {
    for i in 0 .. snapshot.inner.get().buffers.len {
        state := &snapshot.inner.get().buffers[i]
        if state.buffer.remote_id == id && snapshot.inner.get().api.get().path_equal(&state.path_key, path) { return &snapshot.inner.get().buffers[i] }
    }
    return none
}
fn (snapshot &'a Snapshot) diff['a](id u64) ?&'a BufferSnapshot {
    for i in 0 .. snapshot.inner.get().diffs.len {
        if snapshot.inner.get().diffs[i].buffer_id == id { return &snapshot.inner.get().diffs[i].base_text }
    }
    return none
}
fn compare_u64(left u64, right u64) Ordering {
    return if left < right { Ordering.less } else if left > right { Ordering.greater } else { Ordering.equal }
}
