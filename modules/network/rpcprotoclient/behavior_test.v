module rpcprotoclient
import sync.arc
#include "@VMODROOT/modules/network/rpcprotoclient/fixture.h"
fn C.rpc_reset()
fn C.rpc_send(int,int,u32)
fn C.rpc_fail(int)
fn C.rpc_failed() int
fn C.rpc_step() int
fn C.rpc_sent_count() int
fn C.rpc_error_count() int
fn C.rpc_end_count() int
fn C.rpc_response() u32
fn C.rpc_release(u64)
fn C.rpc_release_count() int
fn release_test(id u64){C.rpc_release(id)}
fn no_release(_ u64){}
fn fixture_request(_ &Handle,envelope Envelope,_ &string) !Envelope{
 if C.rpc_failed()==2{return error('offline')}
 if envelope.message_type=='LspQuery' && envelope.payload=='hover-query'{assert envelope.lsp_request_type=='GetHover'}
 return Envelope{message_type:if envelope.message_type=='LspQuery'{'Ack'}else{'Response'},payload:envelope.payload.clone()}
}
fn fixture_send(_ &Handle,envelope Envelope,_ &string) !{C.rpc_send(int(envelope.message_type=='Error'),int(envelope.message_type=='EndStream'),envelope.responding_to or{u32(0)})}
fn make_client() AnyProtoClient{return new_client_with_registry(arc.new(Transport{native:handle(1,release_test),handlers:new_router(),request_fn:fixture_request,send_fn:fixture_send,via_collab:true,wsl_interop:true}),new_registry())}
fn request_callback(_ &Handle,entity &Entity,message Envelope) !Envelope{assert entity.id()==10;return Envelope{message_type:'Response',payload:message.payload.clone()}}
fn message_callback(_ &Handle,entity &Entity,message Envelope) !{assert entity.id()==10;assert message.payload=='msg'}
fn fixture_stream_next(_ &Handle) !EnvelopeOption{step:=C.rpc_step();if step==0{return EnvelopeOption{value:Envelope{message_type:'Row',payload:'first'}}};if C.rpc_failed()==1{return error('stream failed')};return EnvelopeOption{}}
fn stream_callback(_ &Handle,_ &Entity,message Envelope) !EnvelopeStream{drop_owned(message);return EnvelopeStream{owner:handle(3,release_test),next_fn:fixture_stream_next}}
fn test_request_routing_flags_and_wrong_type(){
 C.rpc_reset();client:=make_client();assert client.is_via_collab() && client.has_wsl_interop()
 expected:='Response';response:=client.request(Envelope{message_type:'Request',payload:'abc'},&expected) or{panic(err)};assert response.payload=='abc'
 wrong:='Other';if _:=client.request(Envelope{message_type:'Request'},&wrong){assert false}else{assert err.msg()=='received response of the wrong type'}
 client.send_response(42,Envelope{message_type:'Response'}) or{panic(err)};assert C.rpc_response()==42
}
fn test_lsp_ids_response_metadata_timeout_and_failure(){
 C.rpc_reset();client:=make_client()
 mut first:=client.request_lsp(1,none,10,Envelope{message_type:'GetHover',payload:'hover-query'},'GetHoverResponse')
 mut second:=client.request_lsp(1,none,10,Envelope{message_type:'GetHover'},'GetHoverResponse')
 assert second.request_id==first.request_id+1 && client.pending_count()==2
 assert first.poll(0).kind==.pending
 client.handle_lsp_response(Envelope{message_type:'LspQueryResponse',lsp_request_id:first.request_id,metadata:Metadata{sender_id:u64(5),original_sender_id:u64(6),message_id:99,received_at:7},responses:[ServerResponse{server_id:1},ServerResponse{server_id:2,response:ResponsePayload{kind:.hover,message_type:'GetHoverResponse',payload:'answer'}}]})
 result:=first.poll(1);assert result.kind==.ready;response:=result.response or{panic('missing response')};assert response.responses.len==1 && response.responses[0].server_id==2
 assert response.metadata.message_id==99 && response.responses[0].envelope.metadata.original_sender_id or{u64(0)}==6
 assert second.poll(10).response==none && client.pending_count()==0
 C.rpc_fail(2);mut failed:=client.request_lsp(1,none,1,Envelope{message_type:'GetHover'},'GetHoverResponse');failure:=failed.poll(0);assert failure.kind==.failed && failure.error_message.contains('sending LSP proto request: offline');assert client.pending_count()==0
}
fn test_lsp_conversion_and_sender_failure_context(){
 C.rpc_reset();client:=make_client();mut future:=client.request_lsp(1,none,10,Envelope{message_type:'Query'},'Wanted')
 client.handle_lsp_response(Envelope{lsp_request_id:future.request_id,responses:[ServerResponse{response:ResponsePayload{kind:.definition,message_type:'Other'}}]})
 assert future.poll(0).error_message.contains('converting LSP proto response')
 mut another:=client.request_lsp(1,none,10,Envelope{},'Wanted');client.fail_lsp_response(another.request_id,'failure'.to_owned());assert another.poll(0).error_message=='waiting for LSP proto response: failure'
}
fn test_direct_request_and_pending_entity_queue(){
 C.rpc_reset();client:=make_client();target:=entity('Buffer',handle(10,release_test))
 client.add_request_handler('Request',&target,Handler{owner:handle(2,release_test),kind:.request,entity_kind:'Buffer',request_fn:request_callback})
 router:=client.owner.get().client.get().message_handler_set()
 dispatch:=router.handle_message(Envelope{message_type:'Request',payload:'abc',metadata:Metadata{message_id:77}},client.clone()) or{panic('dispatch')};run_dispatch(dispatch) or{panic(err)};assert C.rpc_sent_count()==1 && C.rpc_response()==77
 client.add_entity_message_handler('Message',Handler{owner:handle(2,release_test),kind:.message,entity_kind:'Buffer',message_fn:message_callback})
 router.reserve_entity('Buffer',42)
 assert router.handle_message(Envelope{message_type:'Message',remote_entity_id:42,payload:'msg'},client.clone())==none
 assert router.pending_message_count()==1
 router.clear();assert router.pending_message_count()==0
}
fn run_stream_scope(fail bool){
 C.rpc_reset();C.rpc_fail(int(fail));client:=make_client();target:=entity('Buffer',handle(10,release_test));client.subscribe_to_entity(42,&target)
 client.add_entity_stream_request_handler('Stream',Handler{owner:handle(2,release_test),kind:.stream,entity_kind:'Buffer',stream_fn:stream_callback})
 router:=client.owner.get().client.get().message_handler_set();mut failure:=''
 run_dispatch(router.handle_message(Envelope{message_type:'Stream',remote_entity_id:42,metadata:Metadata{message_id:90}},client.clone()) or{panic('stream dispatch')}) or{failure=err.msg()};assert (failure=='stream failed')==fail
}
fn test_stream_terminal_error_excludes_end_stream(){run_stream_scope(true);assert C.rpc_sent_count()==2 && C.rpc_error_count()==1 && C.rpc_end_count()==0;run_stream_scope(false);assert C.rpc_sent_count()==2 && C.rpc_end_count()==1 && C.rpc_error_count()==0}
fn dropped_future_scope(client &AnyProtoClient){future:=client.request_lsp(1,none,10,Envelope{},'Response');assert future.request_id>=0;assert client.pending_count()==1}
fn weak_entity_scope(client &AnyProtoClient){target:=entity('Buffer',handle(10,release_test));client.subscribe_to_entity(42,&target)}
fn test_cancellation_and_weak_entities(){C.rpc_reset();client:=make_client();dropped_future_scope(&client);assert client.pending_count()==0;weak_entity_scope(&client);assert C.rpc_release_count()==1;client.add_entity_message_handler('Message',Handler{owner:handle(2,no_release),kind:.message,entity_kind:'Buffer',message_fn:message_callback});router:=client.owner.get().client.get().message_handler_set();assert router.handle_message(Envelope{message_type:'Message',remote_entity_id:42},client.clone())==none}
