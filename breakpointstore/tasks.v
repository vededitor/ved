// SPDX-License-Identifier: GPL-3.0-or-later
module breakpointstore

pub fn (store &BreakpointStore) handle_breakpoints_for_file(message BreakpointsForFile,mut host Host) !ReceiveTask {
 if message.breakpoints.len==0{return ReceiveTask{completed:true}}
 project_path:=host.resolve_project_path(&store.worktree_store,&message.path) or {return error('Invalid project path')}
 request:=host.begin_open_buffer(&store.buffer_store,project_path)
 return ReceiveTask{request:[request],path:message.path.clone(),breakpoints:message.breakpoints.clone()}
}
pub fn (mut task ReceiveTask) poll(mut store BreakpointStore,mut host Host) !bool {
 if task.completed{return true}
 mut ready:=host.poll_buffer(&task.request[0])!
 if ready.len==0{return false}
 buffer:=ready.pop()
 mut index:=store.file_index(&task.path)
 if index<0 {store.put_file(new_breakpoints_in_file(shared_text(task.path.clone()),buffer.clone(),mut host));index=store.file_index(&task.path)}
 mut states:=[]StatefulBreakpoint{}
 for i in 0..task.breakpoints.len {
  position:=task.breakpoints[i].position or {continue}
  if !position.valid{continue}
  states << StatefulBreakpoint{bp:BreakpointWithPosition{position:position,bp:from_proto(task.breakpoints[i].clone())},session_state:task.breakpoints[i].session_state.clone()}
 }
 store.files[index].breakpoints=states
 host.notify()
 task.request=[]Entity{}
 task.completed=true
 return true
}
pub fn (mut store BreakpointStore) handle_toggle_breakpoint(message ToggleBreakpoint,mut host Host) ! {
 path:=host.resolve_project_path(&store.worktree_store,&message.path) or {return error('Could not resolve provided abs path')}
 buffer:=host.existing_buffer(&store.buffer_store,&path) or {return error('Could not find buffer for a given path')}
 if message.breakpoint.len==0{return error('Breakpoint not present in RPC payload')}
 position:=message.breakpoint[0].position or {return error('Anchor not present in RPC payload')}
 if !position.valid{return error('Anchor deserialization failed')}
 breakpoint:=from_proto(message.breakpoint[0].clone())
 store.toggle_breakpoint(buffer,BreakpointWithPosition{position:position,bp:breakpoint},BreakpointEditAction{kind:.toggle},mut host)
}

pub fn (store &BreakpointStore) with_serialized_breakpoints(files []SourceFile) RestoreTask {
 mut sorted:=files.clone()
 sorted.sort_with_compare(compare_source_files)
 return RestoreTask{worktree_store:store.worktree_store.downgrade(),buffer_store:store.buffer_store.downgrade(),files:sorted,remote:store.remote.len>0}
}
fn compare_source_files(a &SourceFile,b &SourceFile) int {
 return if *a.path.text()<*b.path.text(){-1}else if *a.path.text()>*b.path.text(){1}else{0}
}
pub fn (mut task RestoreTask) poll(mut store BreakpointStore,mut host Host) !bool {
 if task.phase==.done{return true}
 if task.remote{task.phase=.done;return true}
 for task.next<task.files.len {
  if task.files[task.next].breakpoints.len==0{task.next++;continue}
  if task.phase==.worktree {
   if task.request.len==0 {
    owner:=task.worktree_store.upgrade() or {return error('worktree store released')}
    path:=task.files[task.next].path.str()
    task.request=[host.begin_worktree(&owner,&path)]
   }
   ready:=host.poll_worktree(&task.request[0])!
   if ready.len==0{return false}
   task.resolved=ready
   task.request=[]Entity{}
   task.phase=.buffer
  }
  if task.phase==.buffer {
   if task.request.len==0 {
    owner:=task.buffer_store.upgrade() or {return error('buffer store released')}
    task.request=[host.begin_open_in_worktree(&owner,&task.resolved[0].worktree,task.resolved[0].relative_path.clone())]
   }
   mut ready:=host.poll_buffer(&task.request[0]) or {
    host.log_error('Todo: Serialized breakpoints which do not have buffer (yet)')
    task.request=[]Entity{}
    task.resolved=[]WorktreeResult{}
    task.phase=.worktree
    task.next++
    continue
   }
   if ready.len==0{return false}
   buffer:=ready.pop()
   mut file:=new_breakpoints_in_file(task.files[task.next].path.clone(),buffer.clone(),mut host)
   for i in 0..task.files[task.next].breakpoints.len {
    bp:=&task.files[task.next].breakpoints[i]
    if bp.row>host.max_row(&buffer){host.log_error("skipping a deserialized breakpoint that's out of range");continue}
    file.breakpoints << new_stateful_breakpoint(BreakpointWithPosition{position:host.anchor_for_row(&buffer,bp.row,false),bp:Breakpoint{message:bp.message.clone(),condition:bp.condition.clone(),hit_condition:bp.hit_condition.clone(),state:bp.state}})
   }
   task.result << file
   task.request=[]Entity{}
   task.resolved=[]WorktreeResult{}
   task.phase=.worktree
   task.next++
  }
 }
 store.files=task.result
 task.result=[]BreakpointsInFile{}
 host.notify()
 task.phase=.done
 return true
}
