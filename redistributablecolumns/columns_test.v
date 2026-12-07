module redistributablecolumns

import sync.arc

fn close(a f32, b f32) bool { d := a-b; return d < 0.00001 && d > -0.00001 }
fn behaviors(n int) []TableResizeBehavior { return []TableResizeBehavior{len:n,init:TableResizeBehavior{kind:.resizable}} }
fn test_hidden_widths_preserve_budget_and_absolute_lengths() {
 hidden := [false,true,false]
 fractions := [f32(0.2),0.3,0.5]
 result := redistribute_hidden_fractions(&fractions,&hidden)
 assert close(result[0]+result[2],1)
 assert result[1] == fractions[1]
 widths := [Length{kind:.fraction,value:0.2},Length{kind:.fraction,value:0.3},Length{kind:.pixels,value:40}]
 actual := redistribute_hidden_widths(&widths,&hidden)
 assert close(actual[0].value,0.5)
 assert actual[2].kind == .pixels && actual[2].value == 40
 assert !is_column_hidden(&hidden,9)
}
fn test_resize_propagates_minimum_and_skips_fixed_columns() {
 mut widths := [f32(0.2),0.1,0.3,0.4]
 behavior := [TableResizeBehavior{kind:.resizable},TableResizeBehavior{kind:.resizable},TableResizeBehavior{kind:.fixed},TableResizeBehavior{kind:.minimum,minimum:0.2}]
 left := propagate_resize_diff(0.4,0,mut widths,&behavior,1)
 assert close(left,0.15)
 assert close(widths[0],0.45)
 assert close(widths[1],0.05)
 assert close(widths[2],0.3)
 assert close(widths[3],0.2)
}
fn test_drag_skips_hidden_column_and_preserves_its_width() {
 hidden := [false,true,false]
 resize := behaviors(3)
 first := [f32(0.2),0.3,0.5]
 next := compute_drag_preview(first.clone(),&resize,&hidden,0,0.55,0)
 assert close(next[0],0.385)
 assert close(next[1],0.3)
 assert close(next[2],0.315)
 unchanged := compute_drag_preview(first.clone(),&resize,&hidden,1,0.1,0)
 assert unchanged == first
}
fn test_reset_and_preview_commit_use_initial_units() {
 widths := [Length{kind:.pixels,value:200},Length{kind:.rems,value:10},Length{kind:.fraction,value:0.6}]
 mut state := new(3,widths,behaviors(3))
 state.set_cached_container_width(1000)
 initial := state.preview_fractions(20)
 assert initial == [f32(0.2),0.2,0.6]
 state.on_drag_move(&DragMoveEvent{payload:DraggedColumn{col_idx:0},x:450,bounds:Bounds{left:0,right:1000}},&[]bool{},20)
 assert state.committed[0].kind == .pixels
 state.commit_preview()
 state.reset_column_to_initial_width(0,20)
 assert close(state.committed[0].value,0.2)
 assert state.preview == state.committed
}
fn test_bounds_and_empty_visible_set() {
 assert child_bounds_width(&[]Bounds{}) == none
 width := child_bounds_width(&[Bounds{left:10,right:20},Bounds{left:-5,right:15}]) or { panic('bounds') }
 assert width == 25
 behavior := behaviors(2)
 result := compute_drag_preview([f32(0.5),0.5],&behavior,&[true,true],0,0.4,0)
 assert result == [f32(0.5),0.5]
}
fn host_read(id u64) !ColumnSnapshot {
 assert id == 42
 return ColumnSnapshot{widths:[Length{kind:.fraction,value:0.2},Length{kind:.fraction,value:0.3},Length{kind:.fraction,value:0.5}],behavior:behaviors(3)}
}
fn host_reset(id u64, kind StateKind, index int, rem f32) ! { assert id == 42 && kind == .redistributable && index == 0 && rem == 16 }
fn host_drag(id u64, event DragMoveEvent, hidden []bool, rem f32) ! { assert id == 42 && event.payload.state_id == 42 && hidden == [false,true,false] && rem == 16 }
fn host_cache(id u64, width f32) ! { assert id == 42 && width == 100 }
fn host_commit(id u64) ! { assert id == 42 }
fn host_notify(id u64) { assert id == 42 }
fn host_release(id u64) { assert id == 42 }
fn entity() ColumnsEntity { return ColumnsEntity{owner:arc.new(ColumnsBackend{id:42,read:host_read,reset:host_reset,drag:host_drag,cache_width:host_cache,commit:host_commit,notify:host_notify,release:host_release})} }
fn expired_header() HeaderResizeInfo { owner := entity(); return from_redistributable(&owner) or { panic(err) } }
fn test_shared_callbacks_drag_identity_and_weak_headers() {
 expired := expired_header()
 assert expired.owner.upgrade() == none
 expired.reset_column(0,16)
 owner := entity()
 binding := bind_redistributable_columns(owner.clone(),[false,true,false])
 binding.drag_move(&DragMoveEvent{payload:DraggedColumn{state_id:99}},16) or { panic(err) }
 binding.drag_move(&DragMoveEvent{payload:DraggedColumn{state_id:42}},16) or { panic(err) }
 binding.children_prepainted(&[Bounds{left:10,right:110}]) or { panic(err) }
 binding.drop_column() or { panic(err) }
 layout := render_redistributable_columns_resize_handles(&owner,&[false,true,false]) or { panic(err) }
 assert layout.visible_columns == [0,2]
 assert layout.spacers.len == 2 && layout.dividers.len == 1
 mut divider := render_column_resize_divider(owner.clone(),0,true)
 divider.hover(true)
 assert divider.highlighted
 assert divider.click(2,16) or { panic(err) }
 payload := divider.start_drag() or { panic('drag') }
 assert payload.state_id == 42
 divider.finish_drag() or { panic(err) }
 assert !divider.highlighted
}
