module multibufferanchor
$if track_heap ? {
    #include "@VMODROOT/modules/text/multibufferanchor/ownership_checks/heap_checks.h"
    fn C.zed_cleanup_begin()
    fn C.zed_cleanup_end() int
    fn C.zed_cleanup_allocations() int
}
fn exercise_snapshot_storage() {
    for _ in 0 .. 32 {
        data := snapshot_without_native([PathKey{1},PathKey{2}], [BufferState{PathKey{1},BufferSnapshot{1,10}}], [DiffState{1,BufferSnapshot{2,20}}], [Excerpt{1,0,TextRange{TextAnchor{1,0,.left},TextAnchor{1,10,.right}}}], Point{})
        assert min_anchor().cmp(max_anchor(),&data)==.less
        assert data.excerpt_count()==1 && data.path_count()==2
    }
}
fn test_snapshot_owned_index_tables_are_released() {
    $if track_heap ? { C.zed_cleanup_begin() }
    exercise_snapshot_storage()
    $if track_heap ? {
        allocations := C.zed_cleanup_allocations()
        remaining := C.zed_cleanup_end()
        assert allocations > 0
        assert remaining == 0
    }
}

#include "@VMODROOT/modules/text/multibufferanchor/ownership_checks/native_release.h"
fn C.zed_anchor_native_reset()
fn C.zed_anchor_native_release()
fn C.zed_anchor_native_count() int
struct CountedNative implements Owned, Drop {
    MissingNative
mut:
    storage []u8
}
fn (mut native CountedNative) drop() {
    unsafe { native.storage.free() }
    C.zed_anchor_native_release()
}
fn exercise_native_owner_and_target_lease() {
    C.zed_anchor_native_reset()
    native := CountedNative{storage:[]u8{len:8192,init:7}}
    snapshot := unsafe { snapshot([PathKey{81}],[]BufferState{},[]DiffState{},[]Excerpt{},Point{},native) }
    weak := snapshot.downgrade()
    target := in_buffer(0,TextAnchor{1,12,.left}).seek_target(&snapshot)
    assert snapshot.strong_count()==2
    drop_owned(snapshot)
    assert C.zed_anchor_native_count()==0 && target.path_key().token==81
    drop_owned(target)
    assert C.zed_anchor_native_count()==1 && weak.upgrade()==none
}
fn test_native_owner_and_final_seek_target_release() {
    $if track_heap ? { C.zed_cleanup_begin() }
    exercise_native_owner_and_target_lease()
    $if track_heap ? {
        allocations:=C.zed_cleanup_allocations()
        remaining:=C.zed_cleanup_end()
        assert allocations>0
        assert remaining==0
    }
}
