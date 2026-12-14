// SPDX-License-Identifier: GPL-3.0-or-later
module acpsubmission

import sync.arc
import log

pub enum StateKind { pending accepted disconnected completed failed cancelled }
pub struct SubmissionState implements IClone {
pub mut:
 kind StateKind
 receipt ?PromptResponse
 echoed bool
 error_message string
}
pub struct ContentBlock implements IClone {pub: kind string text string}
pub struct SubmissionRecord {
pub:
 content arc.Arc[[]ContentBlock]
pub mut:
 state SubmissionState
mut:
 task ?Task
 disconnect_sender ?SignalSender
}
pub fn (record &SubmissionRecord) debug() string {return 'SubmissionRecord { content: ${record.content.get()}, state: ${record.state}, .. }'}
pub fn (record &SubmissionRecord) is_unsettled() bool {return record.state.kind==.pending || (record.state.kind==.accepted && !record.state.echoed)}
pub fn (record &SubmissionRecord) is_recoverable() bool {return record.is_unsettled() || record.state.kind in [.failed,.cancelled,.disconnected]}

pub enum TransportKind {
 // Each prompt is a request whose response ends the turn, so Zed derives
 // foreground state from its own turns.
 completion
 // The agent acknowledges each prompt when it accepts it and reports
 // foreground state separately.
 receipt
 // The agent owns the session's work, such as an ACP subagent: Zed cannot
 // submit prompts, and foreground state comes only from agent reports.
 agent_owned
}
pub interface ReceiptSessionSubmissions { identity() string }
pub struct SubmissionTransport implements IClone {
pub:
 kind TransportKind
 // Zero or one owner allows a genuine borrow without Option promotion.
 service []arc.Arc[ReceiptSessionSubmissions]
}
struct RecordEntry {id SubmissionId mut: record SubmissionRecord}
pub struct SessionSubmissions {
 transport_value SubmissionTransport
mut:
 records []RecordEntry
 next_id u64
 latest ?SubmissionId
}
pub struct RecordRef['a] {pub: id SubmissionId record &'a SubmissionRecord}
pub fn new_session(transport SubmissionTransport) SessionSubmissions {return SessionSubmissions{transport_value:transport}}
pub fn (session &'a SessionSubmissions) transport['a]() &'a SubmissionTransport {return &session.transport_value}
pub fn (session &'a SessionSubmissions) receipt_transport['a]() ?&'a arc.Arc[ReceiptSessionSubmissions] {
 if session.transport_value.kind!=.receipt {return none}
 if session.transport_value.service.len>0 {return &session.transport_value.service[0]}
 return none
}
fn (session &SessionSubmissions) index(id SubmissionId) ?int {for i in 0..session.records.len {if session.records[i].id==id {return i}};return none}
pub fn (session &'a SessionSubmissions) get['a](id SubmissionId) ?&'a SubmissionRecord {
 i:=session.index(id) or {return none}
 return &session.records[i].record
}
pub fn (session &SessionSubmissions) latest_id() ?SubmissionId {return session.latest}
pub fn (session &SessionSubmissions) has_unsettled() bool {for i in 0..session.records.len {if session.records[i].record.is_unsettled() {return true}};return false}
pub fn (session &SessionSubmissions) pending_receipt_ids() []SubmissionId {
 mut out:=[]SubmissionId{}
 for i in 0..session.records.len {if session.records[i].record.state.kind==.pending {out << session.records[i].id}}
 return out
}
pub fn (session &'a SessionSubmissions) recoverable['a]() []RecordRef['a] {
 mut out:=[]RecordRef['a]{}
 if session.receipt_transport()==none {return out}
 for i in 0..session.records.len {if session.records[i].record.is_recoverable() {out << RecordRef['a]{id:session.records[i].id,record:&session.records[i].record}}}
 return out
}
pub fn (mut session SessionSubmissions) register(content arc.Arc[[]ContentBlock]) SubmissionId {
 session.next_id++
 id:=SubmissionId{value:session.next_id}
 session.latest=id
 session.prune()
 session.records << RecordEntry{id:id,record:SubmissionRecord{content:content,state:SubmissionState{kind:.pending}}}
 return id
}
pub fn (mut session SessionSubmissions) track(id SubmissionId,task Task,disconnect_sender ?SignalSender) {
 i:=session.index(id) or {drop_owned(task);drop_owned(disconnect_sender);return}
 session.records[i].record.task=task
 session.records[i].record.disconnect_sender=disconnect_sender
}
pub fn (mut session SessionSubmissions) settle(id SubmissionId,state SubmissionState) bool {
 mut changed:=false
 if i:=session.index(id) {
  session.records[i].record.disconnect_sender=none
  if session.records[i].record.state.kind==.disconnected {
   // A ready receipt can race with disconnect cleanup. Retain its
   // acceptance evidence without reopening the disconnected record.
   if session.records[i].record.state.receipt==none && state.kind==.accepted {
    if receipt:=clone_receipt(&state) {session.records[i].record.state.receipt=receipt;changed=true}
   }
   drop_owned(state)
  } else {session.records[i].record.state=state;changed=true}
 } else {drop_owned(state)}
 session.prune()
 return changed
}
pub fn (mut session SessionSubmissions) disconnect() []SubmissionId {
 mut changed:=[]SubmissionId{}
 if session.receipt_transport()==none {return changed}
 for i in 0..session.records.len {
  kind:=session.records[i].record.state.kind
  if kind!=.pending && !(kind==.accepted && !session.records[i].record.state.echoed) {continue}
  receipt:=if kind==.accepted {clone_receipt(&session.records[i].record.state)} else {none}
  session.records[i].record.state=SubmissionState{kind:.disconnected,receipt:receipt}
  if sender:=session.records[i].record.disconnect_sender {
   if !sender.send(true) {log.debug('Submission already finished before disconnect notification')}
  }
  session.records[i].record.disconnect_sender=none
  changed << session.records[i].id
 }
 return changed
}
pub fn (mut session SessionSubmissions) observe_echo(message_id &string) []SubmissionId {
 mut changed:=[]SubmissionId{}
 for i in 0..session.records.len {
  if session.records[i].record.state.kind!=.accepted || session.records[i].record.state.echoed {continue}
  if receipt_matches(&session.records[i].record.state,message_id) {
   session.records[i].record.state.echoed=true
   changed << session.records[i].id
  }
 }
 session.prune()
 return changed
}
// Read through an immutable borrow. Extracting from a mutable Option projection
// takes its payload in current V ownership mode, which would erase the receipt.
fn clone_receipt(state &SubmissionState) ?PromptResponse {
 if receipt:=state.receipt {return receipt.clone()}
 return none
}
fn receipt_matches(state &SubmissionState,message_id &string) bool {
 if receipt:=state.receipt {return receipt.message_id==*message_id}
 return false
}
pub fn (mut session SessionSubmissions) forget(id SubmissionId) bool {
 i:=session.index(id) or {return false}
 if session.records[i].record.is_unsettled() {return false}
 session.records.delete(i)
 if latest:=session.latest {if latest==id {session.latest=none}}
 return true
}
pub fn (mut session SessionSubmissions) prune() {
 retain_recoverable:=session.receipt_transport()!=none
 mut i:=0
 for i<session.records.len {
  latest:=if id:=session.latest {session.records[i].id==id} else {false}
  keep:=latest || session.records[i].record.is_unsettled() || (retain_recoverable && session.records[i].record.is_recoverable())
  if keep {i++} else {session.records.delete(i)}
 }
}
