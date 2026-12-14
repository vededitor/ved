module linuxsandboxruntime

import sync.arc
import os

struct DenyCallback {}
fn (_ DenyCallback) call(_ AccessRequest, responder Responder) ! { responder.respond(deny()) }
@[heap]
struct SentReplies { mut: allow []bool; prompt []u64 }
struct RecordingNative { sent arc.Arc[SentReplies] }
fn (native &RecordingNative) send(_ int, message &ZedMessage, _ &[]int) ! {
	mut sent := unsafe { native.sent.get() }
	sent.allow << message.allow
	sent.prompt << message.prompt
}
fn (_ &RecordingNative) receive(_ int) !ReceiveResult { return ReceiveResult{} }
fn (_ &RecordingNative) send_setup(_ int, _ &UntrustedCommand) ! { return error('test native setup unavailable') }
fn (_ &RecordingNative) spawn(_ &ProcessSpec) !ProcessChild { return error('test native spawn unavailable') }
fn (_ &RecordingNative) output(_ &ProcessSpec) !CommandOutput { return error('test native output unavailable') }

fn test_handler_identity_retention_and_cancellation() {
	table := arc.new(HandlerTable{})
	handler := new_handler(DenyCallback{})
	id := table.get().register(7, &handler)
	assert id == 0
	assert table.get().register(7, &handler) == id
	assert table.get().register(8, &handler) != id
	entry := table.get().get(id) or { panic('missing handler') }
	assert entry.sandbox == 7 && arc.ptr_eq(&entry.handler.callback, &handler.callback)
	keep := []u64{}
	table.get().retain(7, &keep)
	assert table.get().get(id) == none
	first := table.get().track_prompt(10)
	second := table.get().track_prompt(11)
	table.get().cancel_prompt(10)
	assert first.load() && !second.load()
	table.get().cancel_all_prompts()
	assert second.load()
}

fn test_responder_is_one_shot_and_drop_denies_cancelled_request() {
	sent := arc.new(SentReplies{})
	table := arc.new(HandlerTable{})
	control := arc.new(Control{OwnedFd{fd: -1}, arc.new[NativeOps](RecordingNative{sent.clone()})})
	respond_once(table.clone(), control.clone())
	assert sent.get().allow == [true]
	drop_cancelled(table.clone(), control.clone())
	assert sent.get().allow == [true, false]
	assert sent.get().prompt == [u64(9), 10]
}
fn respond_once(table arc.Arc[HandlerTable], control arc.Arc[Control]) {
	mut responder := Responder{prompt: 9, sandbox: 1, handlers: table.clone(), control: control, cancelled: table.get().track_prompt(9)}
	responder.send(Decision{allow: true})
	responder.send(Decision{allow: false})
}
fn drop_cancelled(table arc.Arc[HandlerTable], control arc.Arc[Control]) {
	cancelled := table.get().track_prompt(10)
	table.get().cancel_prompt(10)
	responder := Responder{prompt: 10, sandbox: 1, handlers: table, control: control, cancelled: cancelled}
	assert responder.is_cancelled()
}

fn test_descriptor_remapping_keeps_originals_and_uses_high_cloexec_fds() {
	first, second := seqpacket_pair() or { panic(err) }
	mut command := ProcessSpec{executable: '/not/executed'}
	mapping := [FdMap{first.fd, 3}, FdMap{second.fd, 4}]
	owned := inherit_fds(mut command, &mapping) or { panic(err) }
	assert owned.len == 2
	assert command.mappings[0].source >= 64
	assert command.mappings[1].source >= 64
	assert command.mappings[0].target == 3 && command.mappings[1].target == 4
	assert command.mappings[0].source != first.fd
}

struct TestFsRule { path string }
fn (rule &TestFsRule) to_wire(mut _ HandlerRegistrar) !WireRule {
	return WireRule{kind: .filesystem, fs: WireFsRule{path: rule.path.clone(), read: WireAccess{kind: .deny}}}
}
fn test_default_devices_then_policy_then_literal_private_tmpdir() {
	sent := arc.new(SentReplies{})
	control := arc.new(Control{OwnedFd{fd: -1}, arc.new[NativeOps](RecordingNative{sent})})
	inner := arc.new(ContextInner{control: control, pending: arc.new(Pending{}), handlers: arc.new(HandlerTable{}), next_request: arc.new_atomic(u64(0)), next_sandbox: arc.new_atomic(u64(0))})
	directory := create_temp_dir() or { panic(err) }
	assert os.is_dir(directory)
	mut sandbox := Sandbox{context: inner, id: 17, directory: directory}
	policy := SandboxPolicy{fs: [PolicyRule(TestFsRule{'/dev/null'})]}
	wire := sandbox.to_wire(&policy) or { panic(err) }
	assert wire.fs.len == 10
	assert wire.fs[0].path == '/dev/null'
	assert wire.fs[8].path == '/dev/null'
	assert (wire.fs[8].read or { panic('missing deny') }).kind == .deny
	assert wire.fs[9].literal
	assert wire.fs[9].path == *sandbox.temp_dir()
	sandbox.drop()
}
