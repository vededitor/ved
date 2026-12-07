// vtest vflags: -ownership
module acpsubmission

import sync.arc

struct ReceiptHost {}
fn (host ReceiptHost) identity() string {return 'test-receipt'}
fn receipt_session() SessionSubmissions {return new_session(SubmissionTransport{kind:.receipt,service:arc.new(ReceiptSessionSubmissions(ReceiptHost{}))})}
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
 if acknowledgement:=receipt.applied {assert acknowledgement.send(true)}
 receipt.applied=none
 assert receiver.status()==.succeeded
 plain:=from_task(ReadyReceipt{})
 assert plain.applied==none
 assert SubmissionCancelled{}.msg()=='Submission cancelled before acceptance'
 assert SubmissionDisconnected{}.msg().contains('acceptance was confirmed')
}
