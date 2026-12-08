// vtest vflags: -ownership
module repleditor

fn python() Language {return Language{name:'Python',comment_prefixes:['# '],kernel_languages:['python']}}
fn test_trimming_and_blank_forward_search() {
 text:='print(1)\nprint(2)\n\nprint(4)\n\n'
 buffer:=new_buffer(&text,python())
 store:=ReplStore{}
 selected:=runnable_ranges(&buffer,Range{start:Point{column:5},end:Point{row:2}},&store)
 assert selected.ranges.len==1
 assert buffer.text(selected.ranges[0])=='print(1)\nprint(2)'
 blank:=runnable_ranges(&buffer,Range{start:Point{row:2},end:Point{row:2}},&store)
 assert blank.ranges.len==1 && buffer.text(blank.ranges[0])=='print(4)'
 trailing:=runnable_ranges(&buffer,Range{start:Point{row:4},end:Point{row:5}},&store)
 assert trailing.ranges.len==0
}
fn test_jupytext_multi_cell_and_cursor() {
 text:='# intro\n# %% [markdown]\n# explanation\nprint(1)\n\n# %%\nprint(2)\n'
 buffer:=new_buffer(&text,python())
 result:=jupytext_cells(&buffer,Range{start:Point{row:2},end:Point{row:2}})
 assert result.ranges.len==1
 assert buffer.text(result.ranges[0])=='# %% [markdown]\n# explanation\nprint(1)'
 next:=result.next_cursor or {panic('missing next')}
 assert next.row==5
 multi:=jupytext_cells(&buffer,Range{start:Point{row:2},end:Point{row:5}})
 assert multi.ranges.len==2 && multi.next_cursor==none
}
fn test_markdown_injections_and_language_boundaries() {
 buffer:=BufferSnapshot{lines:['```python','x','```'],language:Language{name:'Markdown'},injections:[Injection{range:Range{start:Point{row:1},end:Point{row:2}},language:python()}]}
 store:=ReplStore{kernels:[KernelSpecification{name:'py',language:'python'}]}
 result:=runnable_ranges(&buffer,Range{start:Point{row:1},end:Point{row:1}},&store)
 assert result.ranges.len==1 && result.ranges[0].end==Point{row:2}
 assert buffer.text(result.ranges[0])=='x\n'
 plain:=BufferSnapshot{lines:['abc','def'],language:python(),injections:[Injection{range:Range{start:Point{row:1},end:Point{row:1,column:3}},language:Language{name:'Rust'}}]}
 assert runnable_ranges(&plain,Range{end:Point{row:1,column:3}},&store).ranges.len==0
}
struct Runtime {
mut:
 created u64
 cleared []u64
 stopped []u64
 interrupted []u64
 restarted []u64
 executed []ExecutionRequest
 current []Point
}
fn (mut runtime Runtime) create(editor_id u64,specification &KernelSpecification) !u64 {runtime.created++;return runtime.created}
fn (mut runtime Runtime) clear_outputs(id u64) {runtime.cleared << id}
fn (mut runtime Runtime) clear_output_at_position(id u64,point Point) {runtime.current << point}
fn (mut runtime Runtime) shutdown(id u64) {runtime.stopped << id}
fn (mut runtime Runtime) interrupt(id u64) {runtime.interrupted << id}
fn (mut runtime Runtime) restart(id u64) {runtime.restarted << id}
fn (mut runtime Runtime) execute(id u64,request ExecutionRequest) ! {runtime.executed << request}
fn editor_fixture() Editor {
 text:='print(1)\n'
 return Editor{id:7,worktree_id:u64(3),buffer:new_buffer(&text,python())}
}
fn test_assignment_execution_and_action_lifecycle() {
 mut store:=ReplStore{}
 mut runtime:=Runtime{}
 mut editor:=editor_fixture()
 setup_editor_session_actions(mut editor)
 spec:=KernelSpecification{name:'py',language:'python'}
 assign_kernelspec(mut store,spec.clone(),&editor,mut runtime) or {panic(err)}
 assign_kernelspec(mut store,spec,&editor,mut runtime) or {panic(err)}
 assert runtime.created==2 && runtime.cleared==[u64(1)] && runtime.stopped==[u64(1)]
 run(&editor,true,mut store,mut runtime) or {panic(err)}
 assert runtime.executed.len==1 && runtime.executed[0].text=='print(1)' && runtime.executed[0].move_down
 assert session(&editor,&store).kind==.active
 dispatch_action(.interrupt,&editor,mut store,mut runtime)
 dispatch_action(.clear_current_output,&editor,mut store,mut runtime)
 dispatch_action(.restart,&editor,mut store,mut runtime)
 assert runtime.interrupted==[u64(2)] && runtime.current.len==1 && runtime.restarted==[u64(2)]
 store.remove_session(2)
 assert session(&editor,&store).kind==.inactive
}
struct InstallerFixture {
mut:
 calls int
}
fn (mut installer InstallerFixture) output(command &InstallCommand) !InstallOutput {
 installer.calls++
 assert command.program=='uv'
 assert command.args==['pip','install','ipykernel','--python','/venv/python']
 return InstallOutput{success:true}
}
fn test_ipykernel_install_success_failure_and_setup_support() {
 mut store:=ReplStore{kernels:[KernelSpecification{name:'python',language:'python'}]}
 editor:=editor_fixture()
 assert session(&editor,&store).kind==.requires_setup
 mut runtime:=Runtime{}
 mut installer:=InstallerFixture{}
 spec:=KernelSpecification{name:'env',language:'python',kind:.python_env,python_path:'/venv/python',is_uv:true}
 install_ipykernel_and_assign(mut store,spec.clone(),&editor,mut runtime,mut installer) or {panic(err)}
 assert installer.calls==1 && runtime.created==1
 assert store.notifications.len==2 && store.notifications[1].autohide
 job:=begin_install(spec,&editor,mut store)
 finish_install(job,InstallOutput{stderr:'trace\ninstall failed\n'},&editor,mut store,mut runtime) or {panic(err)}
 assert store.notifications.last().text=='Failed to install ipykernel in env: install failed'
 assert runtime.created==1
}
