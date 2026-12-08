// SPDX-License-Identifier: GPL-3.0-or-later
module remoteconnectionapi
import sync.arc

pub struct RemotePlatform implements IClone { pub: os string arch string }
pub enum ReleaseChannel { stable preview nightly dev }
pub struct OptionalString { pub: value ?string }
pub interface StatusSink { update(status &string) }
pub interface AutoUpdater {
	download_remote_server_release(channel ReleaseChannel, version ?string, platform &RemotePlatform, status StatusSink) !string
	get_remote_server_release_url(channel ReleaseChannel, version ?string, platform &RemotePlatform) !OptionalString
}
pub interface Logger { warn(message &string) }
pub struct UpdateServices { pub: updater AutoUpdater logger Logger }
pub struct RemoteClientDelegate {
	window u64
	ui WeakPrompt
	known_password ?EncryptedPassword
	services arc.Arc[UpdateServices]
}
pub fn new_delegate(window u64, ui WeakPrompt, known_password ?EncryptedPassword, services arc.Arc[UpdateServices]) RemoteClientDelegate { return RemoteClientDelegate{ window: window, ui: ui, known_password: known_password, services: services } }
pub fn (delegate &RemoteClientDelegate) clone() RemoteClientDelegate {
	return new_delegate(delegate.window, delegate.ui.clone(), if password := delegate.known_password { ?EncryptedPassword(password.clone()) } else { ?EncryptedPassword(none) }, delegate.services.clone())
}
pub fn (delegate &RemoteClientDelegate) ask_password(prompt string, tx PasswordSender, cancellation CancellationReceiver) {
	if password := delegate.known_password {
		mut senders := [tx]
		senders[0].send(password.clone()) or {}
	} else if ui := delegate.ui.upgrade() { ui.owner.get().entity.set_prompt(prompt, tx, cancellation) }
}
pub fn (delegate &RemoteClientDelegate) set_status(status ?string) { delegate.update_status(status) }
pub fn (delegate &RemoteClientDelegate) update_status(status ?string) { if ui := delegate.ui.upgrade() { ui.owner.get().entity.set_status(status) } }
pub fn (delegate &RemoteClientDelegate) update(status &string) { delegate.set_status(status.clone()) }
pub fn (delegate &RemoteClientDelegate) download_server_binary_locally(platform RemotePlatform, channel ReleaseChannel, version ?string) !string {
	context_version := if value := version { value.clone() } else { 'unknown' }
	return delegate.services.get().updater.download_remote_server_release(channel, version, &platform, delegate.clone()) or { return error('Downloading remote server binary (version: ${context_version}, os: ${platform.os}, arch: ${platform.arch}): ${err.msg()}') }
}
pub fn (delegate &RemoteClientDelegate) get_download_url(platform RemotePlatform, channel ReleaseChannel, version ?string) !OptionalString { return delegate.services.get().updater.get_remote_server_release_url(channel, version, &platform)! }
pub struct BackgroundRemoteClientDelegate { services arc.Arc[UpdateServices] }
pub fn new_background_delegate(services arc.Arc[UpdateServices]) BackgroundRemoteClientDelegate { return BackgroundRemoteClientDelegate{ services: services } }
pub fn (delegate &BackgroundRemoteClientDelegate) ask_password(prompt string, tx PasswordSender, cancellation CancellationReceiver) {
	message := 'Pooled remote connection unexpectedly requires a password (prompt: ${prompt})'
	delegate.services.get().logger.warn(&message)
}
pub fn (delegate &BackgroundRemoteClientDelegate) set_status(status ?string) {}
pub struct IgnoreStatus {}
pub fn (ignore &IgnoreStatus) update(status &string) {}
pub fn (delegate &BackgroundRemoteClientDelegate) download_server_binary_locally(platform RemotePlatform, channel ReleaseChannel, version ?string) !string {
	context_version := if value := version { value.clone() } else { 'unknown' }
	return delegate.services.get().updater.download_remote_server_release(channel, version, &platform, IgnoreStatus{}) or { return error('Downloading remote server binary (version: ${context_version}, os: ${platform.os}, arch: ${platform.arch}): ${err.msg()}') }
}
pub fn (delegate &BackgroundRemoteClientDelegate) get_download_url(platform RemotePlatform, channel ReleaseChannel, version ?string) !OptionalString { return delegate.services.get().updater.get_remote_server_release_url(channel, version, &platform)! }
pub interface RemoteDelegate {
	ask_password(prompt string, tx PasswordSender, cancellation CancellationReceiver)
	set_status(status ?string)
	download_server_binary_locally(platform RemotePlatform, channel ReleaseChannel, version ?string) !string
	get_download_url(platform RemotePlatform, channel ReleaseChannel, version ?string) !OptionalString
}
pub struct DelegateBinding { pub: delegate RemoteDelegate }
pub struct DelegateHandle { owner arc.Arc[DelegateBinding] }
pub fn delegate_handle(delegate RemoteDelegate) DelegateHandle { return DelegateHandle{ owner: arc.new(DelegateBinding{ delegate: delegate }) } }
pub fn (handle &DelegateHandle) clone() DelegateHandle { return DelegateHandle{ owner: handle.owner.clone() } }
pub fn (handle &DelegateHandle) get() &RemoteDelegate { return &handle.owner.get().delegate }
pub interface RemoteTransport { connection_id() u64 }
pub interface NativeClient { client_id() u64 }
pub struct ClientHandle { pub: entity NativeClient }
pub struct ConnectionPoll {
pub:
	ready bool
pub mut:
	connections []RemoteTransport
}
pub struct ClientPoll {
pub:
	ready bool
	client ?ClientHandle
}
pub interface ConnectionFuture { mut: poll() !ConnectionPoll drop() }
pub interface ClientFuture { mut: poll() !ClientPoll drop() }
pub interface RemoteRuntime {
	has_active_connection(options &RemoteConnectionOptions) bool
	start_connect(options RemoteConnectionOptions, delegate DelegateHandle) ConnectionFuture
	start_client(identifier &string, connection RemoteTransport, cancellation CancellationReceiver, delegate DelegateHandle) ClientFuture
}
pub struct RuntimeBinding { pub: runtime RemoteRuntime }
pub struct ConnectTask implements Owned {
	runtime arc.Arc[RuntimeBinding]
	delegate DelegateHandle
	identifier string
	cancel CancellationReceiver
	interactive bool
mut:
	cancel_guards []CancellationSender
	connections []ConnectionFuture
	clients []ClientFuture
	finished bool
}
pub struct ConnectPoll {
pub:
	ready bool
	client ?ClientHandle
}
pub fn connect(unique_identifier string, options RemoteConnectionOptions, ui PromptHandle, window u64, environment &PromptEnvironment, services arc.Arc[UpdateServices], runtime arc.Arc[RuntimeBinding]) ConnectTask {
	mut known := ?EncryptedPassword(none)
	if options.kind == .ssh { if password := options.password { if encrypted := environment.encryptor.encrypt(&password) { known = encrypted } } }
	tx, rx := cancellation_channel()
	ui.owner.get().entity.set_cancellation_tx(tx)
	delegate := delegate_handle(new_delegate(window, ui.downgrade(), known, services))
	connection := runtime.get().runtime.start_connect(options, delegate.clone())
	return ConnectTask{ runtime: runtime, delegate: delegate, identifier: unique_identifier, cancel: rx, interactive: true, connections: [connection] }
}
pub fn connect_reusing_pool(options RemoteConnectionOptions, services arc.Arc[UpdateServices], runtime arc.Arc[RuntimeBinding]) ConnectTask {
	delegate := delegate_handle(new_background_delegate(services))
	connection := runtime.get().runtime.start_connect(options, delegate.clone())
	guard, rx := cancellation_channel()
	return ConnectTask{ runtime: runtime, delegate: delegate, identifier: 'setup', cancel: rx, cancel_guards: [guard], connections: [connection] }
}
pub fn (mut task ConnectTask) poll() !ConnectPoll {
	if task.finished { return error('connection task has already completed') }
	if task.connections.len > 0 {
		if task.interactive && task.cancel.is_cancelled() {
			task.connections.clear()
			task.finished = true
			return ConnectPoll{ ready: true }
		}
		mut progress := task.connections[0].poll()!
		if !progress.ready { return ConnectPoll{} }
		if progress.connections.len != 1 { return error('remote adapter returned no connection') }
		connection := progress.connections.pop()
		task.connections.clear()
		task.clients << task.runtime.get().runtime.start_client(&task.identifier, connection, task.cancel.clone(), task.delegate.clone())
	}
	progress := task.clients[0].poll()!
	if !progress.ready { return ConnectPoll{} }
	task.clients.clear()
	task.cancel_guards.clear()
	task.finished = true
	return ConnectPoll{ ready: true, client: progress.client }
}
pub interface WorkspaceUi {
	toggle_connection_modal(options &RemoteConnectionOptions, window u64) ?PromptHandle
	dismiss_active_connection_modal()
}
pub fn connect_with_modal(workspace &WorkspaceUi, options RemoteConnectionOptions, window u64, environment &PromptEnvironment, services arc.Arc[UpdateServices], runtime arc.Arc[RuntimeBinding]) !ConnectTask {
	if runtime.get().runtime.has_active_connection(&options) { return connect_reusing_pool(options, services, runtime) }
	prompt := workspace.toggle_connection_modal(&options, window) or { return error('Failed to open remote connection dialog') }
	return connect('setup', options, prompt, window, environment, services, runtime)
}
pub fn dismiss_connection_modal(workspace &WorkspaceUi) { workspace.dismiss_active_connection_modal() }
