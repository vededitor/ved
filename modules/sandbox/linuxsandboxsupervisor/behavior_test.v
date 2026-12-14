module linuxsandboxsupervisor
import modules.sandbox.linuxsandboxruntime as rt
import sync.arc
import time
@[heap]
struct NativeState {
 prompts arc.Atomic[int]
 last_prompt arc.Atomic[u64]
 denials arc.Atomic[int]
 comparisons arc.Atomic[int]
}
struct MockNative { state arc.Arc[NativeState] }
fn (_ &MockNative) ignore_sigpipe() {}
fn (_ &MockNative) set_parent_death_signal() ! {}
fn (_ &MockNative) inherited_control() !rt.OwnedFd { return rt.OwnedFd{fd: -1} }
fn (_ &MockNative) open_host_root() !rt.OwnedFd { return rt.OwnedFd{fd: -1} }
fn (_ &MockNative) poll(fds &[]PollFd) ![]PollFd { return fds.map(PollFd{fd:it.fd,events:it.events,revents:pollhup}) }
fn (_ &MockNative) receive_control(_ int) !ControlMessage { return ControlMessage{} }
fn (_ &MockNative) receive_attach(_ int) !AttachInfo { return AttachInfo{} }
fn (native &MockNative) send(_ int, message &rt.SupervisorMessage) ! {
 if message.kind == .prompt { native.state.get().last_prompt.store(message.prompt); native.state.get().prompts.add(1) }
 if message.kind == .denied { native.state.get().denials.add(1) }
}
fn (_ &MockNative) set_listener_flags(_ int, _ u64, _ u64) {}
fn (_ &MockNative) spawn_receiver(_ ReceiverWork) ! { return error('test thread creation failure') }
fn (_ &MockNative) receive_notification(_ int) ?Notification { return none }
fn (_ &MockNative) handle_notification(_ &Shared, _ &Execution, _ Notification) {}
struct MockNetwork {}
fn (_ &MockNetwork) close() {}
fn (_ &MockNetwork) ensure_udp_ports(_ &Shared, _ &Execution) {}
fn (_ &MockNative) new_network(_ rt.OwnedFd) Network { return MockNetwork{} }
fn (_ &MockNative) start_network(_ &Shared, _ &Execution, _ []rt.OwnedFd) {}
fn (_ &MockNative) access(policy &rt.WirePolicy, _ &rt.RequestedAccess) rt.WireAccess {
 return if policy.fs.len > 0 { rt.WireAccess{kind:.allow} } else { rt.WireAccess{kind:.ask,handler:5} }
}
fn (_ &MockNative) fs_access(_ &rt.WirePolicy, _ &string, _ Permission) rt.WireAccess { return rt.WireAccess{kind:.deny} }
fn (_ &MockNative) processes(_ int) []int { return [12] }
fn (_ &MockNative) fd_entries(_ int) ![]FdEntry {
 return [FdEntry{name:'0',path:'/readonly',info:'flags:\t00\n'}, FdEntry{name:'1',path:'/writeonly',info:'flags:\t01\n'}, FdEntry{name:'2',path:'/path-only',info:'flags:\t10000000\n'}, FdEntry{name:'3',path:'socket:[4]',info:'flags:\t02\n'}, FdEntry{name:'4',path:'/directory',directory:true,info:'flags:\t02\n'}, FdEntry{name:'5',path:'/unknown-flags',info:'flags:\tinvalid\n'}]
}
fn (_ &MockNative) executable(_ int) ?string { return none }
fn new_test_native() MockNative {
 return MockNative{arc.new(NativeState{prompts:arc.new_atomic(0),last_prompt:arc.new_atomic(u64(0)),denials:arc.new_atomic(0),comparisons:arc.new_atomic(0)})}
}
fn test_mock_poll_hangup() {
 native:=new_test_native()
 fds:=[poll_fd(7)]
 ready:=native.poll(&fds) or { panic(err) }
 assert ready[0].revents==pollhup
}

struct MockAccess { name string; comparisons arc.Atomic[int] }
fn (access &MockAccess) equal(other &rt.AccessData) bool {
 access.comparisons.add(1)
 if other is MockAccess { return access.name == other.name }
 return false
}
fn ask_once(shared_state arc.Arc[Shared], sandbox arc.Arc[SandboxState], request rt.RequestedAccess) AskOutcome {
 return shared_state.get().ask(sandbox.get(),5,[request],12,fn () bool { return true })
}
fn test_identical_prompts_share_decision_and_copy_on_write_policy() {
 native:=new_test_native()
 observer:=native.state.clone()
 mut supervisor:=new_supervisor(native) or { panic(err) }
 supervisor.handle_request(rt.Request{kind:.create_sandbox,sandbox:7},[]) or { panic(err) }
 sandbox:=supervisor.sandbox(7) or { panic(err) }
 old_policy:=sandbox.get().policy()
 request:=rt.new_access(MockAccess{'same'.to_owned(),observer.get().comparisons.clone()})
 first:=spawn ask_once(supervisor.shared_state.clone(),sandbox.clone(),request.clone())
 deadline:=time.sys_mono_now()+u64(2*time.second)
 for observer.get().prompts.load()==0 && time.sys_mono_now()<deadline { time.sleep(time.millisecond) }
 assert observer.get().prompts.load()==1
 second:=spawn ask_once(supervisor.shared_state.clone(),sandbox.clone(),request.clone())
 for observer.get().comparisons.load()==0 && time.sys_mono_now()<deadline { time.sleep(time.millisecond) }
 assert observer.get().comparisons.load()>0
 supervisor.shared_state.get().reply(observer.get().last_prompt.load(),PromptReply{allow:true,remember:[rt.WireRule{kind:.filesystem,fs:rt.WireFsRule{path:'/allowed'}}]})
 assert first.wait().allow
 assert second.wait().allow
 assert observer.get().prompts.load()==1
 assert old_policy.get().fs.len==0
 assert sandbox.get().policy().get().fs.len==1
 assert supervisor.shared_state.get().authorize(sandbox.get(),&request,12,fn () bool { return true })
}
fn test_sandbox_lifecycle_duplicate_unknown_attach_validation() {
 mut supervisor:=new_supervisor(new_test_native()) or { panic(err) }
 supervisor.handle_request(rt.Request{kind:.create_sandbox,sandbox:4},[]) or { panic(err) }
 if _ := supervisor.handle_request(rt.Request{kind:.create_sandbox,sandbox:4},[]) { assert false } else { assert err.msg().contains('already exists') }
 if _ := supervisor.handle_request(rt.Request{kind:.attach_execution,sandbox:4},[]) { assert false } else { assert err.msg().contains('exactly one socket') }
 retained:=supervisor.sandbox(4) or { panic(err) }
 supervisor.handle_request(rt.Request{kind:.destroy_sandbox,sandbox:4},[]) or { panic(err) }
 assert retained.get().id==4
 if _ := supervisor.sandbox(4) { assert false } else { assert err.msg().contains('unknown sandbox') }
 assert !supervisor.handle_control()
}
fn test_open_file_flags_and_receiver_spawn_accounting() {
 supervisor:=new_supervisor(new_test_native()) or { panic(err) }
 sandbox:=arc.new(new_sandbox_state(9,rt.WirePolicy{}))
 execution:=arc.new(Execution{listener:rt.OwnedFd{fd:-1},sandbox:sandbox,helper_pid:2,network:arc.new[Network](MockNetwork{}),receivers:Receivers{leader:rt.MutexOwner{},idle:arc.new_atomic(0),threads:arc.new_atomic(0)}})
 start_receiver(&supervisor.shared_state,&execution)
 assert execution.get().receivers.idle.load()==0
 assert execution.get().receivers.threads.load()==0
 execution.get().receivers.threads.store(64)
 start_receiver(&supervisor.shared_state,&execution)
 assert execution.get().receivers.threads.load()==64
 policy:=rt.WirePolicy{}
 files:=open_files_beyond(execution.get(),&policy,supervisor.shared_state.get().native.get())
 assert files.len==2
 assert files[0].path=='/readonly' && files[0].read && !files[0].write
 assert files[1].path=='/writeonly' && !files[1].read && files[1].write
 assert poll_fd(8).events==pollin
 assert execution.get().root_fd() == none
 assert execution.get().initialize_root(rt.OwnedFd{fd:-1})
 assert !execution.get().initialize_root(rt.OwnedFd{fd:-1})
 root:=execution.get().root_fd() or { panic('missing root') }
 assert root.fd == -1
}
