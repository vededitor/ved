// SPDX-License-Identifier: GPL-3.0-or-later
module lspcore

import sync.arc
import x.json2

pub enum DecoderKind {
	unit
	initialize
	json
}

pub struct SpawnSpec {
pub:
	binary            LanguageServerBinary
	working_directory string
	environment       map[string]string
	stdin_piped       bool = true
	stdout_piped      bool = true
	stderr_piped      bool = true
	kill_on_drop      bool = true
}

pub struct SpawnedProcess {
pub mut:
	stdin     []Writer
	stdout    []Reader
	stderr    []Reader
	processes []Process
}

// Missing GPUI, util::command, URI/OS-string, release-channel, serde and
// input_handler.rs APIs are typed leaves. The assigned LSP orchestration stays
// in this module. Native futures retain their native owners until release.
pub interface NativePlatform {
	path_is_directory(path &string) bool
	path_parent(path &string) ?string
	uri_from_file_path(path &string) !string
	uri_file_path(uri &string) !string
	uri_path_segments(uri &string) []string
	uri_path(uri &string) string
	file_name_lossy(path &string) ?string
	path_lossy(path &string) string
	spawn(spec SpawnSpec) !SpawnedProcess
	make_input_handler(stdout Reader, responses SharedCell[ResponseHandlers], io SharedCell[IoHandlers], executor Executor) InputHandler
	decoder(kind DecoderKind) Decoder
	decode_initialize(raw &string) !InitializeResponse
	process_id() u32
	client_info() ?ClientInfo
	should_redact(key &string) bool
	release()
}

struct PlatformOwner implements Drop {
mut:
	values []NativePlatform
}

@[markused]
fn (mut owner PlatformOwner) drop() {
	for owner.values.len > 0 {
		native := owner.values.pop()
		native.release()
		drop_owned(native)
	}
	owner.values = []NativePlatform{}
}

pub struct Platform implements IClone, Drop {
mut:
	owner arc.Arc[PlatformOwner]
}

pub fn platform(value NativePlatform) Platform {
	return Platform{ owner: arc.new(PlatformOwner{ values: [value] }) }
}

pub fn (platform &Platform) clone() Platform { return Platform{ owner: platform.owner.clone() } }

pub fn (platform &'a Platform) native['a]() &'a NativePlatform {
	return &platform.owner.get().values[0]
}

@[markused]
pub fn (mut platform Platform) drop() { platform.owner.drop() }

pub fn workspace_folder_for_uri(uri string, platform &Platform) WorkspaceFolder {
	mut name := ''
	if path := platform.native().uri_file_path(&uri) {
		name = platform.native().file_name_lossy(&path) or { platform.native().path_lossy(&path) }
		drop_owned(path)
	} else {
		drop_owned(err)
	}
	if name.len == 0 {
		segments := platform.native().uri_path_segments(&uri)
		for i := segments.len - 1; i >= 0; i-- {
			if segments[i].len > 0 {
				name = segments[i].clone()
				break
			}
		}
	}
	if name.len == 0 { name = uri.clone() }
	return WorkspaceFolder{ uri: uri, name: name }
}

struct DefaultUnhandled implements Drop {
mut:
	executor  Executor
	server_id LanguageServerId
}

fn (callback &DefaultUnhandled) call(message &IncomingMessage) bool {
	params := if message.params.len > 0 { message.params[0].json.clone() } else { 'null' }
	pretty := if value := json2.decode[json2.Any](params.clone()) {
		json2.encode(value, prettify: true)
	} else {
		drop_owned(err)
		params.clone()
	}
	callback.executor.log(.info, 'Language server with id ${callback.server_id.str()} sent unhandled notification ${message.method}:\n${pretty}')
	return false
}

fn (_ &DefaultUnhandled) release() {}

@[markused]
fn (mut callback DefaultUnhandled) drop() { callback.executor.drop() }
