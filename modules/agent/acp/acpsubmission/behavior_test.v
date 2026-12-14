// vtest vflags: -ownership
module acpsubmission

import sync.arc

struct ReceiptHost {}
fn (host ReceiptHost) identity() string {return 'test-receipt'}
fn receipt_session() SessionSubmissions {return new_session(SubmissionTransport{kind:.receipt,service:[arc.new(ReceiptSessionSubmissions(ReceiptHost{}))]})}
fn content(text string) arc.Arc[[]ContentBlock] {return arc.new([ContentBlock{kind:'text',text:text}])}
fn accepted(id string,echoed bool) SubmissionState {return SubmissionState{kind:.accepted,receipt:PromptResponse{message_id:id},echoed:echoed}}
fn test_registration_unsettled_echo_and_pruning() {
 mut session:=receipt_session()
 first:=session.register(content('one'.to_owned()))
 second:=session.register(content('two'.to_owned()))
 assert first.as_u64()==1 && second.as_u64()==2
 assert session.latest_id() or {SubmissionId{}}==second
 assert session.pending_receipt_ids()==[first,second]
 assert session.recoverable().len==2
 assert !session.forget(first)
 assert session.settle(first,accepted('message-1',false))
 assert session.has_unsettled()
 message:='message-1'
 assert session.observe_echo(&message)==[first]
 assert session.get(first)==none
 assert session.get(second)!=none
 assert session.settle(second,SubmissionState{kind:.failed,error_message:'no'})
 assert session.recoverable().len==1
 assert session.forget(second)
 assert session.latest_id()==none
 assert !session.forget(second)
}
fn test_disconnect_retains_racing_acceptance_and_recoverable_states() {
 mut session:=receipt_session()
 first:=session.register(content('pending'))
 second:=session.register(content('accepted'))
 session.settle(second,accepted('accepted-message',false))
 sender,receiver:=signal_channel()
 cancelled:=arc.new_atomic(false)
 session.track(first,task_guard(cancelled.clone()),sender)
 assert session.disconnect()==[first,second]
 assert receiver.status()==.succeeded
 assert session.get(first) or {panic('missing')}.state.receipt==none
 assert session.settle(first,accepted('late',false))
 record:=session.get(first) or {panic('missing')}
 assert record.state.kind==.disconnected
 receipt:=record.state.receipt or {panic('missing receipt')}
 assert receipt.message_id=='late'
 assert !session.settle(first,SubmissionState{kind:.completed})
 assert session.disconnect().len==0
 assert session.recoverable().len==2
 assert !cancelled.load()
}
fn task_prune_scope(flag &arc.Atomic[bool]) {
 mut session:=new_session(SubmissionTransport{kind:.completion})
 first:=session.register(content('one'))
 session.track(first,task_guard(flag.clone()),none)
 session.settle(first,SubmissionState{kind:.completed})
 assert !flag.load()
 session.register(content('two'))
 assert flag.load()
 assert session.get(first)==none
 assert session.disconnect().len==0
 assert session.recoverable().len==0
}
fn test_owned_tasks_drop_at_prune_and_senders_abandon_on_settle() {
 flag:=arc.new_atomic(false)
 task_prune_scope(&flag)
 assert flag.load()
 mut session:=receipt_session()
 id:=session.register(content('one'))
 sender,receiver:=signal_channel()
 session.track(id,task_guard(arc.new_atomic(false)),sender)
 session.settle(id,SubmissionState{kind:.cancelled})
 assert receiver.status()==.abandoned
 assert session.get(id) or {panic('missing')}.debug().contains('SubmissionRecord')
}
struct TestClock {now arc.Atomic[i64]}
fn (clock &TestClock) now_ns() i64 {return clock.now.load()}
fn test_activity_generations_unknown_idle_and_monotonic_duration() {
 now:=arc.new_atomic(i64(100))
 mut activity:=activity_with_clock(TestClock{now:now.clone()})
 assert activity.phase()==.idle
 assert activity.duration()==none
 assert activity.wait_for_idle() or {panic(err)}.status()==none
 activity.mark_unconfirmed()
 assert activity.phase()==.unconfirmed
 activity.update(StateUpdate{kind:.running},7)
 assert activity.generation()==1 && activity.first_entry_index()==7
 assert activity.started_at() or {0}==100
 now.store(125)
 activity.update(StateUpdate{kind:.unknown},99)
 assert activity.in_progress()
 assert activity.duration() or {0}==25
 assert activity.first_entry_index()==7
 waiter:=activity.wait_for_idle() or {panic(err)}
 assert waiter.status() or {panic('missing')}==.pending
 activity.update(StateUpdate{kind:.requires_action},99)
 assert activity.generation()==1
 now.store(150)
 activity.update(StateUpdate{kind:.idle},99)
 assert !activity.in_progress()
 assert activity.duration() or {0}==50
 assert waiter.status() or {panic('missing')}==.succeeded
 now.store(200)
 assert activity.duration() or {0}==50
 activity.update(StateUpdate{kind:.running},12)
 assert activity.generation()==2 && activity.first_entry_index()==12
}
fn test_close_completes_or_abandons_waiters_distinctly() {
 mut activity:=default_activity()
 activity.update(StateUpdate{kind:.running},0)
 complete:=activity.wait_for_idle() or {panic(err)}
 activity.finish_close()
 assert activity.observation_closed()
 assert complete.status() or {panic('missing')}==.succeeded
 activity.ensure_observable() or {assert err.msg().contains('before cancellation was confirmed')}
 mut disconnected:=default_activity()
 disconnected.update(StateUpdate{kind:.running},0)
 abandoned:=disconnected.wait_for_idle() or {panic(err)}
 disconnected.close_observation()
 assert abandoned.status() or {panic('missing')}==.abandoned
 disconnected.wait_for_idle() or {assert err.msg().contains('Session closed')}
}
struct ReadyFuture {mut: polled bool}
fn (mut future ReadyFuture) poll() !ResponsePoll {future.polled=true;return ResponsePoll{ready:true,value:SubmissionResponse{kind:.accepted,receipt:PromptResponse{message_id:'receipt'}}}}
struct ReadyReceipt {}
fn (mut future ReadyReceipt) poll() !ReceiptPoll {return ReceiptPoll{ready:true,response:PromptResponse{message_id:'receipt'}}}
fn test_future_poll_and_receipt_acknowledgement() {
 mut submission:=new_submission(SubmissionId{value:9},ReadyFuture{})
 poll:=submission.poll() or {panic(err)}
 assert poll.ready && (poll.value or {panic('missing')}).kind==.accepted
 sender,receiver:=signal_channel()
 mut receipt:=ordered(ReadyReceipt{},sender)
 response:=receipt.response.poll() or {panic(err)}
 assert response.ready
 assert receiver.status()==.pending
 assert receipt.acknowledge(true)
 assert !receipt.acknowledge(true)
 assert receiver.status()==.succeeded
 plain:=from_task(ReadyReceipt{})
 assert plain.applied==none
 assert SubmissionCancelled{}.msg()=='Submission cancelled before acceptance'
 assert SubmissionDisconnected{}.msg().contains('acceptance was confirmed')
}
fn sender_after_receiver_drop() SignalSender {
 sender,receiver:=signal_channel()
 assert receiver.status()==.pending
 return sender
}
fn test_send_consumes_endpoint_and_detects_dropped_receiver() {
 sender,receiver:=signal_channel()
 assert sender.send(false)
 assert receiver.status()==.failed
 closed:=sender_after_receiver_drop()
 assert !closed.send(true)
}
fn test_tracking_missing_record_releases_both_owned_inputs() {
 mut session:=receipt_session()
 cancelled:=arc.new_atomic(false)
 sender,receiver:=signal_channel()
 session.track(SubmissionId{value:404},task_guard(cancelled.clone()),sender)
 assert cancelled.load()
 assert receiver.status()==.abandoned
}
fn test_echo_preserves_unmatched_and_retained_latest_receipts() {
 mut session:=receipt_session()
 first:=session.register(content('first'))
 latest:=session.register(content('latest'))
 first_message:='first-message'.repeat(2)
 latest_message:='latest-message'.repeat(2)
 session.settle(first,accepted(first_message.clone(),false))
 session.settle(latest,accepted(latest_message.clone(),false))
 missing:='unmatched'
 assert session.observe_echo(&missing).len==0
 assert (session.get(first) or {panic('missing')}).state.receipt!=none
 assert (session.get(latest) or {panic('missing')}).state.receipt!=none
 assert session.observe_echo(&latest_message)==[latest]
 first_record:=session.get(first) or {panic('missing first')}
 assert !first_record.state.echoed
 assert (first_record.state.receipt or {panic('lost first receipt')}).message_id==first_message
 latest_record:=session.get(latest) or {panic('missing latest')}
 assert latest_record.state.echoed
 assert (latest_record.state.receipt or {panic('lost latest receipt')}).message_id==latest_message
 assert session.disconnect()==[first]
 disconnected:=session.get(first) or {panic('missing disconnected')}
 assert (disconnected.state.receipt or {panic('lost disconnect receipt')}).message_id==first_message
 assert !session.settle(first,accepted('unneeded'.repeat(3),false))
 assert !session.settle(SubmissionId{value:999},SubmissionState{kind:.failed,error_message:'absent'.repeat(3)})
}
fn test_accessors_borrow_actual_optional_storage() {
 session:=receipt_session()
 for _ in 0..16 {
  service:=session.receipt_transport() or {panic('missing service')}
  assert voidptr(service)==voidptr(&session.transport_value.service[0])
  assert service.get().identity()=='test-receipt'
 }
 mut activity:=default_activity()
 for _ in 0..16 {
  state:=activity.state() or {panic('missing idle')}
  assert voidptr(state)==voidptr(&activity.state_values[0])
  assert state.kind==.idle
 }
 activity.update(StateUpdate{kind:.running,details:'running'.repeat(2)},1)
 assert (activity.state() or {panic('missing running')}).kind==.running
 activity.mark_unconfirmed()
 assert activity.state()==none
}
