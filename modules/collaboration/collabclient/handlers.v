// SPDX-License-Identifier: GPL-3.0-or-later
module collabclient

import sync.arc
import modules.remote.remoteclient

pub struct EntityData implements Owned, Drop {
pub:
	type_name string
	resource  remoteclient.NativeHandle
}

@[markused]
pub fn (mut value EntityData) drop() {
	value.resource.drop()
	unsafe { value.type_name.free() }
}

pub struct Entity implements Owned, IClone, Drop {
	owner arc.Arc[EntityData]
}

pub fn entity(value EntityData) Entity { return Entity{ owner: arc.new(value) } }

pub fn (value &Entity) clone() Entity { return Entity{ owner: value.owner.clone() } }

@[markused]
pub fn (mut value Entity) drop() { value.owner.drop() }

pub struct WeakEntity implements Owned, IClone, Drop {
	owner arc.Weak[EntityData]
}

pub fn (value &Entity) downgrade() WeakEntity {
	return WeakEntity{ owner: value.owner.downgrade() }
}

pub fn (value &WeakEntity) clone() WeakEntity { return WeakEntity{ owner: value.owner.clone() } }

@[markused]
pub fn (mut value WeakEntity) drop() { value.owner.drop() }

pub fn (value &WeakEntity) upgrade() ?Entity {
	if owner := value.owner.upgrade() { return Entity{ owner: owner } }
	return none
}

struct Subscriber implements Owned, Drop {
mut:
	pending  bool = true
	messages []Envelope
	entities []WeakEntity
}

@[markused]
fn (mut value Subscriber) drop() {
	for i in 0 .. value.messages.len { value.messages[i].drop() }
	value.messages = []Envelope{}
	for i in 0 .. value.entities.len { value.entities[i].drop() }
	value.entities = []WeakEntity{}
}

pub struct Handler implements Owned, IClone, Drop {
pub mut:
	backend      Backend
	entity_type  string
	message_type string
	is_request   bool
}

pub fn (value &Handler) clone() Handler {
	return Handler{ backend: value.backend.clone(), entity_type: value.entity_type.clone(), message_type: value.message_type.clone(), is_request: value.is_request }
}

@[markused]
pub fn (mut value Handler) drop() {
	value.backend.drop()
	value.entity_type = ''
	value.message_type = ''
}

pub struct HandlerSet implements Owned, Drop {
mut:
	entities                     map[string]Subscriber
	entities_by_message_type     map[string]WeakEntity
	entity_types_by_message_type map[string]string
	message_handlers             map[string]Handler
}

@[markused]
pub fn (mut value HandlerSet) drop() {
	for key in value.entities.keys() { value.entities[key].drop() }
	value.entities = map[string]Subscriber{}
	for key in value.entities_by_message_type.keys() { value.entities_by_message_type[key].drop() }
	value.entities_by_message_type = map[string]WeakEntity{}
	value.entity_types_by_message_type = map[string]string{}
	for key in value.message_handlers.keys() { value.message_handlers[key].drop() }
	value.message_handlers = map[string]Handler{}
}

fn entity_key(entity_type &string, id u64) string {
	return '${entity_type.len}:${*entity_type}:${id}'
}

pub enum SubscriptionKind {
	entity
	message
}

pub struct Subscription implements Owned, Drop {
mut:
	client arc.Weak[ClientData]
	kind   SubscriptionKind
	key    string
	active bool = true
}

@[markused]
pub fn (mut value Subscription) drop() {
	if value.active {
		C.zcc_lock()
		defer { C.zcc_unlock() }
		if owner := value.client.upgrade() {
			mut client := Client{ owner: owner }
			defer { client.drop() }
			mut data := unsafe { client.owner.get() }
			if value.kind == .entity {
				if value.key in data.handlers.entities {
					data.handlers.entities[value.key].drop()
					data.handlers.entities.delete(value.key)
				}
			} else {
				data.handlers.entity_types_by_message_type.delete(value.key)
				if value.key in data.handlers.message_handlers {
					data.handlers.message_handlers[value.key].drop()
					data.handlers.message_handlers.delete(value.key)
				}
			}
		}
		value.active = false
	}
	value.client.drop()
	value.key = ''
}

pub struct PendingEntitySubscription implements Owned, Drop {
mut:
	client      Client
	entity_type string
	remote_id   u64
	consumed    bool
}

@[markused]
pub fn (mut value PendingEntitySubscription) drop() {
	if !value.consumed {
		C.zcc_lock()
		defer { C.zcc_unlock() }
		mut data := unsafe { value.client.owner.get() }
		key := entity_key(&value.entity_type, value.remote_id)
		if key in data.handlers.entities {
			if data.handlers.entities[key].pending {
				for i in 0 .. data.handlers.entities[key].messages.len {
					data.host.log('unhandled message ${data.handlers.entities[key].messages[i].type_name}')
				}
			}
			data.handlers.entities[key].drop()
			data.handlers.entities.delete(key)
		}
		value.consumed = true
	}
	value.client.drop()
	value.entity_type = ''
}

pub fn (value &Client) subscribe_to_entity(entity_type string, remote_id u64) !PendingEntitySubscription {
	C.zcc_lock()
	defer { C.zcc_unlock() }
	mut data := unsafe { value.owner.get() }
	key := entity_key(&entity_type, remote_id)
	if key in data.handlers.entities { return error('already subscribed to entity') }
	data.handlers.entities[key] = Subscriber{}
	return PendingEntitySubscription{ client: value.clone(), entity_type: entity_type, remote_id: remote_id }
}

pub fn (subscription PendingEntitySubscription) set_entity(entity &Entity) !Subscription {
	mut value := subscription
	defer { value.drop() }
	C.zcc_lock()
	defer { C.zcc_unlock() }
	value.consumed = true
	mut data := unsafe { value.client.owner.get() }
	key := entity_key(&value.entity_type, value.remote_id)
	assert key in data.handlers.entities && data.handlers.entities[key].pending
	mut messages := data.handlers.entities[key].messages.clone()
	defer {
		for i in 0 .. messages.len { messages[i].drop() }
		messages = []Envelope{}
	}
	data.handlers.entities[key].drop()
	data.handlers.entities[key] = Subscriber{ pending: false, entities: [entity.downgrade()] }
	for i in 0 .. messages.len {
		data.host.log('handling queued rpc message. client_id:${value.client.id()}, sender_id:${messages[i].original_sender}, type:${messages[i].type_name}')
		value.client.handle_message(messages[i].clone())!
	}
	return Subscription{ client: value.client.owner.downgrade(), kind: .entity, key: key }
}

pub fn (value &Client) add_message_handler(entity WeakEntity, handler Handler) Subscription {
	return value.add_message_handler_impl(entity, handler)
}

pub fn (value &Client) add_message_handler_impl(entity WeakEntity, handler Handler) Subscription {
	mut owned := handler
	defer { owned.drop() }
	C.zcc_lock()
	defer { C.zcc_unlock() }
	mut data := unsafe { value.owner.get() }
	key := owned.message_type.clone()
	if key in data.handlers.entities_by_message_type {
		data.handlers.entities_by_message_type[key].drop()
	}
	data.handlers.entities_by_message_type[key] = entity
	if key in data.handlers.message_handlers {
		panic('registered handler for the same message ${key} twice')
	}
	data.handlers.message_handlers[key] = owned.clone()
	return Subscription{ client: value.owner.downgrade(), kind: .message, key: key }
}

pub fn (value &Client) add_request_handler(entity WeakEntity, handler Handler) Subscription {
	mut owned := handler
	defer { owned.drop() }
	owned.is_request = true
	return value.add_message_handler_impl(entity, owned.clone())
}

// Typed bridge for the sibling ProtoMessageHandlerSet's entity-id extractor.
// The protobuf adapter fills Envelope.remote_entity_id from its registered extractor.
pub fn (value &Client) add_entity_route(handler Handler) Subscription {
	mut owned := handler
	defer { owned.drop() }
	C.zcc_lock()
	defer { C.zcc_unlock() }
	mut data := unsafe { value.owner.get() }
	key := owned.message_type.clone()
	data.handlers.entity_types_by_message_type[key] = owned.entity_type.clone()
	if key in data.handlers.message_handlers {
		panic('registered handler for the same message ${key} twice')
	}
	data.handlers.message_handlers[key] = owned.clone()
	return Subscription{ client: value.owner.downgrade(), kind: .message, key: key }
}

fn (value &Client) route_message(message &Envelope) ?Entity {
	mut data := unsafe { value.owner.get() }
	key := message.type_name.clone()
	if key !in data.handlers.message_handlers { return none }
	if key in data.handlers.entities_by_message_type {
		return data.handlers.entities_by_message_type[key].upgrade()
	}
	if key !in data.handlers.entity_types_by_message_type { return none }
	entity_type := data.handlers.entity_types_by_message_type[key]
	id := entity_key(&entity_type, message.remote_entity_id)
	if id !in data.handlers.entities { return none }
	if data.handlers.entities[id].pending {
		data.handlers.entities[id].messages << message.clone()
		return none
	}
	return data.handlers.entities[id].entities[0].upgrade()
}

pub fn (value &Client) handle_message(envelope Envelope) ! {
	mut message := envelope
	defer { message.drop() }
	C.zcc_lock()
	defer { C.zcc_unlock() }
	data := value.owner.get()
	if mut entity := value.route_message(&message) {
		defer { entity.drop() }
		mut handler := data.handlers.message_handlers[message.type_name].clone()
		defer { handler.drop() }
		assert handler.entity_type == entity.owner.get().type_name
		operation := handler.backend.begin(NativeRequest{ kind: .invoke_handler, resources: [entity.owner.get().resource.clone()], message: message.clone() })!
		data.host.log('rpc message received. client_id:${value.id()}, sender_id:${message.original_sender}, type:${message.type_name}')
		data.host.detach(handler_task(value, &message, handler.is_request, operation))!
	} else {
		data.host.log('unhandled message ${message.type_name}')
		data.host.call_void(NativeRequest{ kind: .peer_unhandled, resources: [data.peer.clone()], message: message.clone() }) or { data.host.log(err.msg()) }
	}
}

fn respond_to_request(client &Client, receipt &Envelope, response &Reply) !Reply {
	mut message := if response.failure.len > 0 {
		Envelope{ type_name: 'Error', body: response.failure.bytes() }
	} else if response.messages.len == 1 {
		response.messages[0].clone()
	} else {
		return error('request handler returned no response')
	}
	defer { message.drop() }
	message.responding_to = receipt.id
	client.send_response(message.clone(), message.type_name.clone())!
	if response.failure.len > 0 { return error(response.failure.clone()) }
	return Reply{}
}

pub fn (value &Client) add_message_to_client_handler(handler Backend) {
	C.zcc_lock()
	defer { C.zcc_unlock() }
	mut data := unsafe { value.owner.get() }
	data.cloud_handlers << handler
}

pub fn (value &Client) handle_message_to_client(message Envelope) ! {
	mut owned := message
	defer { owned.drop() }
	C.zcc_lock()
	defer { C.zcc_unlock() }
	data := value.owner.get()
	for i in 0 .. data.cloud_handlers.len {
		mut reply := data.cloud_handlers[i].call(NativeRequest{ kind: .cloud_message_handler, message: owned.clone() })!
		defer { reply.drop() }
		if reply.failure.len > 0 { return error(reply.failure.clone()) }
	}
}

pub fn (value &'a Client) message_handler_set['a]() &'a HandlerSet {
	return &value.owner.get().handlers
}

pub fn (_ &Client) is_via_collab() bool { return true }

pub fn (_ &Client) has_wsl_interop() bool { return false }

// The completion logger captures scalar metadata. Only response wrappers retain
// the ProtoClient; ordinary handler futures own their entity/backend captures.
fn handler_task(client &Client, message &Envelope, is_request bool, operation Operation) Task {
	return Task{
		owner: arc.new(TaskCell{
			job: [Job{
				kind:    if is_request { .response_handler } else { .handler }
				clients: if is_request { [client.clone()] } else { []Client{} }
				host:    client.owner.get().host.clone()
				input:   NativeRequest{ user_id: client.id(), message: message.clone() }
				values:  Reply{ operations: [operation] }
			}]
		})
	}
}
