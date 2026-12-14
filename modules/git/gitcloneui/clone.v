// SPDX-License-Identifier: GPL-3.0-or-later
module gitcloneui

import os
import sync.arc

pub struct WorkspaceToken {pub: id u64}
pub interface SuccessCallback {
 call(u64,u64)
}
pub struct CloneRequest {
pub:
 url arc.Arc[string]
 workspace arc.Weak[WorkspaceToken]
 window_id u64
 on_success arc.Arc[SuccessCallback]
}
pub struct DestinationPrompt {
pub:
 files bool
 directories bool=true
 multiple bool
 prompt string='Select as Repository Destination'
}
pub enum OpenChoice {add_to_project new_project cancelled}
// Native FS and workspace services. The host awaits the destination prompt,
// clone and creation tasks on the appropriate executor. It resolves the
// weak workspace on the foreground thread before performing UI updates.
pub interface Host {
mut:
 prompt_for_paths(DestinationPrompt) ![]string
 git_clone(u64,&string,&string) !
 show_error_toast(u64,string)
 has_worktrees(u64) bool
 prompt_open_choice(u64,string) !OpenChoice
 create_worktree(u64,&string,bool) !
 open_new_workspace(u64) !arc.Arc[WorkspaceToken]
 activate(u64,bool)
 log_error(string)
}
pub fn repo_name(url &string) string {
 parts:=url.split('/')
 if parts.len==0{return 'repository'}
 return parts[parts.len-1].trim_string_right('.git')
}
pub fn clone_and_open(request CloneRequest,mut host Host) {
 // The prompt permits exactly one destination directory, not files.
 paths:=host.prompt_for_paths(DestinationPrompt{}) or {return}
 if paths.len==0{return}
 destination:=paths[paths.len-1].clone()
 name:=repo_name(request.url.get())
 initial:=request.workspace.upgrade() or {return}
 workspace_id:=initial.get().id
 // Do not retain the workspace while waiting for clone completion.
 drop_owned(initial)
 host.git_clone(workspace_id,&destination,request.url.get()) or {
  if workspace:=request.workspace.upgrade(){host.show_error_toast(workspace.get().id,err.msg())}
  return
 }
 alive:=request.workspace.upgrade() or {return}
 id:=alive.get().id
 // Don't ask if the project is empty.
 choice:=if host.has_worktrees(id){host.prompt_open_choice(request.window_id,'Git Clone: ${name}') or {return}}else{OpenChoice.add_to_project}
 drop_owned(alive)
 path:=os.join_path(destination,name)
 match choice {
  .add_to_project {
   workspace:=request.workspace.upgrade() or {return}
   target:=workspace.get().id
   drop_owned(workspace)
   host.create_worktree(target,&path,true) or {host.log_error(err.msg());return}
   if current:=request.workspace.upgrade(){request.on_success.get().call(current.get().id,request.window_id)}
  }
  .new_project {
   original:=request.workspace.upgrade() or {return}
   window:=host.open_new_workspace(original.get().id) or {host.log_error(err.msg());return}
   weak:=window.downgrade()
   target:=window.get().id
   host.activate(target,true)
   drop_owned(window)
   host.create_worktree(target,&path,true) or {host.log_error(err.msg());return}
   if current:=weak.upgrade(){request.on_success.get().call(current.get().id,target)}
  }
  .cancelled {}
 }
}
