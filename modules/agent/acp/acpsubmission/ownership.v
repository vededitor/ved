// SPDX-License-Identifier: GPL-3.0-or-later
module acpsubmission

import sync.arc

// Owned one-shot endpoints preserve the Rust distinction between a sent result
// and abandonment. A sender's scope exit wakes the receiver as disconnected.
pub struct SignalSender implements Drop {
 state arc.Atomic[int]
 alive arc.Atomic[bool]
}
pub struct SignalReceiver implements Drop {
 state arc.Atomic[int]
 alive arc.Atomic[bool]
}
pub enum SignalStatus { pending failed succeeded abandoned }
pub fn signal_channel() (SignalSender,SignalReceiver) {
 state:=arc.new_atomic(0)
 alive:=arc.new_atomic(true)
 sender:=SignalSender{state:state.clone(),alive:alive.clone()}
 return sender,SignalReceiver{state:state,alive:alive}
}
// Sending consumes the endpoint, as futures::oneshot::Sender::send does.
pub fn (sender SignalSender) send(value bool) bool {
 defer {drop_owned(sender)}
 return sender.complete(value)
}
// Shared state access remains borrowed until the consumed endpoint is released.
fn (sender &SignalSender) complete(value bool) bool {
 if !sender.alive.load() {return false}
 return sender.state.compare_and_swap(0,if value {2} else {1})
}
pub fn (mut sender SignalSender) drop() {
 sender.state.compare_and_swap(0,3)
 sender.state.drop()
 sender.alive.drop()
}
pub fn (receiver &SignalReceiver) status() SignalStatus {
 return match receiver.state.load() {1 {.failed} 2 {.succeeded} 3 {.abandoned} else {.pending}}
}
pub fn (mut receiver SignalReceiver) drop() {
 receiver.alive.store(false)
 receiver.state.drop()
 receiver.alive.drop()
}

// GPUI Task cancellation is represented by an owned cancellation guard. The
// external executor holds another atomic owner and observes this exact flag.
pub struct Task implements Drop {cancelled arc.Atomic[bool]}
pub fn task_guard(cancelled arc.Atomic[bool]) Task {return Task{cancelled:cancelled}}
pub fn (mut task Task) drop() {task.cancelled.store(true);task.cancelled.drop()}

pub struct PromptResponse implements IClone {pub: message_id string stop_reason string}
pub enum ResponseKind { legacy_completed accepted }
pub struct SubmissionResponse implements IClone {pub: kind ResponseKind receipt PromptResponse}
pub struct ResponsePoll {pub: ready bool value ?SubmissionResponse}
pub interface ResponseFuture {mut: poll() !ResponsePoll}
pub struct ReceiptPoll {pub: ready bool response ?PromptResponse}
pub interface ReceiptFuture {mut: poll() !ReceiptPoll}

/// The transport response and, for ordered transports, acknowledgement of model application.
/// The shared tracker applies the outcome before acknowledging; transports must not
/// wait for that acknowledgement before producing their response.
pub struct ReceiptSubmission {
pub mut:
 response ReceiptFuture
 applied ?SignalSender
}
/// The acknowledgement reports successful or failed model application.
/// Dropping it instead means application was abandoned.
pub fn ordered(response ReceiptFuture,applied SignalSender) ReceiptSubmission {return ReceiptSubmission{response:response,applied:applied}}
pub fn from_task(response ReceiptFuture) ReceiptSubmission {return ReceiptSubmission{response:response}}
pub fn (mut receipt ReceiptSubmission) acknowledge(value bool) bool {
 if sender:=receipt.applied {
  sent:=sender.send(value)
  receipt.applied=none
  return sent
 }
 return false
}

pub struct SubmissionId {pub: value u64}
pub fn (id SubmissionId) as_u64() u64 {return id.value}
/// A local receipt withdrawn by cancellation before the message was accepted.
pub struct SubmissionCancelled {}
pub fn (err SubmissionCancelled) msg() string {return 'Submission cancelled before acceptance'}
pub fn (err SubmissionCancelled) code() int {return 1}
/// Local loss of a receipt waiter does not establish that the agent rejected the message.
pub struct SubmissionDisconnected {}
pub fn (err SubmissionDisconnected) msg() string {return 'Agent connection lost before submission acceptance was confirmed'}
pub fn (err SubmissionDisconnected) code() int {return 2}
pub struct Submission {
pub:
 id SubmissionId
mut:
 response ResponseFuture
}
pub fn new_submission(id SubmissionId,response ResponseFuture) Submission {return Submission{id:id,response:response}}
pub fn (mut submission Submission) poll() !ResponsePoll {return submission.response.poll()}
