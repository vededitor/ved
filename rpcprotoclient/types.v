// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/rpc/src/proto_client.rs.
module rpcprotoclient
import sync
import sync.arc
pub struct Metadata {pub: sender_id ?u64 original_sender_id ?u64 message_id u32 received_at i64}
pub struct Envelope implements IClone {pub mut:
 message_type string payload string id u32 responding_to ?u32 remote_entity_id u64 metadata Metadata
 project_id u64 server_id ?u64 lsp_request_id u64 lsp_request_type string peer_id ?u64 responses []ServerResponse
}
pub struct ServerResponse implements IClone {pub: server_id u64 response ?ResponsePayload}
pub struct ResponsePayload implements IClone {pub: kind LspResponseKind message_type string payload string}
pub enum LspResponseKind {references document_color hover code_actions signature_help code_lens document_diagnostics definition edit_prediction_definition declaration type_definition edit_prediction_type_definition implementation inlay_hints semantic_tokens folding_ranges document_symbols document_links prepare_call_hierarchy incoming_calls outgoing_calls}
pub struct TypedResponse implements IClone {pub: server_id u64 envelope Envelope}
pub struct ResponseSet implements IClone {pub: metadata Metadata responses []TypedResponse}
pub struct NativeLease implements Drop {pub: id u64 release fn (u64) @[required]}
@[markused]
pub fn (mut lease NativeLease) drop(){lease.release(lease.id)}
pub struct Handle implements Owned,IClone,Drop {owner arc.Arc[NativeLease] @[required]}
pub fn handle(id u64,release fn (u64)) Handle{return Handle{owner:arc.new(NativeLease{id:id,release:release})}}
pub fn (h &Handle) clone() Handle{return Handle{owner:h.owner.clone()}}
pub fn (h &Handle) id() u64{return h.owner.get().id}
@[markused]
pub fn (mut h Handle) drop(){h.owner.drop()}
pub struct EntityData {pub: kind string native Handle @[required]}
pub struct Entity implements Owned,IClone,Drop {owner arc.Arc[EntityData] @[required]}
pub fn entity(kind string,native Handle) Entity{return Entity{owner:arc.new(EntityData{kind:kind,native:native})}}
pub fn (e &Entity) clone() Entity{return Entity{owner:e.owner.clone()}}
pub fn (e &Entity) id() u64{return e.owner.get().native.id()}
pub fn (e &Entity) kind() string{return e.owner.get().kind.clone()}
@[markused]
pub fn (mut e Entity) drop(){e.owner.drop()}
pub struct WeakEntity implements Owned,IClone,Drop {owner arc.Weak[EntityData] @[required]}
pub fn (e &Entity) downgrade() WeakEntity{return WeakEntity{owner:e.owner.downgrade()}}
pub fn (e &WeakEntity) clone() WeakEntity{return WeakEntity{owner:e.owner.clone()}}
pub fn (e &WeakEntity) upgrade() ?Entity{owner:=e.owner.upgrade() or{return none};return Entity{owner:owner}}
@[markused]
pub fn (mut e WeakEntity) drop(){e.owner.drop()}
pub struct EnvelopeOption {pub: value ?Envelope}
pub struct EnvelopeStream implements Owned {pub: owner Handle @[required] next_fn fn (&Handle) !EnvelopeOption @[required]}
pub fn (stream &EnvelopeStream) next() !EnvelopeOption{return stream.next_fn(&stream.owner)}
pub struct TypedStream implements Owned {pub: stream EnvelopeStream @[required] expected string}
pub fn (stream &TypedStream) next() !EnvelopeOption{out:=stream.stream.next()!;if value:=out.value{if value.message_type!=stream.expected{return error('received response of the wrong type')};return EnvelopeOption{value:value.clone()}};return EnvelopeOption{}}

pub struct Transport {pub:
 native Handle @[required]
 handlers Router @[required]
 request_fn fn (&Handle,Envelope,&string) !Envelope = missing_request
 request_stream_fn fn (&Handle,Envelope,&string) !EnvelopeStream = missing_stream
 send_fn fn (&Handle,Envelope,&string) ! = missing_send
 send_response_fn fn (&Handle,Envelope,&string) ! = missing_send
 via_collab bool wsl_interop bool
 now_ms fn () i64 = zero_time
}
fn missing_request(_ &Handle,envelope Envelope,request_type &string) !Envelope{drop_owned(envelope);return error('missing ProtoClient.request adapter: ${request_type}')}
fn missing_stream(_ &Handle,envelope Envelope,request_type &string) !EnvelopeStream{return error('stream requests are not supported for ${request_type}: ${envelope.payload}')}
fn missing_send(_ &Handle,envelope Envelope,message_type &string) !{drop_owned(envelope);return error('missing ProtoClient.send adapter: ${message_type}')}
fn zero_time() i64{return 0}
pub fn (transport &Transport) request(envelope Envelope,request_type &string) !Envelope{return transport.request_fn(&transport.native,envelope,request_type)}
pub fn (transport &Transport) request_stream(envelope Envelope,request_type &string) !EnvelopeStream{return transport.request_stream_fn(&transport.native,envelope,request_type)}
pub fn (transport &Transport) send(envelope Envelope,message_type &string) !{transport.send_fn(&transport.native,envelope,message_type)!}
pub fn (transport &Transport) send_response(envelope Envelope,message_type &string) !{transport.send_response_fn(&transport.native,envelope,message_type)!}
pub fn (transport &Transport) message_handler_set() Router{return transport.handlers.clone()}
pub fn (transport &Transport) is_via_collab() bool{return transport.via_collab}
pub fn (transport &Transport) has_wsl_interop() bool{return transport.wsl_interop}

struct PendingState implements Drop {mut: mutex &sync.Mutex=sync.new_mutex() done bool cancelled bool response ?ResponseSet failure string}
@[markused]
fn (mut state PendingState) drop(){drop_owned(state.response);drop_owned(state.failure);state.mutex.destroy();unsafe{free(state.mutex)}}
struct RegistryEntry {id u64 value arc.Arc[PendingState] @[required]}
struct RegistryState implements Drop {next arc.Atomic[u64] @[required] mut: mutex &sync.Mutex=sync.new_mutex() entries []RegistryEntry}
@[markused]
fn (mut state RegistryState) drop(){drop_owned(state.entries);state.next.drop();state.mutex.destroy();unsafe{free(state.mutex)}}
pub struct RequestRegistry implements Owned,IClone,Drop {owner arc.Arc[RegistryState] @[required]}
pub fn new_registry() RequestRegistry{return RequestRegistry{owner:arc.new(RegistryState{next:arc.new_atomic(u64(0))})}}
pub fn (r &RequestRegistry) clone() RequestRegistry{return RequestRegistry{owner:r.owner.clone()}}
@[markused]
pub fn (mut r RequestRegistry) drop(){r.owner.drop()}
const shared_registry = new_registry()
struct State {client arc.Arc[Transport] @[required] registry RequestRegistry @[required]}
pub struct AnyProtoClient implements Owned,IClone,Drop {owner arc.Arc[State] @[required]}
pub fn new_client(client arc.Arc[Transport]) AnyProtoClient{return new_client_with_registry(client,shared_registry.clone())}
pub fn client_from(client arc.Arc[Transport]) AnyProtoClient{return new_client(client)}
pub fn new_client_with_registry(client arc.Arc[Transport],registry RequestRegistry) AnyProtoClient{return AnyProtoClient{owner:arc.new(State{client:client,registry:registry})}}
pub fn (client &AnyProtoClient) clone() AnyProtoClient{return AnyProtoClient{owner:client.owner.clone()}}
@[markused]
pub fn (mut client AnyProtoClient) drop(){client.owner.drop()}
pub fn (client &AnyProtoClient) is_via_collab() bool{return client.owner.get().client.get().is_via_collab()}
pub fn (client &AnyProtoClient) has_wsl_interop() bool{return client.owner.get().client.get().has_wsl_interop()}
pub fn (client &AnyProtoClient) debug() string {return 'State { next_lsp_request_id: ${client.owner.get().registry.owner.get().next.load()}, request_ids: ${client.pending_count()}, .. }'}
pub fn (client &AnyProtoClient) pending_count() int{state:=client.owner.get().registry.owner.get();mut locked:=unsafe{&RegistryState(state)};locked.mutex.lock();defer{locked.mutex.unlock()};return locked.entries.len}
pub fn (client &AnyProtoClient) request(request Envelope,expected_response &string) !Envelope {
 mut outgoing:=request;name:=outgoing.message_type.clone();outgoing.id=0;outgoing.responding_to=none;response:=client.owner.get().client.get().request(outgoing,&name)!
 if response.message_type!=*expected_response{return error('received response of the wrong type')};return response
}
pub fn (client &AnyProtoClient) request_stream(request Envelope,expected_response string) !TypedStream {
 mut outgoing:=request;name:=outgoing.message_type.clone();outgoing.id=0;outgoing.responding_to=none;stream:=client.owner.get().client.get().request_stream(outgoing,&name)!
 return TypedStream{stream:stream,expected:expected_response}
}
pub fn (client &AnyProtoClient) send(request Envelope) !{mut outgoing:=request;name:=outgoing.message_type.clone();outgoing.id=0;outgoing.responding_to=none;client.owner.get().client.get().send(outgoing,&name)!}
pub fn (client &AnyProtoClient) send_response(request_id u32,response Envelope) !{mut outgoing:=response;name:=outgoing.message_type.clone();outgoing.id=0;outgoing.responding_to=request_id;client.owner.get().client.get().send(outgoing,&name)!}
pub fn to_any_envelope(parent &Envelope,response &ResponsePayload) Envelope{return Envelope{message_type:response.message_type.clone(),payload:response.payload.clone(),metadata:parent.metadata}}
