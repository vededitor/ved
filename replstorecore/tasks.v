// SPDX-License-Identifier: GPL-3.0-or-later
module replstorecore
import sync.arc

enum RefreshKind { ready python all }
pub struct RefreshTask implements Drop {
 kind RefreshKind
 worktree_id u64
 is_remote bool
 is_wsl_remote bool
mut:
 owners []arc.Weak[ReplStore]
 kernels []KernelDiscovery
 toolchains []ToolchainDiscovery
 stage int
 specifications SpecificationList
 completed bool
 closed bool
}
pub fn (mut task RefreshTask) drop() {
 if task.closed { return }
 task.closed = true
 for task.kernels.len > 0 { mut job := task.kernels.pop(); job.close(); drop_owned(job) }
 for task.toolchains.len > 0 { mut job := task.toolchains.pop(); job.close(); drop_owned(job) }
 for task.owners.len > 0 { mut owner := task.owners.pop(); owner.drop() }
 task.specifications.drop()
 unsafe { task.kernels.free(); task.toolchains.free(); task.owners.free() }
}
pub fn refresh_python_kernelspecs(store &arc.Arc[ReplStore], worktree_id u64,
 project &arc.Arc[Project], host &Host) RefreshTask {
 mut state := unsafe { store.get() }
 if worktree_id in state.fetching_python { return RefreshTask{kind: .ready, completed: true} }
 state.fetching_python[worktree_id] = true
 // WSL does require access to global kernel specs, so we only exclude remote worktrees that aren't WSL.
 // TODO: a better way to handle WSL vs SSH/remote projects,
 return RefreshTask{kind: .python, worktree_id: worktree_id,
  is_remote: project.get().is_remote, is_wsl_remote: project.get().is_wsl_remote,
  owners: [store.downgrade()], kernels: [host.python_kernels(project, worktree_id)],
  toolchains: [host.active_toolchain(project, worktree_id, '', 'Python')]}
}
pub fn get_remote_kernel_specifications(host &Host) ?KernelDiscovery {
 server := host.environment('JUPYTER_SERVER') or { return none }
 token := host.environment('JUPYTER_TOKEN') or { return none }
 return host.remote_kernels(RemoteServer{base_url: server, token: token})
}
pub fn ensure_kernelspecs(store &arc.Arc[ReplStore], host &Host) ! {
 mut state := unsafe { store.get() }
 if state.kernelspecs_initialized { return }
 state.kernelspecs_initialized = true
 host.detach_and_log(refresh_kernelspecs(store, host))!
}
pub fn refresh_kernelspecs(store &arc.Arc[ReplStore], host &Host) RefreshTask {
 mut jobs := []KernelDiscovery{}
 jobs << host.local_kernels(store.get().filesystem.clone())
 jobs << host.wsl_kernels()
 if remote := get_remote_kernel_specifications(host) { append_job(mut jobs, remote) }
 return RefreshTask{kind: .all, owners: [store.downgrade()], kernels: jobs}
}
fn append_job(mut jobs []KernelDiscovery, job KernelDiscovery) { jobs << job }

fn (mut task RefreshTask) clear_fetching() {
 if task.owners.len == 0 { return }
 mut owner := task.owners[0].upgrade() or { return }
 defer { owner.drop() }
 mut state := unsafe { owner.get() }
 state.fetching_python.delete(task.worktree_id)
}
fn take_specifications(mut source SpecificationList) SpecificationList {
 mut values := []KernelSpecification{}
 for source.values.len > 0 { values << source.values.pop_left() }
 return specification_list(values)
}
fn transfer_specs(mut source SpecificationList, mut target SpecificationList, kind ?SpecificationKind) {
 for source.values.len > 0 {
  mut value := source.values.pop_left()
  if forced := kind {
   data := value.data.get()
   target.values << specification(forced, data.name.clone(), data.path.clone(), data.language.clone(),
    value.installed, data.payload.clone())
   value.drop()
  } else { target.values << value }
 }
}
pub fn (mut task RefreshTask) poll(host &Host) !bool {
 if task.completed { return true }
 if task.closed { return error('refresh task is closed') }
 if task.kind == .python { return task.poll_python(host) }
 return task.poll_all(host)
}
fn (mut task RefreshTask) poll_python(host &Host) !bool {
 if task.stage == 0 {
  mut result := task.kernels[0].poll() or {
   task.clear_fetching()
   task.completed = true
   return error('getting python kernelspecs: ${err.msg()}')
  }
  defer { result.drop() }
  if !result.ready { return false }
  task.clear_fetching()
  transfer_specs(mut result.specifications, mut task.specifications, none)
  task.stage = 1
 }
 result := task.toolchains[0].poll() or { task.completed = true; return err }
 if !result.ready { return false }
 task.completed = true
 mut owner := task.owners[0].upgrade() or { return error('REPL store was released') }
 defer { owner.drop() }
 mut state := unsafe { owner.get() }
 if task.worktree_id in state.by_worktree { state.by_worktree[task.worktree_id].drop(); state.by_worktree.delete(task.worktree_id) }
 state.by_worktree[task.worktree_id] = take_specifications(mut task.specifications)
 if path := result.path { state.active_python[task.worktree_id] = path.clone() }
 if task.is_remote && !task.is_wsl_remote { state.remote_worktrees[task.worktree_id] = true }
 else { state.remote_worktrees.delete(task.worktree_id) }
 host.notify(&owner)!
 return true
}
fn (mut task RefreshTask) poll_all(host &Host) !bool {
 for task.stage < task.kernels.len {
  mut result := task.kernels[task.stage].poll() or {
   if task.stage == 0 { task.completed = true; return true }
   task.stage++
   continue
  }
  defer { result.drop() }
  if !result.ready { return false }
  kind := if task.stage == 0 { ?SpecificationKind(.jupyter) }
   else if task.stage == 2 { ?SpecificationKind(.jupyter_server) } else { none }
  transfer_specs(mut result.specifications, mut task.specifications, kind)
  task.stage++
 }
 task.completed = true
 mut owner := task.owners[0].upgrade() or { return true }
 defer { owner.drop() }
 mut state := unsafe { owner.get() }
 state.specifications.drop()
 state.specifications = take_specifications(mut task.specifications)
 // Rust deliberately ignores failed context updates in the global refresh.
 host.notify(&owner) or {}
 return true
}
