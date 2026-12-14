// vtest vflags: -ownership
module spliteditorview

fn noop_release(_ u64) {}
fn layout_adapter(style LayoutStyle) !u64 { assert style.absolute && style.width_fraction==1; return 17 }
fn prepaint_adapter(header &Header) ! { assert header.width>=0; assert header.line_height==20 }
fn paint_adapter(header &Header) ! { assert header.clip.width==100 }
fn host() Host { return Host{request_layout:layout_adapter,prepaint:prepaint_adapter,paint:paint_adapter} }
fn test_drag_clamps_resets_and_weak_callback() {
 state:=new_state()
 state.get().on_drag_move(Point{x:-20},Bounds{width:100})
 assert state.get().left_ratio()==f32(0.1)
 state.get().on_drag_move(Point{x:200},Bounds{width:100})
 assert state.get().right_ratio()<f32(0.11)
 handle:=render_resize_handle(&state,0xff)
 assert handle.click(2)
 assert state.get().left_ratio()==f32(0.5)
 view:=new_view(editor_handle(1,noop_release),editor_handle(2,noop_release),Style{},state.clone())
 rendered:=view.render(false,true)
 assert rendered.prepaint_order==[2,1,0]
 rendered.drag(Point{x:30},Bounds{width:100})
 assert state.get().left_ratio()==f32(0.3)
 rendered.drop_target()
}
fn test_header_selection_clip_sticky_push_and_paint_take() {
 element:=new_headers(editor_handle(1,noop_release),editor_handle(2,noop_release),Style{})
 snapshot:=Snapshot{
  scroll_y:3.5,max_row:20,show_headers:true,sticky:Excerpt{id:1,buffer_id:11}
  blocks:[Block{row:4,kind:.buffer_header,height:3,excerpt:Excerpt{id:2,buffer_id:22}},Block{row:5,kind:.excerpt_boundary},Block{row:6,kind:.folded_buffer,height:2,excerpt:Excerpt{id:3,buffer_id:33}}]
  selections:[Selection{id:1,head:Anchor{buffer_id:22,offset:2},buffers:[u64(11),22]},Selection{id:9,head:Anchor{buffer_id:22,offset:8},buffers:[u64(22)]}]
 }
 api:=host()
 assert element.request_layout(&api) or {panic(err)} == 17
 mut state:=element.prepaint(Bounds{width:100,height:100},&snapshot,EditorMetrics{horizontal_scrollbar:true},EditorMetrics{right_margin:5},&api) or {panic(err)}
 assert state.content_bounds.height==88
 assert state.sticky.len==1
 assert state.sticky[0].origin.y==-30
 assert state.sticky[0].width==95
 assert state.non_sticky.len==2
 assert state.non_sticky[0].selected
 assert (state.non_sticky[0].latest_anchor or {panic('anchor')}).offset==8
 assert state.non_sticky[1].folded
 element.paint(mut state,&api) or {panic(err)}
 assert state.sticky.len==0
}
fn test_zero_bounds_and_missing_adapter_are_explicit() {
 element:=new_headers(editor_handle(1,noop_release),editor_handle(2,noop_release),Style{font_unit:.rems,font_size:2})
 api:=Host{}
 snapshot:=Snapshot{}
 state:=element.prepaint(Bounds{width:0,height:20},&snapshot,EditorMetrics{},EditorMetrics{},&api) or {panic(err)}
 assert state.non_sticky.len==0
 assert element.rem_size() or {panic('rem')} == 32
 if _:=element.request_layout(&api) { assert false }
}
