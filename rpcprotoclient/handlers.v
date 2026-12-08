// SPDX-License-Identifier: GPL-3.0-or-later
module rpcprotoclient
import sync
import sync.arc

pub enum HandlerKind {message request stream}
pub struct Handler implements Owned {pub:
 owner Handle @[required]
 kind HandlerKind
 entity_kind string
 request_fn fn (&Handle,&Entity,Envelope) !Envelope = missing_handler_request
 message_fn fn (&Handle,&Entity,Envelope) ! = missing_handler_message
 stream_fn fn (&Handle,&Entity,Envelope) !EnvelopeStream = missing_handler_stream
}
fn missing_handler_request(_ &Handle,_ &Entity,message Envelope) !Envelope{drop_owned(message);return error('missing entity request callback')}
fn missing_handler_message(_ &Handle,_ &Entity,message Envelope) !{drop_owned(message);return error('missing entity message callback')}
fn missing_handler_stream(_ &Handle,_ &Entity,message Envelope) !EnvelopeStream{drop_owned(message);return error('missing entity stream callback')}
struct Registration implements Owned {message_type string handler arc.Arc[Handler] @[required]}
struct DirectEntity implements Owned {message_type string entity WeakEntity @[required]}
struct EntityType {message_type string entity_type string}
struct Extractor {message_type string extract fn (&Envelope) u64 @[required]}
pub struct EntityMessageSubscriber implements Owned {pub: entity_type string remote_id u64 mut: entities []WeakEntity pending []Envelope is_pending bool}
pub fn (subscriber &EntityMessageSubscriber) debug() string{if subscriber.is_pending{return 'EntityMessageSubscriber::Pending { envelopes: '+subscriber.pending.map(it.message_type).join(', ')+' }'};return 'EntityMessageSubscriber::Entity { handle: ${subscriber.remote_id} }'}
struct HandlerState implements Drop {mut: mutex &sync.Mutex=sync.new_mutex() registrations []Registration direct []DirectEntity types []EntityType extractors []Extractor subscribers []EntityMessageSubscriber}
@[markused]
fn (mut state HandlerState) drop(){drop_owned(state.registrations);drop_owned(state.direct);drop_owned(state.types);drop_owned(state.extractors);drop_owned(state.subscribers);state.mutex.destroy();unsafe{free(state.mutex)}}
pub struct Router implements Owned,IClone,Drop {owner arc.Arc[HandlerState] @[required]}
pub fn new_router() Router{return Router{owner:arc.new(HandlerState{})}}
pub fn (router &Router) clone() Router{return Router{owner:router.owner.clone()}}
@[markused]
pub fn (mut router Router) drop(){router.owner.drop()}
pub fn (router &Router) clear(){state:=router.owner.get();mut locked:=unsafe{&HandlerState(state)};locked.mutex.lock();defer{locked.mutex.unlock()};locked.registrations.clear();locked.direct.clear();locked.subscribers.clear();locked.extractors.clear()}
pub fn (router &Router) add_message_handler(message_type string,entity WeakEntity,handler arc.Arc[Handler]){register_direct(router,message_type,entity,handler)}
fn register_direct(router &Router,message_type string,entity WeakEntity,handler arc.Arc[Handler]){
 state:=router.owner.get();mut locked:=unsafe{&HandlerState(state)};locked.mutex.lock();defer{locked.mutex.unlock()}
 for entry in locked.registrations{if entry.message_type==message_type{panic('registered handler for the same message twice')}}
 locked.direct<<DirectEntity{message_type:message_type.clone(),entity:entity};locked.registrations<<Registration{message_type:message_type,handler:handler}
}
pub fn (router &Router) add_entity_message_handler(message_type string,entity_type string,extract fn (&Envelope) u64,handler arc.Arc[Handler]){register_entity(router,message_type,entity_type,extract,handler)}
fn register_entity(router &Router,message_type string,entity_type string,extract fn (&Envelope) u64,handler arc.Arc[Handler]){
 state:=router.owner.get();mut locked:=unsafe{&HandlerState(state)};locked.mutex.lock();defer{locked.mutex.unlock()}
 for entry in locked.registrations{if entry.message_type==message_type{panic('registered handler for the same message twice')}}
 mut has_extractor:=false;for entry in locked.extractors{if entry.message_type==message_type{has_extractor=true}}
 if !has_extractor{locked.extractors<<Extractor{message_type:message_type.clone(),extract:extract}}
 mut type_index:=-1;for i,entry in locked.types{if entry.message_type==message_type{type_index=i;break}}
 if type_index<0{locked.types<<EntityType{message_type:message_type.clone(),entity_type:entity_type}}else{locked.types[type_index]=EntityType{message_type:message_type.clone(),entity_type:entity_type}}
 locked.registrations<<Registration{message_type:message_type,handler:handler}
}
pub struct Dispatch implements Owned {handler arc.Arc[Handler] @[required] entity Entity @[required] message Envelope client AnyProtoClient @[required]}
pub fn (router &Router) handle_message(message Envelope,client AnyProtoClient) ?Dispatch{return prepare_dispatch(router,message,client)}
fn prepare_dispatch(router &Router,message Envelope,client AnyProtoClient) ?Dispatch {
 state:=router.owner.get();mut locked:=unsafe{&HandlerState(state)};locked.mutex.lock();defer{locked.mutex.unlock()}
 mut index:=-1;for i,entry in locked.registrations{if entry.message_type==message.message_type{index=i;break}};if index<0{return none}
 handler:=locked.registrations[index].handler.clone()
 for entry in locked.direct{if entry.message_type==message.message_type{entity:=entry.entity.upgrade() or{return none};return Dispatch{handler:handler,entity:entity,message:message,client:client}}}
 mut type_name:='';mut has_type:=false;for entry in locked.types{if entry.message_type==message.message_type{type_name=entry.entity_type.clone();has_type=true;break}};if !has_type{return none}
 mut id:=u64(0);mut has_id:=false;for entry in locked.extractors{if entry.message_type==message.message_type{id=entry.extract(&message);has_id=true;break}};if !has_id{return none}
 for mut subscriber in locked.subscribers{if subscriber.entity_type==type_name && subscriber.remote_id==id{if subscriber.is_pending{subscriber.pending<<message;return none};if subscriber.entities.len==0{return none};entity:=subscriber.entities[0].upgrade() or{return none};return Dispatch{handler:handler,entity:entity,message:message,client:client}}}
 return none
}
pub fn (dispatch Dispatch) run() !{run_dispatch(dispatch)!}
pub fn run_dispatch(dispatch Dispatch) ! {
 handler:=dispatch.handler.get();assert handler.entity_kind==dispatch.entity.kind();request_id:=dispatch.message.metadata.message_id
 if handler.kind==.message{handler.message_fn(&handler.owner,&dispatch.entity,dispatch.message)!;return}
 if handler.kind==.request{
  response:=handler.request_fn(&handler.owner,&dispatch.entity,dispatch.message) or {message:=err.msg();dispatch.client.send_response(request_id,Envelope{message_type:'Error',payload:message.clone()})!;return error(message)}
  dispatch.client.send_response(request_id,response)!;return
 }
 // An Error response is itself a terminal stream frame on
 // both transports (Peer and ChannelClient), so we don't
 // need to follow it with an EndStream.
 stream:=handler.stream_fn(&handler.owner,&dispatch.entity,dispatch.message) or {message:=err.msg();dispatch.client.send_response(request_id,Envelope{message_type:'Error',payload:message.clone()})!;return error(message)}
 for {item:=stream.next() or {message:=err.msg();dispatch.client.send_response(request_id,Envelope{message_type:'Error',payload:message.clone()})!;return error(message)};response:=item.value or{break};dispatch.client.send_response(request_id,response)!}
 dispatch.client.send_response(request_id,Envelope{message_type:'EndStream'})!
}
fn remote_id(envelope &Envelope) u64{return envelope.remote_entity_id}
pub fn (client &AnyProtoClient) add_request_handler(message_type string,entity &Entity,handler Handler){assert handler.kind==.request;client.owner.get().client.get().handlers.add_message_handler(message_type,entity.downgrade(),arc.new(handler))}
pub fn (client &AnyProtoClient) add_entity_request_handler(message_type string,handler Handler){assert handler.kind==.request;name:=handler.entity_kind.clone();client.owner.get().client.get().handlers.add_entity_message_handler(message_type,name,remote_id,arc.new(handler))}
pub fn (client &AnyProtoClient) add_entity_stream_request_handler(message_type string,handler Handler){assert handler.kind==.stream;name:=handler.entity_kind.clone();client.owner.get().client.get().handlers.add_entity_message_handler(message_type,name,remote_id,arc.new(handler))}
pub fn (client &AnyProtoClient) add_entity_message_handler(message_type string,handler Handler){assert handler.kind==.message;name:=handler.entity_kind.clone();client.owner.get().client.get().handlers.add_entity_message_handler(message_type,name,remote_id,arc.new(handler))}
pub fn (client &AnyProtoClient) subscribe_to_entity(remote_id u64,entity &Entity){subscribe_to_entity_impl(&client.owner.get().client.get().handlers,remote_id,entity)}
fn subscribe_to_entity_impl(router &Router,remote_id u64,entity &Entity){
 state:=router.owner.get();mut locked:=unsafe{&HandlerState(state)};locked.mutex.lock();defer{locked.mutex.unlock()};kind:=entity.kind()
 for subscriber in locked.subscribers{if subscriber.entity_type==kind && subscriber.remote_id==remote_id{panic('already subscribed to entity')}}
 locked.subscribers<<EntityMessageSubscriber{entity_type:kind,remote_id:remote_id,entities:[entity.downgrade()]}
}
pub fn (router &Router) reserve_entity(entity_type string,remote_id u64){state:=router.owner.get();mut locked:=unsafe{&HandlerState(state)};locked.mutex.lock();defer{locked.mutex.unlock()};for sub in locked.subscribers{if sub.entity_type==entity_type && sub.remote_id==remote_id{panic('already subscribed to entity')}};locked.subscribers<<EntityMessageSubscriber{entity_type:entity_type,remote_id:remote_id,is_pending:true}}
pub fn (router &Router) pending_message_count() int{state:=router.owner.get();mut locked:=unsafe{&HandlerState(state)};locked.mutex.lock();defer{locked.mutex.unlock()};mut count:=0;for sub in locked.subscribers{count+=sub.pending.len};return count}
