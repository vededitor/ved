// SPDX-License-Identifier: GPL-3.0-or-later
module remoteclient

struct DetachedHandler implements Owned, Drop {
mut:
	operation  NativeOperation
	type_name  string
	message_id u32
	client     ChannelClient
}

@[markused]
fn (mut value DetachedHandler) drop() {
	value.operation.drop()
	value.type_name = ''
	value.client.drop()
}

struct DetachedTasks implements Owned, Drop {
mut:
	handlers []DetachedHandler
}

@[markused]
fn (mut value DetachedTasks) drop() {
	for i in 0 .. value.handlers.len { value.handlers[i].drop() }
	value.handlers = []DetachedHandler{}
}

fn (value &Host) detach_handler(operation NativeOperation, type_name string, id u32, client ChannelClient) ! {
	C.zrc_lock()
	defer { C.zrc_unlock() }
	mut owner := if value.executor.len > 0 {
		value.executor[0].upgrade() or { return error('foreground executor unavailable') }
	} else {
		value.detached.clone()
	}
	defer { owner.drop() }
	mut tasks := unsafe { owner.get() }
	tasks.handlers << DetachedHandler{ operation: operation, type_name: type_name, message_id: id, client: client }
}

pub fn (value &Host) poll_detached() {
	C.zrc_lock()
	defer { C.zrc_unlock() }
	mut tasks := unsafe { value.detached.get() }
	mut index := 0
	for index < tasks.handlers.len {
		mut result := tasks.handlers[index].operation.poll()
		defer { result.drop() }
		if result.status == .pending {
			index++
			continue
		}
		if result.reply.failure.len == 0 {
			value.info('${tasks.handlers[index].client.owner.get().name}:remote message handled. name:${tasks.handlers[index].type_name}')
		} else {
			value.info('${tasks.handlers[index].client.owner.get().name}:error handling message. type:${tasks.handlers[index].type_name}, error:${collapse_error_lines(&result.reply.failure)}')
		}
		tasks.handlers[index].drop()
		tasks.handlers.delete(index)
	}
}

fn collapse_error_lines(message &string) string {
	mut result := ''
	for line in message.split_into_lines() {
		if result.len > 0 { result += ' ' }
		result += line
	}
	return result
}
