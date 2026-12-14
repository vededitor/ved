module pathbuilder

$if track_heap ? {
    #include "@VMODROOT/modules/gpui/pathbuilder/ownership_checks/heap_checks.h"
    fn C.zed_cleanup_begin()
    fn C.zed_cleanup_end() int
    fn C.zed_cleanup_allocations() int
}

struct ScopedInputArrays implements Owned, Drop {
mut:
    dashes []f32
    polygon []Point
}

fn (mut inputs ScopedInputArrays) drop() {
    unsafe { inputs.dashes.free(); inputs.polygon.free() }
}

fn exercise_builder_and_shared_curve_lifecycle() {
    inputs := ScopedInputArrays{dashes: [f32(3), 2, 1], polygon: [Point{1, 2}, Point{3, 4}, Point{5, 6}]}
    defer { drop_owned(inputs) }
    mut builder := fill().dash_array(&inputs.dashes)
    for i in 0 .. 64 {
        builder.move_to(Point{f32(i), 1})
        builder.line_to(Point{f32(i), 2})
        builder.add_polygon(&inputs.polygon, true)
    }
    assert builder.raw_path().command_count() == 192
    assert builder.raw_path().polygon_point_count() == 192
    assert builder.dash_values().len == 6
    mut path := path_from_curves([curve_line(Point{1, 2}, Point{3, 4})], .even_odd)
    mut clone := path.clone()
    mut weak := path.downgrade()
    path.drop()
    assert clone.curves().len == 1
    clone.drop()
    assert weak.upgrade() == none
    weak.drop()
}

fn exercise_outline_growth_and_transfer() {
    mut outline := new_outline()
    outline.move_to(Point{1, 1})
    for i in 0 .. 80 { outline.line_to(Point{f32(i+2), f32(i%7)}) }
    curves := outline.into_curves() or { panic(err) }
    assert curves.len == 81
    path := path_from_curves(curves, .non_zero)
    assert path.curves().len == 81 && !path.even_odd()
}

fn test_owned_geometry_buffers_and_shared_curve_storage_are_released() {
    $if track_heap ? { C.zed_cleanup_begin() }
    exercise_builder_and_shared_curve_lifecycle()
    $if track_heap ? {
        allocations := C.zed_cleanup_allocations()
        remaining := C.zed_cleanup_end()
        assert allocations > 0
        assert remaining == 0
    }
    $if track_heap ? { C.zed_cleanup_begin() }
    exercise_outline_growth_and_transfer()
    $if track_heap ? {
        allocations := C.zed_cleanup_allocations()
        remaining := C.zed_cleanup_end()
        assert allocations > 0
        assert remaining == 0
    }
}
