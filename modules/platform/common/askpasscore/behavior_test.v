module askpasscore

import sync.arc
import time

@[heap]
struct RecordedUi { mut: prompts []PasswordPrompt }
struct RecordingUi { state arc.Arc[RecordedUi] }
fn (ui &RecordingUi) show(prompt PasswordPrompt) {
	mut state := unsafe { ui.state.get() }
	state.prompts << prompt
}
struct InlineScheduler {}
fn (_ InlineScheduler) schedule(delegate AskPassDelegate) ! { delegate.drain() }
struct TestCredential { text string }
fn (credential &TestCredential) decrypt() !DecryptedPassword { return DecryptedPassword{bytes: credential.text.bytes()} }

fn test_request_drop_notifies_ui_cancellation() {
	state := arc.new(RecordedUi{})
	delegate := new_with_cancellation(RecordingUi{state.clone()}, InlineScheduler{})
	mut request := delegate.ask_password('Password:'.to_owned())
	assert state.get().prompts.len == 1
	assert !state.get().prompts[0].cancellation.is_cancelled()
	request.drop()
	assert state.get().prompts[0].cancellation.is_cancelled()
}

fn test_response_is_one_shot_and_unanswered_sender_cancels() {
	request, sender, _signal := request_pair()
	mut response := sender
	assert request.poll().status == .pending
	response.send(new_password(TestCredential{'secret'.to_owned()}))
	mut reply := request.poll()
	assert reply.status == .password
	assert reply.passwords.len == 1
	password := reply.passwords.pop()
	decrypted := password.credential.get().decrypt() or { panic(err) }
	assert decrypted.bytes == 'secret'.bytes()
	assert request.poll().status == .cancelled
	request2, sender2, _signal2 := request_pair()
	mut abandoned := sender2
	abandoned.drop()
	assert request2.poll().status == .cancelled
}

fn test_timeout_only_before_first_prompt_and_opened_wins_tie() {
	ui := arc.new(RecordedUi{})
	state := arc.new(SessionState{opened: arc.new_atomic(false), kill_master: arc.new_atomic(false), lock: MutexOwner{}, delegate: new_delegate(RecordingUi{ui}, InlineScheduler{})})
	mut session := AskPassSession{state: state.clone()}
	mut running := session.run(time.Duration(0))
	assert (running.poll() or { panic('missing timeout') }) == AskPassResult.timedout
	state.get().opened.store(true)
	assert running.poll() == none
	state.get().kill_master.store(true)
	assert (running.poll() or { panic('missing cancellation') }) == AskPassResult.cancelled_by_user
}

fn test_script_quoting_and_three_stage_signing_wrapper() {
	program := "/a b/zed'client"
	socket := "/tmp/sock';touch bad;#"
	script := generate_askpass_script(&program, &socket) or { panic(err) }
	assert script.starts_with('#!/bin/sh\n')
	assert script.contains("'\"'\"'")
	assert script.contains('printf') && script.contains('--askpass=')
	result := generate_gpg_wrapper_script(&program, &socket, '/usr/bin/gpg') or { panic(err) }
	wrapper := result.script or { panic('missing wrapper') }
	assert wrapper.contains('--sign|--detach-sign|--clearsign|--clear-sign')
	assert wrapper.contains('--pinentry-mode error')
	assert wrapper.contains('--pinentry-mode loopback --passphrase-fd 3')
	assert wrapper.contains('tmpdir=$(mktemp -d) || exit 1')
	assert !wrapper.contains('{gpg_program}')
	empty := generate_gpg_wrapper_script(&program, &socket, none) or { panic(err) }
	assert empty.script == none
}

fn test_lossy_utf8_keeps_nul_and_valid_multibyte_text() {
	bytes := [u8(0xff), `a`, 0, 0xc3, 0xa9]
	assert lossy_utf8(&bytes) == '�a\x00é'
	incomplete := [u8(0xf0), 0x9f]
	assert lossy_utf8(&incomplete) == '�'
}
