module repleditor

// REPL operations borrow editor snapshots. Kernel requests and execution payloads
// transfer ownership to an injectable session runtime, replacing missing GPUI and
// Jupyter services without replacing any local selection or lifecycle logic.
pub enum KernelKind { jupyter python_env other }
pub struct KernelSpecification implements IClone {
pub:
 name string
 language string
 kind KernelKind
 python_path string
 is_uv bool
pub mut:
 has_ipykernel bool
}
pub enum Action { clear_outputs clear_current_output interrupt shutdown restart }
pub struct Editor implements IClone {
pub:
 id u64
 alive bool = true
 singleton bool = true
 worktree_id ?u64
 buffer BufferSnapshot
 selection Range
 head Point
pub mut:
 actions []Action
}
struct ActiveKernel implements IClone {
 worktree_id u64
 specification KernelSpecification
}
struct SessionRecord implements IClone {
 editor_id u64
 session_id u64
 specification KernelSpecification
}
pub struct ReplStore {
pub mut:
 enabled bool = true
 kernels []KernelSpecification
 notifications []Notification
 notify_count u64
 ensure_kernelspec_count u64
mut:
 active []ActiveKernel
 sessions []SessionRecord
}
pub struct ExecutionRequest {
pub:
 text string
 anchors Range
 next_cursor ?Point
 move_down bool
}
pub interface SessionRuntime {
mut:
 create(editor_id u64,specification &KernelSpecification) !u64
 clear_outputs(session_id u64)
 clear_output_at_position(session_id u64,position Point)
 shutdown(session_id u64)
 interrupt(session_id u64)
 restart(session_id u64)
 execute(session_id u64,request ExecutionRequest) !
}
pub struct InstallCommand {
pub:
 program string
 args []string
}
pub struct InstallOutput {
pub:
 success bool
 stderr string
}
pub interface Installer {
mut:
 output(command &InstallCommand) !InstallOutput
}
pub struct Notification implements IClone {
pub:
 text string
 autohide bool
 dismiss_previous bool
}
pub enum SupportKind { active inactive requires_setup unsupported }
pub struct SessionSupport {
pub:
 kind SupportKind = .unsupported
 session_id u64
 specification ?KernelSpecification
 language string
}
pub fn worktree_id_for_editor(editor &Editor) ?u64 {
 if !editor.alive || !editor.singleton {return none}
 return editor.worktree_id
}
pub fn get_language(editor &Editor) ?Language {
 if !editor.alive {return none}
 return editor.buffer.language_at(editor.head)
}
fn (store &ReplStore) session_index(editor_id u64) ?int {
 for i,item in store.sessions {if item.editor_id==editor_id {return i}}
 return none
}
fn (store &ReplStore) active_kernelspec(worktree_id u64,language &Language) ?KernelSpecification {
 for item in store.active {if item.worktree_id==worktree_id && language.matches_kernel(&item.specification.language) {return item.specification.clone()}}
 return none
}
fn (mut store ReplStore) set_active(worktree_id u64,specification KernelSpecification) {
 for i,item in store.active {
  if item.worktree_id==worktree_id && item.specification.language==specification.language {store.active[i]=ActiveKernel{worktree_id:worktree_id,specification:specification};return}
 }
 store.active << ActiveKernel{worktree_id:worktree_id,specification:specification}
}
pub fn (mut store ReplStore) remove_session(session_id u64) {
 for i,item in store.sessions {if item.session_id==session_id {store.sessions.delete(i);return}}
}
pub fn assign_kernelspec(mut store ReplStore,specification KernelSpecification,editor &Editor,mut runtime SessionRuntime) ! {
 if !store.enabled {return}
 worktree_id:=worktree_id_for_editor(editor) or {return error('editor is not in a worktree')}
 store.set_active(worktree_id,specification.clone())
 if i:=store.session_index(editor.id) {
  // Drop the previous session and start a new one.
  previous:=store.sessions[i].session_id
  runtime.clear_outputs(previous);runtime.shutdown(previous)
  store.sessions.delete(i)
 }
 id:=runtime.create(editor.id,&specification)!
 store.sessions << SessionRecord{editor_id:editor.id,session_id:id,specification:specification}
 store.notify_count++
}
pub struct InstallJob {
pub:
 editor_id u64
 specification KernelSpecification
 command InstallCommand
}
// A scheduler may move this job to a background worker and call finish_install
// when it completes. Captured values own their storage, including the environment.
pub fn begin_install(specification KernelSpecification,editor &Editor,mut store ReplStore) InstallJob {
 store.notifications << Notification{text:'Installing ipykernel in ${specification.name}...'}
 command:=if specification.is_uv {
  InstallCommand{program:'uv',args:['pip','install','ipykernel','--python',specification.python_path.clone()]}
 } else {
  InstallCommand{program:specification.python_path.clone(),args:['-m','pip','install','ipykernel']}
 }
 return InstallJob{editor_id:editor.id,specification:specification,command:command}
}
pub fn finish_install(job InstallJob,output InstallOutput,editor &Editor,mut store ReplStore,mut runtime SessionRuntime) ! {
 if !output.success {
  store.notifications << Notification{text:installation_failure_message(&job.specification.name,&output.stderr),dismiss_previous:true}
  return
 }
 store.notifications << Notification{text:'ipykernel installed in ${job.specification.name}',dismiss_previous:true,autohide:true}
 if !editor.alive || editor.id!=job.editor_id {return}
 mut updated:=job.specification.clone();updated.has_ipykernel=true
 for i in 0..store.kernels.len {
  if store.kernels[i].kind==.python_env && store.kernels[i].python_path==updated.python_path {store.kernels[i].has_ipykernel=true}
 }
 assign_kernelspec(mut store,updated,editor,mut runtime)!
}
pub fn install_ipykernel_and_assign(mut store ReplStore,specification KernelSpecification,editor &Editor,mut runtime SessionRuntime,mut installer Installer) ! {
 if specification.kind!=.python_env {assign_kernelspec(mut store,specification,editor,mut runtime)!;return}
 job:=begin_install(specification,editor,mut store)
 output:=installer.output(&job.command) or {
  context:=if job.specification.is_uv {'failed to run uv pip install ipykernel'}else{'failed to run pip install ipykernel'}
  store.notifications << Notification{text:'Failed to install ipykernel in ${job.specification.name}: ${context}: ${err}',dismiss_previous:true}
  return
 }
 finish_install(job,output,editor,mut store,mut runtime)!
}
pub fn session(editor &Editor,store &ReplStore) SessionSupport {
 if i:=store.session_index(editor.id) {return SessionSupport{kind:.active,session_id:store.sessions[i].session_id}}
 language:=get_language(editor) or {return SessionSupport{}}
 worktree_id:=worktree_id_for_editor(editor) or {return SessionSupport{}}
 if specification:=store.active_kernelspec(worktree_id,&language) {return SessionSupport{kind:.inactive,specification:specification}}
 // Check available kernels for this language before offering setup.
 if language_supported(&language,store) {return SessionSupport{kind:.requires_setup,language:language.name.clone()}}
 return SessionSupport{}
}
pub fn run(editor &Editor,move_down bool,mut store ReplStore,mut runtime SessionRuntime) ! {
 if !store.enabled {return}
 store.ensure_kernelspec_count++
 if !editor.alive {return error('editor was dropped')}
 if !editor.singleton {return}
 worktree_id:=editor.worktree_id or {return}
 runnable:=runnable_ranges(&editor.buffer,editor.selection,store)
 for range in runnable.ranges {
  language:=editor.buffer.language_at(range.start) or {continue}
  specification:=store.active_kernelspec(worktree_id,&language) or {return error('No kernel found for language: ${language.name}')}
  mut session_id:=u64(0)
  if i:=store.session_index(editor.id) {session_id=store.sessions[i].session_id}
  else {
   session_id=runtime.create(editor.id,&specification)!
   store.sessions << SessionRecord{editor_id:editor.id,session_id:session_id,specification:specification.clone()}
   store.notify_count++
  }
  request:=ExecutionRequest{text:editor.buffer.text(range),anchors:range,next_cursor:runnable.next_cursor,move_down:move_down}
  runtime.execute(session_id,request)!
 }
}
pub fn clear_outputs(editor &Editor,mut store ReplStore,mut runtime SessionRuntime) {
 if i:=store.session_index(editor.id) {runtime.clear_outputs(store.sessions[i].session_id);store.notify_count++}
}
pub fn clear_current_output(editor &Editor,store &ReplStore,mut runtime SessionRuntime) {
 if !editor.alive {return}
 if i:=store.session_index(editor.id) {runtime.clear_output_at_position(store.sessions[i].session_id,editor.head)}
}
pub fn interrupt(editor &Editor,mut store ReplStore,mut runtime SessionRuntime) {
 if i:=store.session_index(editor.id) {runtime.interrupt(store.sessions[i].session_id);store.notify_count++}
}
pub fn shutdown(editor &Editor,store &ReplStore,mut runtime SessionRuntime) {
 if i:=store.session_index(editor.id) {runtime.shutdown(store.sessions[i].session_id)}
}
pub fn restart(editor &Editor,store &ReplStore,mut runtime SessionRuntime) {
 if !editor.alive {return}
 if i:=store.session_index(editor.id) {runtime.restart(store.sessions[i].session_id)}
}
pub fn setup_editor_session_actions(mut editor Editor) {
 editor.actions=[Action.clear_outputs,.clear_current_output,.interrupt,.shutdown,.restart]
}
pub fn dispatch_action(action Action,editor &Editor,mut store ReplStore,mut runtime SessionRuntime) {
 if !store.enabled || action !in editor.actions {return}
 match action {
  .clear_outputs {clear_outputs(editor,mut store,mut runtime)}
  .clear_current_output {clear_current_output(editor,store,mut runtime)}
  .interrupt {interrupt(editor,mut store,mut runtime)}
  .shutdown {shutdown(editor,store,mut runtime)}
  .restart {restart(editor,store,mut runtime)}
 }
}

fn installation_failure_message(name &string,stderr &string) string {
 lines:=stderr.split_into_lines()
 message:=if lines.len>0 {lines.last().clone()}else{'unknown error'}
 return 'Failed to install ipykernel in ${*name}: ${message}'
}
