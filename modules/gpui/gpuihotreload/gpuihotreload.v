// SPDX-License-Identifier: Apache-2.0
// Translation of crates/gpui/src/hot_reload.rs.
module gpuihotreload

import json2
import strconv

pub const capacity = 16

pub struct Config {
pub:
	address string
	endpoint string
	build_id u64
	process_id u32
}

pub struct JumpTable implements Owned {
pub:
	lib string
	addresses map[u64]u64
	aslr_reference u64
	new_base_address u64
	ifunc_count u64
}

pub enum Level { info warning failure }
pub enum FrameKind { pending text close other }
pub struct Frame {
pub:
	kind FrameKind
	text string
}

// Own the transport until the stream ends or its application is dropped.
pub struct Socket implements Owned, Drop {
pub:
	id u64
	release fn (u64) @[required]
mut:
	closed bool
}

fn (mut s Socket) drop() {
	if !s.closed {
		s.closed = true
		s.release(s.id)
	}
}

pub interface Host {
mut:
	reference() u64
	connect(address &string) !Socket
	open_websocket(socket u64, endpoint &string) !
	next_frame(socket u64) !Frame
	apply_patch(table JumpTable) !
	log(level Level, message string)
}

pub enum Phase { idle connecting receiving disconnected }

// Background readiness and foreground updates are serialized by the host.
// Each read poll handles at most one frame and stops reading at capacity.
pub struct HotReload implements Owned {
mut:
	phase Phase
	build_id u64
	process_id u32
	address string
	endpoint string
	socket []Socket
	queue []JumpTable
}

pub fn (s &HotReload) phase() Phase { return s.phase }
pub fn (s &HotReload) pending() int { return s.queue.len }

pub fn (mut s HotReload) init_hot_reload(config &Config, mut host Host) {
	if s.phase != .idle { return }
	if config.address == '' || config.endpoint == '' {
		host.log(.warning, 'GPUI hot reload is enabled, but no dx development server was found. Launch the app with `dx serve --hot-patch` to enable hot reloading.')
		return
	}
	s.build_id = config.build_id
	s.process_id = config.process_id
	s.address = config.address.clone()
	reference := host.reference()
	s.endpoint = '${config.endpoint}?aslr_reference=${reference}&build_id=${s.build_id}&pid=${s.process_id}'
	s.phase = .connecting
}

fn (mut s HotReload) close_stream() {
	s.phase = .disconnected
	if s.socket.len > 0 {
		mut socket := s.socket.pop()
		socket.drop()
	}
}

// Application teardown discards pending work. A remote close still allows draining.
pub fn (mut s HotReload) shutdown() {
	s.close_stream()
	s.queue.clear()
}

fn (mut s HotReload) disconnect(reason string, mut host Host) {
	s.close_stream()
	if reason == '' {
		host.log(.info, 'GPUI hot reload disconnected')
	} else {
		host.log(.failure, 'GPUI hot reload disconnected: ${reason}. Restart dx serve to reconnect.')
	}
}

pub fn (mut s HotReload) receive_patches(mut host Host) {
	if s.phase == .connecting {
		socket := host.connect(&s.address) or {
			s.disconnect('connecting to the dx development server: ${err}', mut host)
			return
		}
		s.socket << socket
		host.open_websocket(socket_id(&s.socket[0]), &s.endpoint) or {
			s.disconnect('opening the dx development websocket: ${err}', mut host)
			return
		}
		s.phase = .receiving
		host.log(.info, 'GPUI hot reload connected')
	}
	if s.phase != .receiving || s.queue.len >= capacity { return }
	frame := host.next_frame(socket_id(&s.socket[0])) or {
		s.disconnect('reading the dx development websocket: ${err}', mut host)
		return
	}
	match frame.kind {
		.pending, .other {}
		.close { s.disconnect('', mut host) }
		.text {
			message := decode(&frame.text) or {
				s.disconnect('decoding a dx development message: ${err}', mut host)
				return
			}
			if table := patch_for_process(message, s.build_id, s.process_id, mut host) {
				s.queue << table
			}
		}
	}
}

// Only call between renders. The foreground caller refreshes on success.
pub fn (mut s HotReload) apply_next(mut host Host) bool {
	if s.queue.len == 0 { return false }
	host.apply_patch(s.queue.pop_left()) or {
		host.log(.failure, 'GPUI hot reload failed: ${err}')
		return false
	}
	host.log(.info, 'GPUI hot reload applied')
	return true
}

struct Message {
	restart bool
	build ?u64
	pid ?u32
	table ?JumpTable
}

fn patch_for_process(message Message, build_id u64, process_id u32, mut host Host) ?JumpTable {
	if message.restart {
		host.log(.warning, 'GPUI hot reload requires a full application restart')
		return none
	}
	build := message.build or { return none }
	pid := message.pid or { return none }
	if build != build_id || pid != process_id { return none }
	return message.table
}

struct WireTable {
	lib string @[required]
	map map[string]u64 @[required]
	aslr_reference u64 @[required]
	new_base_address u64 @[required]
	ifunc_count u64 @[required]
}

struct Reload {
	templates []json2.Any @[required]
	assets []string @[required]
	ms_elapsed u64 @[required]
	jump_table ?WireTable
	for_build_id ?u64
	for_pid ?u32
}

fn decode(text &string) !Message {
	if text.trim_space().starts_with('"') {
		variant := json2.decode[string](*text)!
		return match variant {
			'FullReloadCommand' { Message{restart: true} }
			'HotPatchStart', 'FullReloadStart', 'FullReloadFailed', 'Shutdown' { Message{} }
			else { return error('unknown dx message') }
		}
	}
	object := json2.decode[map[string]Reload](*text)!
	if object.len != 1 { return error('expected one dx message') }
	reload := object['HotReload'] or { return error('expected HotReload') }
	wire := reload.jump_table or { return Message{} }
	mut addresses := map[u64]u64{}
	for key, value in wire.map {
		old := strconv.parse_uint(key, 10, 64)!
		addresses[old] = value
	}
	return Message{
		build: reload.for_build_id
		pid: reload.for_pid
		table: JumpTable{lib: wire.lib.clone(), addresses: addresses, aslr_reference: wire.aslr_reference,
			new_base_address: wire.new_base_address, ifunc_count: wire.ifunc_count}
	}
}
fn socket_id(socket &Socket) u64 { return socket.id }
