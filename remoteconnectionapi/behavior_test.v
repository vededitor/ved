// vtest vflags: -ownership
module remoteconnectionapi
import sync.arc

struct Probe {
mut:
	operations []string
	text string = 'password'
	masked bool
	passwords [][]u8
	sender_drops int
	watch_drops int
	cancellations []CancellationSender
}
struct TestEditor { probe arc.Arc[Probe] }
fn (editor &TestEditor) set_masked(masked bool) { mut p := unsafe { editor.probe.get() }; p.masked = masked }
fn (editor &TestEditor) text() string { return editor.probe.get().text.clone() }
fn (editor &TestEditor) clear() { mut p := unsafe { editor.probe.get() }; p.text = ''; p.operations << 'clear' }
fn (editor &TestEditor) focus_handle() u64 { return 7 }
fn (editor &TestEditor) render() string { return 'editor-view' }
struct TestEncryptor { fail bool }
fn (encryptor &TestEncryptor) encrypt(text &string) !EncryptedPassword { if encryptor.fail { return error('encryption failed') }; return EncryptedPassword{ ciphertext: ('fixture:' + *text).bytes() } }
struct TestSender implements Drop { probe arc.Arc[Probe] mut: dropped bool }
fn (mut sender TestSender) send(value EncryptedPassword) ! { mut p := unsafe { sender.probe.get() }; p.passwords << value.ciphertext }
fn (mut sender TestSender) drop() { if sender.dropped { return }; sender.dropped = true; mut p := unsafe { sender.probe.get() }; p.sender_drops++; sender.probe.drop() }
struct TestWatch implements Drop { probe arc.Arc[Probe] mut: dropped bool }
fn (mut watch TestWatch) drop() { if watch.dropped { return }; watch.dropped = true; mut p := unsafe { watch.probe.get() }; p.watch_drops++; watch.probe.drop() }
struct TestUi { probe arc.Arc[Probe] }
fn (ui &TestUi) focus(handle u64) { mut p := unsafe { ui.probe.get() }; p.operations << 'focus:${handle}' }
fn (ui &TestUi) notify(id u64) { mut p := unsafe { ui.probe.get() }; p.operations << 'notify:${id}' }
fn (ui &TestUi) watch_cancellation(id u64, generation u64, rx CancellationReceiver) CancellationTask { return TestWatch{ probe: ui.probe.clone() } }
fn (ui &TestUi) log_debug(message &string) { mut p := unsafe { ui.probe.get() }; p.operations << message.clone() }
fn environment(probe &arc.Arc[Probe], fail bool) arc.Arc[PromptEnvironment] { return arc.new(PromptEnvironment{ ui: TestUi{ probe: probe.clone() }, encryptor: TestEncryptor{ fail: fail } }) }
fn prompt_fixture(probe &arc.Arc[Probe], fail bool) RemoteConnectionPrompt { return new_prompt(ConnectionInfo{ connection_string: 'host'.clone(), nickname: 'named'.clone() }, arc.new(EditorBinding{ editor: TestEditor{ probe: probe.clone() } }), environment(probe, fail), 10) }
fn discard_prompt(prompt RemoteConnectionPrompt) {}
fn test_prompt_mask_confirmation_and_destructor_cancellation() {
	probe := arc.new(Probe{})
	mut prompt := prompt_fixture(&probe, false)
	tx, rx := cancellation_channel()
	prompt.set_cancellation_tx(tx)
	cancel, receiver := cancellation_channel()
	prompt.set_prompt('Password:'.clone(), TestSender{ probe: probe.clone() }, receiver)
	assert prompt.has_prompt() && prompt.is_masked() && probe.get().masked
	view := prompt.render(&Theme{ font_family: 'mono', font_size: 14 }, true)
	assert view.mask_button && view.caps_lock_warning && view.mask_icon == 'Eye'
	prompt.toggle_mask()
	assert !prompt.is_masked() && !probe.get().masked
	prompt.confirm()
	assert !prompt.has_prompt() && probe.get().text == ''
	assert probe.get().passwords[0].bytestr() == 'fixture:password'
	assert prompt.render(&Theme{}, false).status? == 'Connecting…'
	assert !rx.is_cancelled()
	discard_prompt(prompt)
	assert rx.is_cancelled()
	assert probe.get().sender_drops == 1 && probe.get().watch_drops == 1
	drop_owned(cancel)
}
fn test_prompt_stale_cancellation_and_yes_no() {
	probe := arc.new(Probe{})
	mut prompt := prompt_fixture(&probe, false)
	mut first, rx1 := cancellation_channel()
	prompt.set_prompt('First'.clone(), TestSender{ probe: probe.clone() }, rx1)
	first_generation := prompt.generation()
	mut second, rx2 := cancellation_channel()
	prompt.set_prompt('Continue yes/no?'.clone(), TestSender{ probe: probe.clone() }, rx2)
	first.send()
	prompt.cancel_prompt_generation(first_generation)
	assert prompt.has_prompt() && !prompt.is_masked()
	assert !prompt.render(&Theme{}, true).mask_button
	second.send()
	prompt.poll_prompt_cancellation()
	assert !prompt.has_prompt()
	assert !prompt.render(&Theme{}, true).caps_lock_warning
}
fn test_confirmation_clears_editor_after_encryption_failure() {
	probe := arc.new(Probe{})
	mut prompt := prompt_fixture(&probe, true)
	cancel, receiver := cancellation_channel()
	prompt.set_prompt('Secret'.clone(), TestSender{ probe: probe.clone() }, receiver)
	prompt.confirm()
	assert probe.get().text == '' && probe.get().passwords.len == 0 && !prompt.has_prompt()
	drop_owned(cancel)
}
struct TestEntity { probe arc.Arc[Probe] }
fn (entity &TestEntity) info() ConnectionInfo { return ConnectionInfo{ connection_string: 'host', nickname: 'Alias' } }
fn (entity &TestEntity) confirm() { mut p := unsafe { entity.probe.get() }; p.operations << 'confirm' }
fn (entity &TestEntity) cancel_connection() { mut p := unsafe { entity.probe.get() }; p.cancellations.clear() }
fn (entity &TestEntity) focus_handle() u64 { return 7 }
fn (entity &TestEntity) set_prompt(text string, tx PasswordSender, cancellation CancellationReceiver) { mut p := unsafe { entity.probe.get() }; p.operations << 'prompt:${text}' }
fn (entity &TestEntity) set_status(status ?string) { mut p := unsafe { entity.probe.get() }; if value := status { p.operations << 'status:${value}' } }
fn (entity &TestEntity) set_cancellation_tx(tx CancellationSender) { mut p := unsafe { entity.probe.get() }; p.cancellations << tx }
struct TestModalUi { probe arc.Arc[Probe] }
fn (ui &TestModalUi) create_prompt(info ConnectionInfo) PromptHandle { return prompt_handle(TestEntity{ probe: ui.probe.clone() }) }
fn (ui &TestModalUi) emit_dismiss(id u64) { mut p := unsafe { ui.probe.get() }; p.operations << 'dismiss:${id}' }
fn test_modal_header_and_weak_lifetimes() {
	probe := arc.new(Probe{})
	ui := TestModalUi{ probe: probe.clone() }
	mut modal := new_modal(&RemoteConnectionOptions{ kind: .ssh, connection_string: 'host' }, ['path'], &ui, 3)
	assert !modal.on_before_dismiss() && modal.fade_out_background() && modal.focus_handle() == 7
	modal.confirm()
	view := modal.render(&Theme{})
	assert view.header.main_label == 'Alias' && view.header.meta_label? == '(host)' && view.width_rems == 34
	modal.dismiss(&ui)
	assert modal.on_before_dismiss() && 'dismiss:3' in probe.get().operations
	wsl := SshConnectionHeader{ connection_string: 'Ubuntu', is_wsl: true }.render()
	assert wsl.icon == 'Linux'
	weak := make_expired_prompt(&probe)
	assert weak.upgrade() == none
}
fn make_expired_prompt(probe &arc.Arc[Probe]) WeakPrompt { handle := prompt_handle(TestEntity{ probe: probe.clone() }); return handle.downgrade() }
struct TestUpdater { fail bool }
fn (updater &TestUpdater) download_remote_server_release(channel ReleaseChannel, version ?string, platform &RemotePlatform, status StatusSink) !string { message := 'Downloading'; status.update(&message); if updater.fail { return error('offline') }; return '/cache/server' }
fn (updater &TestUpdater) get_remote_server_release_url(channel ReleaseChannel, version ?string, platform &RemotePlatform) !OptionalString { return OptionalString{ value: 'https://downloads/server' } }
struct TestLogger { probe arc.Arc[Probe] }
fn (logger &TestLogger) warn(message &string) { mut p := unsafe { logger.probe.get() }; p.operations << message.clone() }
fn updates(probe &arc.Arc[Probe], fail bool) arc.Arc[UpdateServices] { return arc.new(UpdateServices{ updater: TestUpdater{ fail: fail }, logger: TestLogger{ probe: probe.clone() } }) }
fn test_delegates_password_download_and_background_warning() {
	probe := arc.new(Probe{})
	ui := prompt_handle(TestEntity{ probe: probe.clone() })
	delegate := new_delegate(1, ui.downgrade(), EncryptedPassword{ ciphertext: [u8(1), 2] }, updates(&probe, false))
	cancel, rx := cancellation_channel()
	delegate.ask_password('Password?', TestSender{ probe: probe.clone() }, rx)
	assert probe.get().passwords[0] == [u8(1), 2]
	assert delegate.download_server_binary_locally(RemotePlatform{ os: 'linux', arch: 'x86_64' }, .stable, none)! == '/cache/server'
	assert 'status:Downloading' in probe.get().operations
	assert delegate.get_download_url(RemotePlatform{}, .stable, none)!.value? == 'https://downloads/server'
	background := new_background_delegate(updates(&probe, true))
	if _ := background.download_server_binary_locally(RemotePlatform{ os: 'linux', arch: 'arm64' }, .stable, '1.0.0') { assert false } else { assert err.msg().contains('version: 1.0.0, os: linux, arch: arm64') }
	cancel2, rx2 := cancellation_channel()
	background.ask_password('Unexpected', TestSender{ probe: probe.clone() }, rx2)
	assert probe.get().operations.last().contains('Pooled remote connection unexpectedly requires a password')
	drop_owned(cancel); drop_owned(cancel2)
}
struct TestTransport {}
fn (transport &TestTransport) connection_id() u64 { return 1 }
struct TestClient {}
fn (client &TestClient) client_id() u64 { return 2 }
struct TestConnectionFuture { ready bool }
fn (mut future TestConnectionFuture) poll() !ConnectionPoll { return if future.ready { ConnectionPoll{ ready: true, connections: [RemoteTransport(TestTransport{})] } } else { ConnectionPoll{} } }
fn (mut future TestConnectionFuture) drop() {}
struct TestClientFuture {}
fn (mut future TestClientFuture) poll() !ClientPoll { return ClientPoll{ ready: true, client: ClientHandle{ entity: TestClient{} } } }
fn (mut future TestClientFuture) drop() {}
struct TestRuntime { active bool ready bool }
fn (runtime &TestRuntime) has_active_connection(options &RemoteConnectionOptions) bool { return runtime.active }
fn (runtime &TestRuntime) start_connect(options RemoteConnectionOptions, delegate DelegateHandle) ConnectionFuture { return TestConnectionFuture{ ready: runtime.ready } }
fn (runtime &TestRuntime) start_client(identifier &string, connection RemoteTransport, cancellation CancellationReceiver, delegate DelegateHandle) ClientFuture { assert !cancellation.is_cancelled(); return TestClientFuture{} }
struct TestWorkspace { probe arc.Arc[Probe] }
fn (workspace &TestWorkspace) toggle_connection_modal(options &RemoteConnectionOptions, window u64) ?PromptHandle { mut p := unsafe { workspace.probe.get() }; p.operations << 'modal'; return prompt_handle(TestEntity{ probe: workspace.probe.clone() }) }
fn (workspace &TestWorkspace) dismiss_active_connection_modal() { mut p := unsafe { workspace.probe.get() }; p.operations << 'dismiss-modal' }
fn test_connection_pool_reuse_and_cancellation_race() {
	probe := arc.new(Probe{})
	workspace := TestWorkspace{ probe: probe.clone() }
	env := environment(&probe, false)
	mut pooled := connect_with_modal(&workspace, RemoteConnectionOptions{ connection_string: 'host' }, 1, env.get(), updates(&probe, false), arc.new(RuntimeBinding{ runtime: TestRuntime{ active: true, ready: true } }))!
	result := pooled.poll()!
	assert result.ready && result.client?.entity.client_id() == 2
	assert 'modal' !in probe.get().operations
	ui := prompt_handle(TestEntity{ probe: probe.clone() })
	mut connecting := connect('id', RemoteConnectionOptions{ connection_string: 'host' }, ui.clone(), 1, env.get(), updates(&probe, false), arc.new(RuntimeBinding{ runtime: TestRuntime{} }))
	assert !connecting.poll()!.ready
	ui.owner.get().entity.cancel_connection()
	cancelled := connecting.poll()!
	assert cancelled.ready && cancelled.client == none
	dismiss_connection_modal(&workspace)
	assert 'dismiss-modal' in probe.get().operations
}
