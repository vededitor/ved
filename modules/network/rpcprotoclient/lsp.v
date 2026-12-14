// SPDX-License-Identifier: GPL-3.0-or-later
module rpcprotoclient
import sync.arc

fn register_request(registry &RequestRegistry) (u64,arc.Arc[PendingState]) {
 state:=registry.owner.get();id:=state.next.add(1)
 owner:=arc.new(PendingState{})
 mut locked:=unsafe{&RegistryState(state)};locked.mutex.lock();defer{locked.mutex.unlock()}
 locked.entries<<RegistryEntry{id:id,value:owner.clone()}
 return id,owner
}
fn remove_request(registry &RequestRegistry,id u64) ?arc.Arc[PendingState] {
 state:=registry.owner.get();mut locked:=unsafe{&RegistryState(state)};locked.mutex.lock();defer{locked.mutex.unlock()}
 for i,entry in locked.entries{if entry.id==id{owner:=entry.value.clone();locked.entries.delete(i);return owner}}
 return none
}
fn complete_pending(pending &arc.Arc[PendingState],response ?ResponseSet,failure string,cancelled bool){
 state:=pending.get();mut locked:=unsafe{&PendingState(state)};locked.mutex.lock();defer{locked.mutex.unlock()}
 if locked.done{return};locked.response=response;locked.failure=failure;locked.cancelled=cancelled;locked.done=true
}
pub enum PollKind {pending ready failed}
pub struct LspPoll implements Owned {pub: kind PollKind response ?ResponseSet error_message string}
pub struct LspFuture implements Owned,Drop {
 registry RequestRegistry @[required]
 pending arc.Arc[PendingState] @[required]
pub:
 request_id u64
mut:
 expected string
 deadline_ms i64
 completed bool
}
@[markused]
pub fn (mut future LspFuture) drop(){if owner:=remove_request(&future.registry,future.request_id){drop_owned(owner)};future.pending.drop();future.registry.drop();drop_owned(future.expected)}
pub fn (client &AnyProtoClient) request_lsp(project_id u64,server_id ?u64,timeout_ms i64,request Envelope,expected_response string) LspFuture{return request_lsp_impl(client,project_id,server_id,timeout_ms,request,expected_response)}
fn request_lsp_impl(client &AnyProtoClient,project_id u64,server_id ?u64,timeout_ms i64,request Envelope,expected_response string) LspFuture {
 state:=client.owner.get();registry:=state.registry.clone();id,pending:=register_request(&registry)
 query:=Envelope{message_type:'LspQuery',payload:request.payload.clone(),lsp_request_type:request.message_type.clone(),project_id:project_id,server_id:server_id,lsp_request_id:id}
 expected_ack:='Ack'
 if _:=client.request(query,&expected_ack){}else{if removed:=remove_request(&registry,id){drop_owned(removed)};complete_pending(&pending,none,'sending LSP proto request: '+err.msg(),false)}
 return LspFuture{registry:registry,pending:pending,request_id:id,expected:expected_response,deadline_ms:state.client.get().now_ms()+timeout_ms}
}
pub fn (mut future LspFuture) poll(now_ms i64) LspPoll{return poll_lsp(mut future,now_ms)}
fn poll_lsp(mut future LspFuture,now_ms i64) LspPoll {
 assert !future.completed
 state:=future.pending.get();mut locked:=unsafe{&PendingState(state)};locked.mutex.lock()
 if !locked.done{
  locked.mutex.unlock()
  if now_ms<future.deadline_ms{return LspPoll{kind:.pending}}
  if removed:=remove_request(&future.registry,future.request_id){drop_owned(removed)}
  future.completed=true;return LspPoll{kind:.ready}
 }
 failure:=locked.failure.clone();cancelled:=locked.cancelled
 response:=if value:=locked.response{?ResponseSet(value.clone())}else{none}
 locked.mutex.unlock()
 if removed:=remove_request(&future.registry,future.request_id){drop_owned(removed)}
 future.completed=true
 if cancelled{return LspPoll{kind:.ready}}
 if failure.len>0{return LspPoll{kind:.failed,error_message:failure}}
 if value:=response{for item in value.responses{if item.envelope.message_type!=future.expected{return LspPoll{kind:.failed,error_message:'converting LSP proto response: received response of the wrong type'}}};return LspPoll{kind:.ready,response:value.clone()}}
 return LspPoll{kind:.ready}
}
pub fn (client &AnyProtoClient) send_lsp_response(project_id u64,peer_id u64,request_id u64,responses []ServerResponse) ! {
 client.send(Envelope{message_type:'LspQueryResponse',project_id:project_id,peer_id:peer_id,lsp_request_id:request_id,responses:responses})!
}
pub fn (client &AnyProtoClient) handle_lsp_response(envelope Envelope){handle_lsp_response_impl(client,envelope)}
fn handle_lsp_response_impl(client &AnyProtoClient,envelope Envelope){
 pending:=remove_request(&client.owner.get().registry,envelope.lsp_request_id) or{return}
 mut responses:=[]TypedResponse{}
 for server in envelope.responses{
  if response:=server.response{
   // Every variant of the source proto sum follows the same metadata-preserving
   // to_any_envelope projection; missing response payloads are skipped.
   match response.kind{
    .references,.document_color,.hover,.code_actions,.signature_help,.code_lens,.document_diagnostics,.definition,.edit_prediction_definition,.declaration,.type_definition,.edit_prediction_type_definition,.implementation,.inlay_hints,.semantic_tokens,.folding_ranges,.document_symbols,.document_links,.prepare_call_hierarchy,.incoming_calls,.outgoing_calls{responses<<TypedResponse{server_id:server.server_id,envelope:to_any_envelope(&envelope,&response)}}
   }
  }
 }
 complete_pending(&pending,ResponseSet{metadata:envelope.metadata,responses:responses},'',false)
}
pub fn (client &AnyProtoClient) cancel_lsp_response(request_id u64){if pending:=remove_request(&client.owner.get().registry,request_id){complete_pending(&pending,none,'',true)}}
pub fn (client &AnyProtoClient) fail_lsp_response(request_id u64,message string){if pending:=remove_request(&client.owner.get().registry,request_id){complete_pending(&pending,none,'waiting for LSP proto response: '+message,false)}}
