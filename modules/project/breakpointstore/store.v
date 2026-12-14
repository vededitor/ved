// SPDX-License-Identifier: GPL-3.0-or-later
module breakpointstore

pub fn init(mut host Host) {host.register_toggle_handler();host.register_breakpoints_handler()}
pub fn local(worktree_store Entity,buffer_store Entity) BreakpointStore {
 return BreakpointStore{worktree_store:worktree_store,buffer_store:buffer_store}
}
pub fn remote(project_id u64,client Entity,buffer_store Entity,worktree_store Entity) BreakpointStore {
 return BreakpointStore{worktree_store:worktree_store,buffer_store:buffer_store,remote:[RemoteBreakpointStore{client:client,project_id:project_id}]}
}
pub fn (mut store BreakpointStore) shared(project_id u64,client Entity) {store.downstream=[RemoteBreakpointStore{client:client,project_id:project_id}]}
pub fn (mut store BreakpointStore) unshared(mut host Host) {store.downstream=[]RemoteBreakpointStore{};host.notify()}
pub fn new_breakpoints_in_file(path SharedText,buffer Entity,mut host Host) BreakpointsInFile {
 subscription:=host.subscribe_buffer(&buffer,BufferHandler{buffer_id:buffer.id()})
 return BreakpointsInFile{path:path,buffer:buffer,subscription:subscription}
}

fn (store &BreakpointStore) file_index(path &string) int {
 for i in 0..store.files.len {if *store.files[i].path.text()==*path{return i}}
 return -1
}
fn (mut store BreakpointStore) put_file(file BreakpointsInFile) {
 path:=file.path.str()
 index:=store.file_index(&path)
 if index>=0 {store.files[index]=file;return}
 mut insert:=store.files.len
 for i in 0..store.files.len {if *store.files[i].path.text()>path{insert=i;break}}
 store.files.insert(insert,file)
}

pub fn (handler &BufferHandler) handle(kind BufferEventKind,mut store BreakpointStore,mut host Host) {
 mut index:=-1
 for i in 0..store.files.len {if store.files[i].buffer.id()==handler.buffer_id{index=i;break}}
 if index<0{return}
 if kind==.saved {
  if path:=host.buffer_path(&store.files[index].buffer) {host.emit(Event{kind:.breakpoints_updated,paths:[shared_text(path)],reason:.file_saved})}
 } else if kind==.file_handle_changed {
  if host.file_deleted(handler.buffer_id) {
   for i:=store.files.len-1;i>=0;i-- {if store.files[i].buffer.id()==handler.buffer_id{store.files.delete(i)}}
   host.notify()
   return
  }
  if path:=host.buffer_path(&store.files[index].buffer) {
   if store.file_index(&path)>=0{return}
   old:=store.files[index].clone()
   store.files.delete(index)
   store.put_file(BreakpointsInFile{path:shared_text(path),buffer:old.buffer.clone(),subscription:old.subscription.clone(),breakpoints:old.breakpoints.clone()})
   host.notify()
  }
 }
}

pub fn (bp &Breakpoint) to_proto(path &SharedText,position Anchor,states &map[u64]BreakpointSessionState) ProtoBreakpoint {
 _=path
 return ProtoBreakpoint{position:position,state:bp.state.to_int(),message:text_option(&bp.message),condition:text_option(&bp.condition),hit_condition:text_option(&bp.hit_condition),session_state:states.clone()}
}
pub fn from_proto(bp ProtoBreakpoint) Breakpoint {
 return Breakpoint{state:if bp.state==1{.disabled}else{.enabled},message:text_values(bp.message),condition:text_values(bp.condition),hit_condition:text_values(bp.hit_condition)}
}
pub fn (store &BreakpointStore) broadcast(mut host Host) {
 if store.downstream.len==0{return}
 for i in 0..store.files.len {
  host.send_breakpoints(&store.downstream[0].client,store.message_for_file(i,store.downstream[0].project_id)) or {}
 }
}
fn (store &BreakpointStore) message_for_file(index int,project_id u64) BreakpointsForFile {
 mut values:=[]ProtoBreakpoint{}
 for i in 0..store.files[index].breakpoints.len {
  state:=&store.files[index].breakpoints[i]
  values << state.bp.bp.to_proto(&store.files[index].path,state.bp.position,&state.session_state)
 }
 return BreakpointsForFile{project_id:project_id,path:store.files[index].path.str(),breakpoints:values}
}

pub fn (mut store BreakpointStore) update_session_breakpoint(session_id u64,event_id ?u64,verified bool) {
 id:=event_id or {return}
 for f in 0..store.files.len {
  for b in 0..store.files[f].breakpoints.len {
   if state:=store.files[f].breakpoints[b].session_state[session_id] {
    if state.id==id {store.files[f].breakpoints[b].session_state[session_id]=BreakpointSessionState{id:id,verified:verified};return}
   }
  }
 }
}
pub fn (mut store BreakpointStore) mark_breakpoints_verified(session_id u64,path &string,values []PositionState) {
 index:=store.file_index(path)
 if index<0{return}
 for i in 0..values.len {
  for j in 0..store.files[index].breakpoints.len {
   if store.files[index].breakpoints[j].bp.position==values[i].bp.position {
    store.files[index].breakpoints[j].session_state[session_id]=values[i].state
    break
   }
  }
 }
}
pub fn abs_path_from_buffer(buffer &Entity,mut host Host) ?SharedText {
 path:=host.buffer_path(buffer) or {return none}
 return shared_text(path)
}

fn exact_index(file &BreakpointsInFile,bp &BreakpointWithPosition) int {
 for i in 0..file.breakpoints.len {if bp.equals(&file.breakpoints[i].bp){return i}}
 return -1
}
fn position_index(file &BreakpointsInFile,position Anchor) int {
 for i in 0..file.breakpoints.len {if file.breakpoints[i].bp.position==position{return i}}
 return -1
}

pub fn (mut store BreakpointStore) toggle_breakpoint(buffer Entity,incoming BreakpointWithPosition,action BreakpointEditAction,mut host Host) {
 path:=abs_path_from_buffer(&buffer,mut host) or {return}
 path_text:=path.str()
 mut index:=store.file_index(&path_text)
 if index<0 {store.put_file(new_breakpoints_in_file(path.clone(),buffer.clone(),mut host));index=store.file_index(&path_text)}
 mut bp:=incoming
 // Buffers changed for the file, migrate breakpoints to the new buffer
 if store.files[index].buffer.id()!=buffer.id() {
  mut migrated:=[]StatefulBreakpoint{}
  for i in 0..store.files[index].breakpoints.len {
   mut old:=store.files[index].breakpoints[i].clone()
   row:=host.row_for_anchor(&store.files[index].buffer,old.bp.position)
   old.bp.position=host.anchor_for_row(&buffer,row,true)
   migrated << old
  }
  mut file:=new_breakpoints_in_file(path.clone(),buffer.clone(),mut host)
  file.breakpoints=migrated
  store.files[index]=file
 }
 match action.kind {
  .toggle {
   before:=store.files[index].breakpoints.len
   for i:=before-1;i>=0;i-- {if bp.equals(&store.files[index].breakpoints[i].bp){store.files[index].breakpoints.delete(i)}}
   if before==store.files[index].breakpoints.len {
    // We did not remove any breakpoint, hence let's toggle one.
    store.files[index].breakpoints << new_stateful_breakpoint(bp.clone())
   }
  }
  .invert_state {
   found:=exact_index(&store.files[index],&bp)
   if found>=0 {
    store.files[index].breakpoints[found].bp.bp.state=if store.files[index].breakpoints[found].bp.bp.is_enabled(){.disabled}else{.enabled}
   } else {
    bp.bp.state=.disabled
    store.files[index].breakpoints << new_stateful_breakpoint(bp.clone())
   }
  }
  .edit_log_message,.edit_hit_condition,.edit_condition {
   if action.text.len>0 {
    found:=position_index(&store.files[index],bp.position)
    if found>=0 {
     apply_text(mut store.files[index].breakpoints[found].bp.bp,action.kind,action.text.clone())
    } else {
     apply_text(mut bp.bp,action.kind,action.text.clone())
     // We did not remove any breakpoint, hence let's toggle one.
     store.files[index].breakpoints << new_stateful_breakpoint(bp.clone())
    }
   } else if has_text(&bp.bp,action.kind) {
    found:=exact_index(&store.files[index],&bp)
    if found>=0 {store.files[index].breakpoints.delete(found)} else {host.log_error('Failed to find position of breakpoint to delete')}
   }
  }
 }
 if store.files[index].breakpoints.len==0 {store.files.delete(index)}
 if store.remote.len>0 {
  empty:=map[u64]BreakpointSessionState{}
  host.request_toggle(&store.remote[0].client,ToggleBreakpoint{project_id:store.remote[0].project_id,path:path.str(),breakpoint:[bp.bp.to_proto(&path,bp.position,&empty)]})
 } else if store.downstream.len>0 {
  found:=store.file_index(&path_text)
  if found>=0 {
   host.send_breakpoints(&store.downstream[0].client,store.message_for_file(found,store.downstream[0].project_id)) or {}
  } else {host.send_breakpoints(&store.downstream[0].client,BreakpointsForFile{project_id:store.downstream[0].project_id,path:path.str()}) or {}}
 }
 host.emit(Event{kind:.breakpoints_updated,paths:[path],reason:.toggled})
 host.notify()
}
fn apply_text(mut bp Breakpoint,kind EditKind,text string) {
 match kind {.edit_log_message{bp.message=[shared_text(text)]}.edit_condition{bp.condition=[shared_text(text)]}.edit_hit_condition{bp.hit_condition=[shared_text(text)]}else{}}
}
fn has_text(bp &Breakpoint,kind EditKind) bool {
 return match kind {.edit_log_message{bp.message.len>0}.edit_condition{bp.condition.len>0}.edit_hit_condition{bp.hit_condition.len>0}else{false}}
}

pub fn (mut store BreakpointStore) clear_breakpoints(mut host Host) {
 mut paths:=[]SharedText{}
 for i in 0..store.files.len {paths << store.files[i].path.clone()}
 store.files=[]BreakpointsInFile{}
 host.emit(Event{kind:.breakpoints_cleared,paths:paths})
}
pub fn (store &'a BreakpointStore) breakpoints['a](buffer &Entity,range ?AnchorRange,mut host Host) []BorrowedBreakpoint['a] {
 path:=host.buffer_path(buffer) or {return []BorrowedBreakpoint['a]{}}
 index:=store.file_index(&path)
 mut result:=[]BorrowedBreakpoint['a]{}
 if index<0{return result}
 for i in 0..store.files[index].breakpoints.len {
  item:=&store.files[index].breakpoints[i]
  if !host.can_resolve(buffer,item.bp.position){continue}
  if span:=range {if host.compare_anchors(buffer,item.bp.position,span.start)<0 || host.compare_anchors(buffer,item.bp.position,span.end)>0 {continue}}
  mut state:=?BreakpointSessionState(none)
  if store.active_stack_frame.len>0 {state=store.files[index].breakpoints[i].session_state[store.active_stack_frame[0].session_id] or {none}}
  result << BorrowedBreakpoint{bp:&store.files[index].breakpoints[i].bp,session_state:state}
 }
 return result
}
pub fn (store &'a BreakpointStore) active_position['a]() []ActiveBorrow['a] {
 if store.active_stack_frame.len==0{return []ActiveBorrow['a]{}}
 return [ActiveBorrow{value:&store.active_stack_frame[0]}]
}
pub fn (store &BreakpointStore) active_debug_line_pane_id() ?u64 {return store.active_pane}
pub fn (mut store BreakpointStore) set_active_debug_pane_id(id u64) {store.active_pane=id}
pub fn (mut store BreakpointStore) remove_active_position(session_id ?u64,mut host Host) {
 if id:=session_id {
  if store.active_stack_frame.len>0 && store.active_stack_frame[0].session_id==id {store.active_stack_frame=[]ActiveStackFrame{};store.active_pane=none}
 } else {store.active_stack_frame=[]ActiveStackFrame{};store.active_pane=none}
 host.emit(Event{kind:.clear_debug_lines})
 host.notify()
}
pub fn (mut store BreakpointStore) set_active_position(position ActiveStackFrame,mut host Host) {
 if store.active_stack_frame.len>0 && store.active_stack_frame[0].equals(&position) {host.emit(Event{kind:.set_debug_line});return}
 if store.active_stack_frame.len>0 {host.emit(Event{kind:.clear_debug_lines})}
 store.active_stack_frame=[position]
 host.emit(Event{kind:.set_debug_line})
 host.notify()
}

pub fn (store &BreakpointStore) breakpoint_at_row(path &string,row u32,mut host Host) []BreakpointAtRow {
 index:=store.file_index(path)
 if index<0{return []BreakpointAtRow{}}
 for i in 0..store.files[index].breakpoints.len {
  if host.row_for_anchor(&store.files[index].buffer,store.files[index].breakpoints[i].bp.position)==row {
   return [BreakpointAtRow{buffer:store.files[index].buffer.clone(),bp:store.files[index].breakpoints[i].bp.clone()}]
  }
 }
 return []BreakpointAtRow{}
}
pub fn (store &BreakpointStore) breakpoints_from_path(path &SharedText) []BreakpointWithPosition {
 key:=path.str();index:=store.file_index(&key)
 mut values:=[]BreakpointWithPosition{}
 if index>=0 {for i in 0..store.files[index].breakpoints.len {values << store.files[index].breakpoints[i].bp.clone()}}
 return values
}
pub fn (store &BreakpointStore) source_breakpoints_from_path(path &SharedText,mut host Host) []SourceBreakpoint {
 key:=path.str();index:=store.file_index(&key)
 mut values:=[]SourceBreakpoint{}
 if index>=0 {
  for i in 0..store.files[index].breakpoints.len {
   item:=&store.files[index].breakpoints[i].bp
   values << SourceBreakpoint{row:host.row_for_anchor(&store.files[index].buffer,item.position),path:path.clone(),message:item.bp.message.clone(),condition:item.bp.condition.clone(),hit_condition:item.bp.hit_condition.clone(),state:item.bp.state}
  }
 }
 return values
}
pub fn (store &BreakpointStore) all_breakpoints() []BreakpointFile {
 mut result:=[]BreakpointFile{}
 for i in 0..store.files.len {result << BreakpointFile{path:store.files[i].path.clone(),breakpoints:store.breakpoints_from_path(&store.files[i].path)}}
 return result
}
pub fn (store &BreakpointStore) all_source_breakpoints(mut host Host) []SourceFile {
 mut result:=[]SourceFile{}
 for i in 0..store.files.len {result << SourceFile{path:store.files[i].path.clone(),breakpoints:store.source_breakpoints_from_path(&store.files[i].path,mut host)}}
 return result
}
