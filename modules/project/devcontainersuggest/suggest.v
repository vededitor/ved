// SPDX-License-Identifier: GPL-3.0-or-later
module devcontainersuggest

import modules.foundation.pathcore
import modules.project.gitstore
import ui

pub const dev_container_suggest_key='dev_container_suggest_dismissed'
pub const devcontainer_dir_path='.devcontainer'
pub const devcontainer_json_path='.devcontainer.json'
pub fn project_devcontainer_key(project_path &string) string {return '${dev_container_suggest_key}_${*project_path}'}

// Remember dismissal by common Git directory, not by worktree path,
// so sibling worktrees of a repository share the "Don't Show Again" choice.
// Nested repositories may both contain the opened path: prefer the innermost.
pub fn dismiss_path_for_worktree(repos &[]gitstore.RepositorySnapshot,path &string) string {
 mut best:=-1
 mut result:=path.clone()
 style:=pathcore.local()
 for i in 0 .. repos.len {
  repo:=&repos[i]
  if repo.work_directory_abs_path.len>best && style.starts_with(path,&repo.work_directory_abs_path) {
   best=repo.work_directory_abs_path.len
   result=repo.common_dir_abs_path.clone()
  }
 }
 return result
}
pub struct WorktreeInfo {
pub:
 local bool
 absolute_path string
 root_name string
 has_configs bool
}
pub struct Notification {
pub:
 project_path string
 worktree_name string
 dismiss_key string
}
pub fn (notice &Notification) message() string {
 return '${notice.worktree_name} contains a Dev Container configuration file. Would you like to re-open it in a container?'
}
pub fn (notice &Notification) render(frame ui.Rect) ui.Element {
 return ui.view('dev-container-suggest-message',frame,ui.BoxStyle{transparent:true},[
  ui.label('',notice.message(),ui.rect(0,0,frame.width,frame.height-36),ui.TextStyle{}),
  ui.Element{kind:.button,id:'open-in-container',action_id:'open-in-container',text:'Yes, Open in Container',frame:ui.rect(0,frame.height-32,180,32),enabled:true},
  ui.Element{kind:.button,id:'dismiss-suggestion',action_id:'dismiss-suggestion',text:"Don't Show Again",frame:ui.rect(188,frame.height-32,140,32),enabled:true},
 ])
}
// Sibling workspace, scanner, KVP and notification integrations. The host
// schedules an owning notification or scan task and binds its V UI actions.
pub interface Host {
mut:
 open_in_dev_container() bool
 set_open_in_dev_container(bool)
 worktree(u64) ?WorktreeInfo
 repositories() []gitstore.RepositorySnapshot
 read_dismissal(&string) bool
 show_next_frame(Notification)
 schedule_scan_wait()
 project_has_configs() bool
 open_container_next_frame()
 write_dismissal(string,string)
 log_warn(string)
}
pub fn suggest_on_worktree_updated(worktree_id u64,updated_paths &[]string,mut host Host) {
 if host.open_in_dev_container() {open_dev_container_from_cli(mut host);return}
 if devcontainer_dir_path !in *updated_paths && devcontainer_json_path !in *updated_paths {return}
 worktree:=host.worktree(worktree_id) or {return}
 if !worktree.local || !worktree.has_configs {return}
 repos:=host.repositories()
 path:=dismiss_path_for_worktree(&repos,&worktree.absolute_path)
 key:=project_devcontainer_key(&path)
 if host.read_dismissal(&key){return}
 host.show_next_frame(Notification{project_path:worktree.absolute_path.clone(),worktree_name:worktree.root_name.clone(),dismiss_key:key})
}
pub fn dismiss_suggestion(notice &Notification,mut host Host) {
 host.write_dismissal(notice.dismiss_key.clone(),'dismissed')
}
pub fn open_dev_container_from_cli(mut host Host) {
 host.set_open_in_dev_container(false)
 // The task waits for worktree scans before calling scan_complete.
 host.schedule_scan_wait()
}
pub fn scan_complete(mut host Host) {
 if host.project_has_configs() {host.open_container_next_frame()}
 else {host.log_warn('--dev-container: no devcontainer configuration found in project')}
}
