// vtest vflags: -ownership
module breakpointstore

fn release_mock(id u64) {assert id>0}
fn mock_entity(id u64) Entity {return entity(id,release_mock)}
struct MockHost {
mut:
 paths map[u64]string
 events []EventKind
 sent []BreakpointsForFile
 toggled []ToggleBreakpoint
 errors []string
 notifications int
 deleted bool
 pending bool
 open_error bool
 valid_path bool = true
 maxrow u32 = 20
 open_buffer_id u64 = 3
}
fn (mut host MockHost) register_toggle_handler() {}
fn (mut host MockHost) register_breakpoints_handler() {}
fn (mut host MockHost) subscribe_buffer(buffer &Entity,handler BufferHandler) Entity {assert buffer.id()==handler.buffer_id;return mock_entity(99)}
fn (mut host MockHost) buffer_path(buffer &Entity) ?string {return host.paths[buffer.id()] or {none}}
fn (mut host MockHost) file_deleted(id u64) bool {_=id;return host.deleted}
fn (mut host MockHost) resolve_project_path(store &Entity,path &string) ?string {assert store.id()>0;if !host.valid_path{return none};return path.clone()}
fn (mut host MockHost) existing_buffer(store &Entity,path &string) ?Entity {assert store.id()>0;for id,value in host.paths {if value==*path{return mock_entity(id)}};return none}
fn (mut host MockHost) begin_open_buffer(store &Entity,path string) Entity {assert store.id()>0;_=path;return mock_entity(41)}
fn (mut host MockHost) begin_open_in_worktree(store &Entity,worktree &Entity,path string) Entity {assert store.id()>0 && worktree.id()>0;_=path;return mock_entity(41)}
fn (mut host MockHost) poll_buffer(request &Entity) ![]Entity {assert request.id()>0;if host.pending{return []Entity{}};if host.open_error{return error('cannot open')};return [mock_entity(host.open_buffer_id)]}
fn (mut host MockHost) begin_worktree(store &Entity,path &string) Entity {assert store.id()>0 && path.len>0;return mock_entity(40)}
fn (mut host MockHost) poll_worktree(request &Entity) ![]WorktreeResult {assert request.id()>0;if host.pending{return []WorktreeResult{}};return [WorktreeResult{worktree:mock_entity(42),relative_path:'main.v'}]}
fn (mut host MockHost) can_resolve(buffer &Entity,anchor Anchor) bool {return anchor.valid && anchor.buffer_id==buffer.id()}
fn (mut host MockHost) compare_anchors(buffer &Entity,a Anchor,b Anchor) int {assert buffer.id()>0;return if a.offset<b.offset{-1}else if a.offset>b.offset{1}else{0}}
fn (mut host MockHost) row_for_anchor(buffer &Entity,anchor Anchor) u32 {assert buffer.id()>0;return u32(anchor.offset)}
fn (mut host MockHost) anchor_for_row(buffer &Entity,row u32,clip bool) Anchor {return Anchor{buffer_id:buffer.id(),offset:if clip&&row>host.maxrow{host.maxrow}else{row}}}
fn (mut host MockHost) max_row(buffer &Entity) u32 {assert buffer.id()>0;return host.maxrow}
fn (mut host MockHost) emit(event Event) {host.events<<event.kind}
fn (mut host MockHost) notify() {host.notifications++}
fn (mut host MockHost) send_breakpoints(client &Entity,message BreakpointsForFile) ! {assert client.id()>0;host.sent<<message}
fn (mut host MockHost) request_toggle(client &Entity,message ToggleBreakpoint) {assert client.id()>0;host.toggled<<message}
fn (mut host MockHost) log_error(message string) {host.errors<<message}
fn point(buffer u64,row u64) BreakpointWithPosition {return BreakpointWithPosition{position:Anchor{buffer_id:buffer,offset:row},bp:new_standard()}}
fn fresh_store() BreakpointStore {return local(mock_entity(1),mock_entity(2))}

fn test_toggle_invert_and_clear() {
 mut host:=MockHost{paths:{u64(3):'/a.v'}}
 mut store:=fresh_store()
 store.toggle_breakpoint(mock_entity(3),point(3,4),BreakpointEditAction{kind:.toggle},mut host)
 assert store.files[0].breakpoints.len==1
 store.toggle_breakpoint(mock_entity(3),point(3,4),BreakpointEditAction{kind:.toggle},mut host)
 assert store.files.len==0
 store.toggle_breakpoint(mock_entity(3),point(3,4),BreakpointEditAction{kind:.invert_state},mut host)
 assert store.files[0].breakpoints[0].bp.bp.is_disabled()
 existing:=store.files[0].breakpoints[0].bp.clone()
 store.toggle_breakpoint(mock_entity(3),existing,BreakpointEditAction{kind:.invert_state},mut host)
 assert store.files[0].breakpoints[0].bp.bp.is_enabled()
 store.clear_breakpoints(mut host)
 assert store.files.len==0 && host.events.last()==.breakpoints_cleared
}
fn test_text_edits_update_by_position_and_empty_removes() {
 for kind in [EditKind.edit_log_message,.edit_condition,.edit_hit_condition] {
  mut host:=MockHost{paths:{u64(3):'/a.v'}}
  mut store:=fresh_store()
  store.toggle_breakpoint(mock_entity(3),point(3,4),BreakpointEditAction{kind:kind,text:'first'},mut host)
  store.toggle_breakpoint(mock_entity(3),point(3,4),BreakpointEditAction{kind:kind,text:'second'},mut host)
  assert store.files[0].breakpoints.len==1
  existing:=store.files[0].breakpoints[0].bp.clone()
  assert has_text(&existing.bp,kind)
  store.toggle_breakpoint(mock_entity(3),existing,BreakpointEditAction{kind:kind},mut host)
  assert store.files.len==0
 }
}
fn test_migration_preserves_session_state_and_clips_rows() {
 mut host:=MockHost{paths:{u64(3):'/a.v',u64(4):'/a.v'},maxrow:5}
 mut store:=fresh_store()
 store.toggle_breakpoint(mock_entity(3),point(3,9),BreakpointEditAction{kind:.toggle},mut host)
 path:='/a.v'
 store.mark_breakpoints_verified(7,&path,[PositionState{bp:point(3,9),state:BreakpointSessionState{id:12,verified:true}}])
 store.toggle_breakpoint(mock_entity(4),point(4,2),BreakpointEditAction{kind:.toggle},mut host)
 assert store.files[0].buffer.id()==4
 assert store.files[0].breakpoints[0].bp.position.offset==5
 assert store.files[0].breakpoints[0].session_state[7].id==12
 store.update_session_breakpoint(7,u64(12),false)
 assert !store.files[0].breakpoints[0].session_state[7].verified
}
fn test_sorted_files_broadcast_and_empty_update() {
 mut host:=MockHost{paths:{u64(3):'/z.v',u64(4):'/a.v'}}
 mut store:=fresh_store()
 store.shared(90,mock_entity(90))
 store.toggle_breakpoint(mock_entity(3),point(3,1),BreakpointEditAction{},mut host)
 store.toggle_breakpoint(mock_entity(4),point(4,1),BreakpointEditAction{},mut host)
 assert store.files[0].path.str()=='/a.v'
 store.broadcast(mut host)
 assert host.sent.len==4 && host.sent[2].path=='/a.v'
 store.toggle_breakpoint(mock_entity(4),point(4,1),BreakpointEditAction{},mut host)
 assert host.sent.last().breakpoints.len==0
 store.unshared(mut host)
 assert store.downstream.len==0
}
fn test_remote_toggle_uses_owned_request() {
 mut host:=MockHost{paths:{u64(3):'/a.v'}}
 mut store:=remote(15,mock_entity(15),mock_entity(2),mock_entity(1))
 store.toggle_breakpoint(mock_entity(3),point(3,1),BreakpointEditAction{},mut host)
 assert host.toggled.len==1 && host.toggled[0].project_id==15
}
fn test_buffer_saved_renamed_and_deleted_callbacks() {
 mut host:=MockHost{paths:{u64(3):'/a.v'}}
 mut store:=fresh_store()
 store.toggle_breakpoint(mock_entity(3),point(3,1),BreakpointEditAction{},mut host)
 handler:=BufferHandler{buffer_id:3}
 handler.handle(.saved,mut store,mut host)
 assert host.events.last()==.breakpoints_updated
 host.paths[3]='/renamed.v'
 handler.handle(.file_handle_changed,mut store,mut host)
 assert store.files[0].path.str()=='/renamed.v'
 host.deleted=true
 handler.handle(.file_handle_changed,mut store,mut host)
 assert store.files.len==0
}
fn test_active_frame_repeat_and_session_filtered_clear() {
 mut host:=MockHost{}
 mut store:=fresh_store()
 frame:=ActiveStackFrame{session_id:1,thread_id:2,stack_frame_id:3,path:shared_text('/a.v'),position:Anchor{}}
 store.set_active_position(frame.clone(),mut host)
 store.set_active_debug_pane_id(9)
 store.set_active_position(frame.clone(),mut host)
 assert host.notifications==1 && host.events.len==2
 store.remove_active_position(u64(2),mut host)
 assert store.active_position().len==1 && (store.active_debug_line_pane_id() or {0})==9
 store.remove_active_position(u64(1),mut host)
 assert store.active_position().len==0 && store.active_debug_line_pane_id()==none
}
fn test_borrowed_range_filter_and_active_session_state() {
 mut host:=MockHost{paths:{u64(3):'/a.v'}}
 mut store:=fresh_store()
 store.toggle_breakpoint(mock_entity(3),point(3,1),BreakpointEditAction{},mut host)
 store.toggle_breakpoint(mock_entity(3),point(3,4),BreakpointEditAction{},mut host)
 path:='/a.v'
 store.mark_breakpoints_verified(7,&path,[PositionState{bp:point(3,4),state:BreakpointSessionState{id:55,verified:true}}])
 store.set_active_position(ActiveStackFrame{session_id:7,path:shared_text('/a.v'),position:Anchor{}},mut host)
 buffer:=mock_entity(3)
 view:=store.breakpoints(&buffer,AnchorRange{start:Anchor{offset:4},end:Anchor{offset:4}},mut host)
 assert view.len==1 && view[0].bp.position.offset==4
 assert (view[0].session_state or {BreakpointSessionState{}}).id==55
}
fn test_source_breakpoint_serialization_roundtrip() {
 message:='hello'
 bp:=new_log(&message)
 path:=shared_text('/a.v')
 states:={u64(1):BreakpointSessionState{id:7,verified:true}}
 proto:=bp.to_proto(&path,Anchor{offset:5},&states)
 restored:=from_proto(proto)
 assert restored.message[0].str()=='hello' && restored.is_enabled()
 fallback:=from_proto(ProtoBreakpoint{state:45})
 assert fallback.is_enabled()
 dap:=source_to_dap(SourceBreakpoint{row:9,path:path.clone(),message:bp.message.clone(),state:.enabled})
 assert dap.line==10 && (dap.log_message or {''})=='hello'
}
fn test_row_lookup_and_all_sources() {
 mut host:=MockHost{paths:{u64(3):'/a.v'}}
 mut store:=fresh_store()
 store.toggle_breakpoint(mock_entity(3),point(3,4),BreakpointEditAction{},mut host)
 path:='/a.v'
 found:=store.breakpoint_at_row(&path,4,mut host)
 assert found.len==1 && found[0].buffer.id()==3
 assert store.all_breakpoints()[0].breakpoints.len==1
 assert store.all_source_breakpoints(mut host)[0].breakpoints[0].row==4
}
fn test_received_breakpoints_wait_and_skip_invalid_anchors() {
 mut host:=MockHost{paths:{u64(3):'/a.v'},pending:true}
 mut store:=fresh_store()
 mut task:=store.handle_breakpoints_for_file(BreakpointsForFile{path:'/a.v',breakpoints:[ProtoBreakpoint{position:Anchor{buffer_id:3,offset:2}},ProtoBreakpoint{position:Anchor{valid:false}},ProtoBreakpoint{}]},mut host) or {panic(err)}
 assert !(task.poll(mut store,mut host) or {panic(err)})
 host.pending=false
 assert task.poll(mut store,mut host) or {panic(err)}
 assert store.files[0].breakpoints.len==1
 mut empty:=store.handle_breakpoints_for_file(BreakpointsForFile{path:'/a.v'},mut host) or {panic(err)}
 assert empty.poll(mut store,mut host) or {panic(err)}
 assert store.files[0].breakpoints.len==1
}
fn test_toggle_rpc_validates_anchor() {
 mut host:=MockHost{paths:{u64(3):'/a.v'}}
 mut store:=fresh_store()
 store.handle_toggle_breakpoint(ToggleBreakpoint{path:'/a.v',breakpoint:[ProtoBreakpoint{position:Anchor{valid:false}}]},mut host) or {assert err.msg()=='Anchor deserialization failed';return}
 assert false
}
fn test_restore_waits_filters_out_of_range_and_replaces() {
 mut host:=MockHost{paths:{u64(3):'/a.v'},pending:true,maxrow:5}
 mut store:=fresh_store()
 path:=shared_text('/a.v')
 mut task:=store.with_serialized_breakpoints([SourceFile{path:path.clone(),breakpoints:[SourceBreakpoint{path:path.clone(),row:4},SourceBreakpoint{path:path.clone(),row:9}]}])
 assert !(task.poll(mut store,mut host) or {panic(err)})
 host.pending=false
 assert task.poll(mut store,mut host) or {panic(err)}
 assert store.files[0].breakpoints.len==1 && store.files[0].breakpoints[0].bp.position.offset==4
 assert host.errors==["skipping a deserialized breakpoint that's out of range"]
}
fn test_remote_restore_is_noop() {
 mut host:=MockHost{}
 mut store:=remote(15,mock_entity(15),mock_entity(2),mock_entity(1))
 mut task:=store.with_serialized_breakpoints([]SourceFile{})
 assert task.poll(mut store,mut host) or {panic(err)}
 assert host.notifications==0
}
