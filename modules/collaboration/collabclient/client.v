// SPDX-License-Identifier: GPL-3.0-or-later
module collabclient

import sync.arc
import modules.remote.remoteclient

struct SettingsCell implements Owned {
mut:
	value ClientSettings
}

struct ClientData implements Owned, Drop {
mut:
	id                   u64
	host                 Host
	settings             arc.Arc[SettingsCell]
	peer                 remoteclient.NativeHandle
	http                 remoteclient.NativeHandle
	cloud                remoteclient.NativeHandle
	telemetry            remoteclient.NativeHandle
	credentials_provider remoteclient.NativeHandle
	credentials          []Credentials
	status               Watch[Status]
	cloud_connection     Watch[u64]
	reconnect            []TaskLease
	cloud_task           []TaskLease
	handlers             HandlerSet
	cloud_handlers       []Backend
	sign_out_senders     []remoteclient.Sender
}

@[markused]
fn (mut value ClientData) drop() {
	for i in 0 .. value.reconnect.len { value.reconnect[i].drop() }
	value.reconnect = []TaskLease{}
	for i in 0 .. value.cloud_task.len { value.cloud_task[i].drop() }
	value.cloud_task = []TaskLease{}
	for i in 0 .. value.credentials.len { value.credentials[i].drop() }
	value.credentials = []Credentials{}
	value.status.close()
	value.status.drop()
	value.cloud_connection.close()
	value.cloud_connection.drop()
	value.handlers.drop()
	for i in 0 .. value.cloud_handlers.len { value.cloud_handlers[i].drop() }
	value.cloud_handlers = []Backend{}
	for i in 0 .. value.sign_out_senders.len { value.sign_out_senders[i].drop() }
	value.sign_out_senders = []remoteclient.Sender{}
	value.peer.drop()
	value.http.drop()
	value.cloud.drop()
	value.telemetry.drop()
	value.credentials_provider.drop()
	value.settings.drop()
	value.host.drop()
}

pub struct Client implements Owned, IClone, Drop {
	owner arc.Arc[ClientData]
}

pub fn (value &Client) clone() Client { return Client{ owner: value.owner.clone() } }

@[markused]
pub fn (mut value Client) drop() { value.owner.drop() }

struct AppData implements Owned, Drop {
mut:
	host     Host
	executor arc.Arc[Executor]
	settings arc.Arc[SettingsCell]
	global   []Client
	actions  map[int]arc.Weak[ClientData]
}

@[markused]
fn (mut value AppData) drop() {
	value.executor.drop()
	for i in 0 .. value.global.len { value.global[i].drop() }
	value.global = []Client{}
	for key in value.actions.keys() { value.actions[key].drop() }
	value.actions = map[int]arc.Weak[ClientData]{}
	value.settings.drop()
	value.host.drop()
}

pub struct Application implements Owned, IClone, Drop {
	owner arc.Arc[AppData]
}

pub fn application(host Host) Application {
	mut retained := host
	defer { retained.drop() }
	return Application{ owner: arc.new(AppData{ host: retained.clone(), executor: arc.new(Executor{}), settings: arc.new(SettingsCell{ value: retained.settings.clone() }) }) }
}

pub fn (value &Application) clone() Application { return Application{ owner: value.owner.clone() } }

@[markused]
pub fn (mut value Application) drop() { value.owner.drop() }

pub fn (value &Application) set_settings(settings ClientSettings) {
	C.zcc_lock()
	defer { C.zcc_unlock() }
	mut cell := unsafe { value.owner.get().settings.get() }
	cell.value = settings
}

pub fn (value &Application) poll() {
	C.zcc_lock()
	defer { C.zcc_unlock() }
	mut executor := unsafe { value.owner.get().executor.get() }
	// Poll each task at most once; incoming-message jobs yield between deliveries.
	mut index := 0
	count := executor.tasks.len
	mut polled := 0
	for index < executor.tasks.len && polled < count {
		mut result := executor.tasks[index].poll()
		defer { result.drop() }
		polled++
		if result.ready {
			if result.reply.failure.len > 0 && result.reply.failure != 'task cancelled' {
				value.owner.get().host.log(result.reply.failure.clone())
			}
			executor.tasks[index].drop()
			executor.tasks.delete(index)
		} else {
			index++
		}
	}
}

pub fn init(client &Client, app &Application) ! {
	C.zcc_lock()
	defer { C.zcc_unlock() }
	mut data := unsafe { app.owner.get() }
	for action in [Action.sign_in, .sign_out, .reconnect] {
		key := int(action)
		if key in data.actions { data.actions[key].drop() }
		data.actions[key] = client.owner.downgrade()
		data.host.call_void(NativeRequest{ kind: .register_action, action: action })!
	}
}

pub fn (value &Application) dispatch(action Action) ! {
	C.zcc_lock()
	defer { C.zcc_unlock() }
	data := value.owner.get()
	key := int(action)
	if key !in data.actions { return }
	if owner := data.actions[key].upgrade() {
		mut client := Client{ owner: owner }
		defer { client.drop() }
		match action {
			.sign_in { client.owner.get().host.detach(client.sign_in_with_optional_connect(true))! }
			.sign_out { client.owner.get().host.detach(client.sign_out())! }
			.reconnect {
				client.owner.get().host.detach(task(client.clone(), .reconnect_action, NativeRequest{}))!
			}
		}
	}
}

fn one_resource(reply &Reply, description &string) !remoteclient.NativeHandle {
	if reply.resources.len != 1 { return error('${*description}: adapter returned no resource') }
	return reply.resources[0].clone()
}

pub fn new_client(clock remoteclient.NativeHandle, http remoteclient.NativeHandle, app &Application) !Client {
	mut clock_owner := clock
	defer { clock_owner.drop() }
	mut http_owner := http
	defer { http_owner.drop() }
	mut host := app.owner.get().host.clone()
	defer { host.drop() }
	host.executor = [app.owner.get().executor.downgrade()]
	mut peer := host.call(NativeRequest{ kind: .new_peer, user_id: 0 })!
	defer { peer.drop() }
	mut telemetry := host.call(NativeRequest{ kind: .new_telemetry, resources: [
		clock_owner.clone(),
		http_owner.clone(),
	] })!
	defer { telemetry.drop() }
	mut cloud := host.call(NativeRequest{ kind: .new_cloud, resources: [http_owner.clone()] })!
	defer { cloud.drop() }
	mut provider := host.call(NativeRequest{ kind: .credentials_provider })!
	defer { provider.drop() }
	description := 'client construction'
	return Client{ owner: arc.new(ClientData{ host: host.clone(), settings: app.owner.get().settings.clone(), peer: one_resource(&peer, &description)!, http: http_owner.clone(), cloud: one_resource(&cloud, &description)!, telemetry: one_resource(&telemetry, &description)!, credentials_provider: one_resource(&provider, &description)!, status: default_client_state(), cloud_connection: watch[u64](0) }) }
}

pub fn default_client_state() Watch[Status] { return watch(Status{ kind: .signed_out }) }

pub fn production(app &Application) !Client {
	data := app.owner.get()
	mut reply := data.host.call(NativeRequest{ kind: .http_with_url, text: data.settings.get().value.server_url.clone(), urls: if proxy := data.host.proxy {
		[proxy.clone()]
	} else {
		[]ParsedUrl{}
	} })!
	defer { reply.drop() }
	if reply.resources.len != 2 {
		return error('production HTTP adapter must provide real clock and HTTP owners')
	}
	return new_client(reply.resources[0].clone(), reply.resources[1].clone(), app)
}

pub fn (value &Client) id() u64 {
	C.zcc_lock()
	defer { C.zcc_unlock() }
	return value.owner.get().id
}

pub fn (value &'a Client) set_id['a](id u64) &'a Client {
	C.zcc_lock()
	mut data := unsafe { value.owner.get() }
	data.id = id
	C.zcc_unlock()
	return value
}

pub fn (value &Client) http_client() remoteclient.NativeHandle {
	return value.owner.get().http.clone()
}

pub fn (value &Client) credentials_provider() remoteclient.NativeHandle {
	return value.owner.get().credentials_provider.clone()
}

pub fn (value &Client) cloud_client() remoteclient.NativeHandle {
	return value.owner.get().cloud.clone()
}

pub fn global(app &Application) Client {
	assert app.owner.get().global.len == 1
	return app.owner.get().global[0].clone()
}

pub fn set_global(client Client, app &Application) {
	C.zcc_lock()
	defer { C.zcc_unlock() }
	mut data := unsafe { app.owner.get() }
	for i in 0 .. data.global.len { data.global[i].drop() }
	data.global = [client]
}

pub fn (value &Client) user_id() ?u64 {
	C.zcc_lock()
	defer { C.zcc_unlock() }
	data := value.owner.get()
	return if data.credentials.len > 0 { ?u64(data.credentials[0].user_id) } else { none }
}

pub fn (value &Client) peer_id() ?PeerId {
	status := value.owner.get().status.current()
	return if status.kind == .connected { ?PeerId(status.peer_id) } else { none }
}

pub fn (value &Client) status() Watch[Status] { return value.owner.get().status.clone() }

pub fn (value &Client) cloud_connection_id() Watch[u64] {
	return value.owner.get().cloud_connection.clone()
}

pub fn (value &'a Client) telemetry['a]() &'a remoteclient.NativeHandle {
	return &value.owner.get().telemetry
}

pub fn (value &Client) set_status(status Status) ! {
	C.zcc_lock()
	defer { C.zcc_unlock() }
	mut data := unsafe { value.owner.get() }
	data.host.log('set status on client ${data.id}: ${status.kind}')
	data.status.update(status)
	match status.kind {
		.connected {
			for i in 0 .. data.reconnect.len { data.reconnect[i].drop() }
			data.reconnect = []TaskLease{}
		}
		.connection_lost {
			for i in 0 .. data.reconnect.len { data.reconnect[i].drop() }
			data.reconnect = []TaskLease{}
			data.reconnect << data.host.spawn(task(value.clone(), .reconnect_loop, NativeRequest{}))!
		}
		.signed_out, .upgrade_required {
			// Cancellation does not depend on an infallible Rust telemetry side effect.
			defer {
				for i in 0 .. data.reconnect.len { data.reconnect[i].drop() }
				data.reconnect = []TaskLease{}
				for i in 0 .. data.cloud_task.len { data.cloud_task[i].drop() }
				data.cloud_task = []TaskLease{}
			}
			data.host.call_void(NativeRequest{ kind: .telemetry_clear, resources: [data.telemetry.clone()], flag: false })!
		}
		else {}
	}
}

pub fn (value &Client) disconnect() ! {
	data := value.owner.get()
	data.host.call_void(NativeRequest{ kind: .peer_teardown, resources: [data.peer.clone()] })!
	value.set_status(Status{ kind: .signed_out })!
}

pub fn (value &Client) reconnect() ! {
	data := value.owner.get()
	data.host.call_void(NativeRequest{ kind: .peer_teardown, resources: [data.peer.clone()] })!
	value.set_status(Status{ kind: .connection_lost })!
}

pub fn (value &Client) connection_id() !u64 {
	status := value.owner.get().status.current()
	if status.kind != .connected { return error('not connected') }
	return status.connection_id
}

pub fn (value &Client) install_sign_out_sender(sender remoteclient.Sender) {
	C.zcc_lock()
	defer { C.zcc_unlock() }
	mut data := unsafe { value.owner.get() }
	for i in 0 .. data.sign_out_senders.len { data.sign_out_senders[i].drop() }
	data.sign_out_senders = [sender]
}

pub fn (value &Client) request_sign_out() {
	C.zcc_lock()
	defer { C.zcc_unlock() }
	data := value.owner.get()
	if data.sign_out_senders.len > 0 {
		data.sign_out_senders[0].send(remoteclient.Envelope{}) or {}
	}
}

fn (value &Client) build_url(path &string, cloud bool) !string {
	data := value.owner.get()
	mut reply := data.host.call(NativeRequest{ kind: if cloud {
		.build_cloud_url
	} else {
		.build_url
	}, resources: [data.http.clone()], text: path.clone(), second: data.host.settings.server_url.clone() })!
	defer { reply.drop() }
	if reply.texts.len != 1 { return error('HTTP URL adapter returned no URL') }
	return reply.texts[0].clone()
}
