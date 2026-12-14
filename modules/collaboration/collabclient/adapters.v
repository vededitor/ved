// SPDX-License-Identifier: GPL-3.0-or-later
module collabclient

import modules.remote.remoteclient
import sync.arc
import time
import rand

pub enum NativeKind {
	new_peer
	new_telemetry
	new_cloud
	http_with_url
	credentials_provider
	register_action
	read_credentials
	write_credentials
	delete_credentials
	validate_credentials
	cloud_set_credentials
	cloud_clear_credentials
	telemetry_clear
	telemetry_system_id
	telemetry_metrics_id
	cloud_connect
	cloud_spawn
	cloud_next
	flags_ready
	parse_url
	build_url
	build_cloud_url
	read_proxy_environment
	excluded_from_proxy
	http_get
	http_send
	connect_tcp
	connect_proxy
	websocket_request
	websocket_handshake
	peer_add_connection
	peer_io
	peer_next
	peer_disconnect
	peer_teardown
	auth_keypair
	auth_serialize_public_key
	auth_bind
	auth_receive
	auth_respond
	auth_decrypt
	auth_callback_decode
	open_url
	activate
	admin_decode
	llm_cached
	llm_refresh
	llm_clear_refresh
	build_llm_request
	peer_send
	peer_send_response
	peer_request
	peer_request_envelope
	peer_request_stream
	peer_request_dynamic
	peer_request_stream_dynamic
	peer_unhandled
	invoke_handler
	cloud_message_handler
}

pub struct NativeRequest implements Owned, IClone, Drop {
pub mut:
	kind            NativeKind
	resources       []remoteclient.NativeHandle
	credentials     []Credentials
	message         Envelope
	text            string
	second          string
	bytes           []u8
	method          string
	headers         map[string]string
	url             ParsedUrl
	urls            []ParsedUrl
	user_id         u64
	connection_id   u64
	port            u16
	timeout_ms      u64
	flag            bool
	action          Action
	status          Status
	request_type    string
	organization_id string
	backends        []Backend
}

@[markused]
pub fn (mut value NativeRequest) drop() {
	for i in 0 .. value.resources.len { value.resources[i].drop() }
	value.resources = []remoteclient.NativeHandle{}
	for i in 0 .. value.credentials.len { value.credentials[i].drop() }
	value.credentials = []Credentials{}
	value.message.drop()
	value.text = ''
	value.second = ''
	value.bytes = []u8{}
	value.method = ''
	value.headers = map[string]string{}
	value.urls = []ParsedUrl{}
	value.url = ParsedUrl{}
	value.request_type = ''
	value.organization_id = ''
	for i in 0 .. value.backends.len { value.backends[i].drop() }
	value.backends = []Backend{}
}

pub struct Reply implements Owned, IClone, Drop {
pub mut:
	failure             string
	error_kind          EstablishErrorKind
	result_kind         ConnectionResultKind
	resources           []remoteclient.NativeHandle
	operations          []Operation
	credentials         []Credentials
	messages            []Envelope
	urls                []ParsedUrl
	texts               []string
	bytes               []u8
	headers             map[string]string
	status_code         int
	connection_id       u64
	peer_id             ?PeerId
	number              u64
	flag                bool
	ended               bool
	needs_token_refresh bool
	status              Status
}

@[markused]
pub fn (mut value Reply) drop() {
	value.failure = ''
	value.texts = []string{}
	value.bytes = []u8{}
	value.headers = map[string]string{}
	value.urls = []ParsedUrl{}
	for i in 0 .. value.resources.len { value.resources[i].drop() }
	value.resources = []remoteclient.NativeHandle{}
	for i in 0 .. value.operations.len { value.operations[i].drop() }
	value.operations = []Operation{}
	for i in 0 .. value.credentials.len { value.credentials[i].drop() }
	value.credentials = []Credentials{}
	for i in 0 .. value.messages.len { value.messages[i].drop() }
	value.messages = []Envelope{}
}

pub struct NativePoll implements Owned, Drop {
pub mut:
	ready bool
	reply Reply
}

@[markused]
pub fn (mut value NativePoll) drop() { value.reply.drop() }

struct OperationCell implements Owned, Drop {
mut:
	resource  remoteclient.NativeHandle
	keepalive []remoteclient.NativeHandle
	poll      fn (&remoteclient.NativeResource) !NativePoll = unavailable_poll
	done      bool
	reply     Reply
}

@[markused]
fn (mut value OperationCell) drop() {
	value.resource.drop()
	for i in 0 .. value.keepalive.len { value.keepalive[i].drop() }
	value.keepalive = []remoteclient.NativeHandle{}
	value.reply.drop()
}

pub struct Operation implements Owned, IClone, Drop {
	owner arc.Arc[OperationCell]
}

pub fn operation(resource remoteclient.NativeHandle, poll fn (&remoteclient.NativeResource) !NativePoll) Operation {
	return Operation{ owner: arc.new(OperationCell{ resource: resource, poll: poll }) }
}

pub fn (value &Operation) clone() Operation { return Operation{ owner: value.owner.clone() } }

@[markused]
pub fn (mut value Operation) drop() { value.owner.drop() }

pub fn (value &Operation) poll() NativePoll {
	C.zcc_lock()
	defer { C.zcc_unlock() }
	mut data := unsafe { value.owner.get() }
	if data.done { return NativePoll{ ready: true, reply: data.reply.clone() } }
	mut result := data.poll(data.resource.resource()) or { NativePoll{ ready: true, reply: Reply{ failure: err.msg(), error_kind: .other } } }
	defer { result.drop() }
	if result.ready {
		data.done = true
		data.reply = result.reply.clone()
	}
	return NativePoll{ ready: result.ready, reply: result.reply.clone() }
}

@[markused]
fn unavailable_poll(_ &remoteclient.NativeResource) !NativePoll {
	return error('collaboration native operation unavailable')
}

pub struct Backend implements Owned, IClone, Drop {
pub:
	resource  remoteclient.NativeHandle = remoteclient.native_handle(remoteclient.NativeResource{ name: 'uninstalled collaboration backend', release: backend_no_release })
	raw_call  fn (&remoteclient.NativeResource, NativeRequest) !Reply     = unavailable_call
	raw_begin fn (&remoteclient.NativeResource, NativeRequest) !Operation = unavailable_begin
}

pub fn (value &Backend) clone() Backend {
	return Backend{ resource: value.resource.clone(), raw_call: value.raw_call, raw_begin: value.raw_begin }
}

@[markused]
pub fn (mut value Backend) drop() { value.resource.drop() }

pub fn (value &Backend) call(request NativeRequest) !Reply {
	return value.raw_call(value.resource.resource(), request)
}

pub fn (value &Backend) begin(request NativeRequest) !Operation {
	result := value.raw_begin(value.resource.resource(), request)!
	C.zcc_lock()
	mut cell := unsafe { result.owner.get() }
	cell.keepalive << value.resource.clone()
	C.zcc_unlock()
	return result
}

@[markused]
fn unavailable_call(_ &remoteclient.NativeResource, request NativeRequest) !Reply {
	mut value := request
	defer { value.drop() }
	return error('collaboration backend unavailable: ${value.kind}')
}

@[markused]
fn unavailable_begin(_ &remoteclient.NativeResource, request NativeRequest) !Operation {
	mut value := request
	defer { value.drop() }
	return error('collaboration backend unavailable: ${value.kind}')
}

pub struct Host implements Owned, IClone, Drop {
pub mut:
	backend          Backend
	settings         ClientSettings
	environment      Environment = environment_from_process()
	release_channel  ?ReleaseChannel
	app_version      string
	protocol_version u32
	proxy            ?ParsedUrl
	user_agent       ?string
	now_ms           fn (&remoteclient.NativeResource) u64      = default_now
	random_below     fn (&remoteclient.NativeResource, u64) u64 = default_random
	write_log        fn (&remoteclient.NativeResource, &string) = default_log
mut:
	executor []arc.Weak[Executor]
}

pub fn (value &Host) clone() Host {
	return Host{
		backend:          value.backend.clone()
		settings:         value.settings.clone()
		environment:      value.environment.clone()
		release_channel:  value.release_channel
		app_version:      value.app_version.clone()
		protocol_version: value.protocol_version
		proxy:            if url := value.proxy {
			url.clone()
		} else {
			none
		}
		user_agent:       if text := value.user_agent { text.clone() } else { none }
		now_ms:           value.now_ms
		random_below:     value.random_below
		write_log:        value.write_log
		executor:         value.executor.clone()
	}
}

@[markused]
pub fn (mut value Host) drop() {
	value.backend.drop()
	value.settings = ClientSettings{}
	value.environment = Environment{}
	value.app_version = ''
	value.proxy = none
	value.user_agent = none
	for i in 0 .. value.executor.len { value.executor[i].drop() }
	value.executor = []arc.Weak[Executor]{}
}

@[markused]
fn default_now(_ &remoteclient.NativeResource) u64 { return u64(time.sys_mono_now()) / 1000000 }

@[markused]
fn default_random(_ &remoteclient.NativeResource, limit u64) u64 {
	return rand.u64n(limit) or { 0 }
}

@[markused]
fn default_log(_ &remoteclient.NativeResource, message &string) { eprintln(*message) }

fn (value &Host) now() u64 { return value.now_ms(value.backend.resource.resource()) }

fn (value &Host) jitter(limit u64) u64 {
	return value.random_below(value.backend.resource.resource(), limit)
}

fn (value &Host) log(text string) { value.write_log(value.backend.resource.resource(), &text) }

fn (value &Host) call(request NativeRequest) !Reply {
	mut reply := value.backend.call(request)!
	if reply.failure.len > 0 {
		failure := reply.failure.clone()
		reply.drop()
		return error(failure)
	}
	return reply
}

fn (value &Host) call_void(request NativeRequest) ! {
	mut reply := value.call(request)!
	reply.drop()
}

fn (value &Host) parse_url(text &string) !ParsedUrl {
	mut reply := value.call(NativeRequest{ kind: .parse_url, text: text.clone() })!
	defer { reply.drop() }
	if reply.urls.len != 1 { return error('URL parser adapter returned no URL') }
	return reply.urls[0].clone()
}

fn (value &Host) build_url(path &string, cloud bool) !string {
	mut reply := value.call(NativeRequest{ kind: if cloud { .build_cloud_url } else { .build_url }, text: path.clone(), second: value.settings.server_url.clone() })!
	defer { reply.drop() }
	if reply.texts.len != 1 { return error('HTTP URL builder returned no URL') }
	return reply.texts[0].clone()
}

@[markused]
fn backend_no_release(_ &remoteclient.NativeResource) {}
