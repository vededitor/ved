// SPDX-License-Identifier: GPL-3.0-or-later
module openlistener

import sync.arc

pub struct Native implements Owned, IClone, Drop {
	core arc.Arc[NativeCore]
pub:
	id u64
}
struct NativeCore implements Owned, Drop {
	id u64
	release fn (u64) @[required]
	parents shared NativeParents
}
struct NativeParents {
mut:
	values []Native
}
pub struct WeakNative implements Owned, IClone, Drop {
	core arc.Weak[NativeCore]
pub:
	id u64
}

pub fn new_native(id u64, release fn (u64)) Native {
	$if !ownership ? { $compile_error('openlistener requires V -ownership') }
	shared parents := NativeParents{}
	return Native{ id: id, core: arc.new(NativeCore{ id: id, release: release, parents: parents }) }
}
pub fn (value &Native) clone() Native { return Native{ id: value.id, core: value.core.clone() } }
@[markused]
pub fn (mut value Native) drop() { value.core.drop() }
@[markused]
fn (mut value NativeCore) drop() {
	value.release(value.id)
	mut keep_alive := []Native{}
	lock value.parents {
		keep_alive = value.parents.values.clone()
		value.parents.values.clear()
	}
	_ = keep_alive.len
}
pub fn (value &Native) downgrade() WeakNative {
	return WeakNative{ id: value.id, core: value.core.downgrade() }
}
pub fn (value &WeakNative) clone() WeakNative {
	return WeakNative{ id: value.id, core: value.core.clone() }
}
@[markused]
pub fn (mut value WeakNative) drop() { value.core.drop() }
pub fn (value &WeakNative) upgrade() []Native {
	if core := value.core.upgrade() { return [Native{ id: value.id, core: core }] }
	return []Native{}
}
pub fn native_count(value &Native) u64 { return value.core.strong_count() }

fn retain_native(value &Native, parent &Native) Native {
	if !arc.ptr_eq(&value.core, &parent.core) {
		core := value.core.get()
		lock core.parents {
			mut found := false
			for existing in core.parents.values {
				if arc.ptr_eq(&existing.core, &parent.core) { found = true }
			}
			if !found { core.parents.values << parent.clone() }
		}
	}
	return value.clone()
}
fn missing_host(_ u64, request &HostRequest) !HostReply {
	return error('missing open-listener native adapter: ${request.op}')
}
fn missing_open_request(_ Native, _ OpenRequest) ! { return error('missing Zed handle_open_request adapter') }
pub fn dispatch_open_request(request OpenRequest, host &Host) ! {
	host.dispatch_open(host.owner.clone(), request)!
}
fn no_release(_ u64) {}
pub fn disconnected_host() Host { return Host{ owner: new_native(0, no_release) } }
pub fn (options &OpenOptions) clone() OpenOptions {
	mut windows := []Native{}
	for window in options.requesting_window { windows << window.clone() }
	return OpenOptions{workspace_matching: options.workspace_matching, add_dirs_to_sidebar: options.add_dirs_to_sidebar,
		requesting_window: windows, wait: options.wait, env_present: options.env_present,
		env: options.env.clone(), open_in_dev_container: options.open_in_dev_container}
}
fn call(host &Host, request HostRequest) !HostReply {
	raw := host.request(host.owner.id, &request)!
	mut handles := []Native{}
	for value in raw.handles { handles << retain_native(&value, &host.owner) }
	mut items := []ItemResult{}
	for item in raw.items {
		mut owners := []Native{}
		for owner in item.items { owners << retain_native(&owner, &host.owner) }
		items << ItemResult{ present: item.present, failed: item.failed, error_text: item.error_text.clone(), items: owners }
	}
	mut windows := []WindowSnapshot{}
	for window in raw.windows {
		windows << WindowSnapshot{owner: retain_native(&window.owner, &host.owner), multi_workspace: window.multi_workspace}
	}
	return HostReply{ available: raw.available, boolean: raw.boolean, code: raw.code,
		text: raw.text.clone(), texts: raw.texts.clone(), handles: handles, items: items, windows: windows,
		connection: raw.connection.clone(), url: raw.url.clone(), path: raw.path.clone(),
		request: raw.request.clone(), channel_id: raw.channel_id, heading: raw.heading.clone(), tag: raw.tag }
}
fn one_handle(reply &HostReply) !Native {
	if reply.handles.len != 1 { return error('open-listener adapter must return exactly one owned handle') }
	return reply.handles[0].clone()
}
fn log_error(host &Host, message string) {
	call(host, HostRequest{ op: .log_error, text: message }) or { eprintln(err.msg()) }
}
fn send_response(host &Host, sink &Native, response CliResponse) ! {
	call(host, HostRequest{ op: .send_response, handles: [sink.clone()], response: response })!
}
fn send_logged(host &Host, sink &Native, response CliResponse) {
	send_response(host, sink, response) or { log_error(host, err.msg()) }
}

// An unbounded queue retains independently owned messages. Sender clones share
// the allocation; the unique receiver closes the queue when it is dropped.
struct QueueState {
mut:
	items []Message
	receiver_alive bool = true
	senders int = 1
}
struct QueueCore implements Owned, Drop {
	state shared QueueState
	wake chan bool
}
pub struct Sender implements Owned, IClone, Drop { core arc.Arc[QueueCore] }
pub struct Receiver implements Owned, Drop { core arc.Arc[QueueCore] }
pub struct OpenListener implements Owned, IClone { sender Sender }

fn new_channel() (Sender, Receiver) {
	shared state := QueueState{}
	core := arc.new(QueueCore{ state: state, wake: chan bool{cap: 1} })
	return Sender{core: core.clone()}, Receiver{core: core.clone()}
}
fn wake(core &QueueCore) {
	select { core.wake <- true {} else {} }
}
pub fn (sender &Sender) clone() Sender {
	core := sender.core.get()
	lock core.state { core.state.senders++ }
	return Sender{core: sender.core.clone()}
}
@[markused]
pub fn (mut sender Sender) drop() {
	drop_sender_core(sender.core.get())
	sender.core.drop()
}
fn drop_sender_core(core &QueueCore) {
	lock core.state { core.state.senders-- }
	wake(core)
}
@[markused]
pub fn (mut receiver Receiver) drop() {
	drop_receiver_core(receiver.core.get())
	receiver.core.drop()
}
fn drop_receiver_core(core &QueueCore) {
	mut keep_alive := []Message{}
	lock core.state {
		core.state.receiver_alive = false
		keep_alive = core.state.items.clone()
		core.state.items.clear()
	}
	wake(core)
	_ = keep_alive.len
}
@[markused]
fn (mut core QueueCore) drop() {
	lock core.state { core.state.items.clear() }
}
pub fn (sender &Sender) send(message Message) bool {
	core := sender.core.get()
	mut accepted := false
	lock core.state {
		if core.state.receiver_alive {
			core.state.items << message
			accepted = true
		}
	}
	if accepted { wake(core) }
	return accepted
}
pub fn (mut receiver Receiver) receive() Received {
	core := receiver.core.get()
	for {
		mut received := Received{}
		mut done := false
		lock core.state {
			if core.state.items.len > 0 {
				received = Received{ present: true, message: core.state.items.pop_left() }
				done = true
			} else if core.state.senders == 0 || !core.state.receiver_alive {
				done = true
			}
		}
		if done { return received }
		_ = <-core.wake
	}
	return Received{}
}
pub fn (receiver &Receiver) sender_count() int {
	core := receiver.core.get()
	mut count := 0
	rlock core.state { count = core.state.senders }
	return count
}
pub fn new_listener() (OpenListener, Receiver) {
	sender, receiver := new_channel()
	return OpenListener{sender: sender}, receiver
}
pub fn (listener &OpenListener) clone() OpenListener { return OpenListener{sender: listener.sender.clone()} }
pub fn (listener &OpenListener) open(request RawOpenRequest) {
	if !listener.sender.send(Message{kind: .raw, raw: request}) { eprintln('no listener for open requests') }
}
pub fn consume_request(request OpenRequest) { _ = request.diff_all }
pub fn consume_raw(request RawOpenRequest) { _ = request.diff_all }
