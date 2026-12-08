module crashreporting

import sync.arc

fn fixture_init() InitCrashHandler {
	return InitCrashHandler{ session_id: 'session-1', zed_version: '1.2.3', binary: 'zed', release_channel: 'stable', commit_sha: 'abc' }
}

fn test_wire_messages_tags_atomic_batches_and_legacy_crash_data() {
	client := arc.new(Client{ id: 7 })
	mut env := Environment{}
	set_user_info(&client, UserInfo{ metrics_id: 'metrics-1'.to_owned(), is_staff: false }, mut env)
	set_gpu_info(&client, GpuSpecs{ device_name: 'GPU', driver_name: 'driver' }, mut env)
	set_tags(&client, [
		TagUpdate{ key: 'sentry[tags][state]', value: 'first'.to_owned() },
		TagUpdate{ key: 'sentry[tags][state]', value: 'second'.to_owned() },
	], mut env)
	set_tag(&client, sentry_user_id, none, mut env)
	mut server := new_server('/logs')
	for i in 0 .. env.packets.len {
		server.on_message(env.packets[i].kind, env.packets[i].data.clone())
	}
	assert sentry_user_id !in server.tags
	assert server.tags['sentry[user][is_staff]'] == 'false'
	assert server.tags['sentry[tags][state]'] == 'second'
	assert (server.active_gpu or { panic('GPU missing') }).device_name == 'GPU'
	assert env.packets[0].data.bytestr().starts_with('{"SetTags":[[')
	shutdown_crash_handler(&client, mut env)
	server.on_message(0, env.packets.last().data.clone())
	assert server.shutdown.load()
	legacy := '{"init":{"session_id":"old","zed_version":"1","binary":"zed","release_channel":"stable","commit_sha":"a"},"panic":null,"minidump_error":null,"gpus":[],"active_gpu":null,"user_info":{"metrics_id":"old"}}'.bytes()
	restored := decode_crash_info(&legacy) or { panic(err) }
	assert restored.init.session_id == 'old' && restored.tags.len == 0 && restored.abort_message == none
	malformed := '{"Init":{"session_id":"missing-fields"}}'.bytes()
	if _ := decode_message(&malformed) {
		assert false
	}
}

fn fixture_word(value u64, size int) []u8 {
	mut bytes := []u8{len: size}
	for i in 0 .. size { bytes[i] = u8(value >> u32(i * 8)) }
	return bytes
}

fn test_abort_diagnostic_reads_lossy_utf8_redaction_and_platform_hooks() {
	mut env := Environment{ abort_symbol: 100, thread_name: 'worker'.to_owned() }
	assert abort_message_address(mut env) == ?u64(100)
	env.memory[100] = fixture_word(200, 8)
	env.memory[200] = fixture_word(4096, 4)
	mut bytes := []u8{len: 4092}
	message := ' free(): invalid pointer \n'.bytes()
	for i, b in message { bytes[i] = b }
	env.memory[204] = bytes
	assert read_abort_message(AbortMessageLocation{ pid: 10, address: 100 }, mut env) or { '' } == 'free(): invalid pointer'
	for size in [u32(0), 23, 4097] {
		assert abort_message_read_len(size, mut env) == none
	}
	for size in [u32(4096), 8192, 65536] {
		assert abort_message_read_len(size, mut env) == ?int(4092)
	}
	invalid := [u8(32), 0xff, 0xe2, 0x82, 0, 65]
	assert parse_abort_message(&invalid) or { '' } == '��'
	padded := '\u2003text\u3000'.bytes()
	assert parse_abort_message(&padded) or { '' } == 'text'
	mut mac := Environment{ platform: .macos, current_thread: 8, threads: [u32(8), 9, 10], dump_error: 'cannot dump', thread_name: 'named' }
	client := arc.new(Client{ id: 1 })
	mac.signal_client = client.clone()
	assert !handle_crash(CrashContext{ signal: 11 }, mut mac)
	assert handle_crash(CrashContext{ signal: 11 }, mut mac)
	assert mac.events.filter(it.starts_with('dump:')).len == 1
	assert 'thread_suspend:9' in mac.events && 'thread_resume:10' in mac.events
	assert 'thread_suspend:8' !in mac.events
	force_backtrace(mut mac)
	text := 'panic text'
	trigger_backtrace_hook(&text, mut mac)
	assert mac.variables['RUST_BACKTRACE'] == '1' && mac.events.last() == 'exit:1'
	secret := 'byte index 4 is out of bounds of `PRIVATE`'
	panic_hook(client.clone(), &secret, Location{ file: 'main.rs', line: 4, column: 8 }, mut mac)
	packet := decode_message(&mac.packets[mac.packets.len - 1].data) or { panic(err) }
	assert !packet.panic_data.message.contains('PRIVATE') && packet.panic_data.message.ends_with('`<redacted>`')
	assert packet.panic_data.span == 'main.rs:4' && mac.events.last() == 'abort'
	assert mac.panic_thread_id.load() == 8
}

fn test_lazy_connection_retry_keepalive_lifetime_and_windows_spawn() {
	mut env := Environment{ connect_failures: 2, abort_symbol: 500 }
	future := init(fixture_init(), InitCallbacks{})
	assert env.spawned.len == 0 && env.packets.len == 0
	pending1 := future.poll(mut env).take_pending() or { panic(err) }
	pending2 := pending1.poll(mut env).take_pending() or { panic(err) }
	client := pending2.poll(mut env).take_client() or { panic(err) }
	assert env.spawned.len == 1 && env.connect_attempts == 3
	assert env.waits == [u64(100), 100]
	assert env.packets.len == 2 && env.keepalives.len == 1
	handler_closed := env.keepalives[0].handler.closed.clone()
	child_closed := env.keepalives[0].child.get().closed.clone()
	assert client.strong_count() == 4
	poll_keepalive(mut env)
	assert env.keepalives.len == 1 && env.waits.last() == 10000
	env.fail_ping_after = env.ping_calls
	poll_keepalive(mut env)
	assert env.keepalives.len == 0
	assert handler_closed.load() && child_closed.load(), 'handler:${handler_closed.load()} child:${child_closed.load()}'
	assert client.strong_count() == 3
	mut win := Environment{ platform: .windows }
	exe := 'C:\\Zed 🦀\\zed.exe'
	socket := 'C:\\temp\\zed.sock'
	handle := spawn_crash_handler(&exe, &socket, mut win)
	assert handle.id == 0 && win.spawned[0].force_off_feedback
	assert win.spawned[0].command_line_utf16.last() == 0
	assert win.spawned[0].command_line_utf16.any(it >= 0xd800 && it <= 0xdbff)
	assert win.events == ['CloseHandle(process)', 'CloseHandle(thread)']
}

fn fixture_compress(input &NativeHandle, output &NativeHandle, level int, mut env Environment) ! {
	assert level == 0
	input_path := env.open_paths[input.id].clone()
	output_path := env.open_paths[output.id].clone()
	mut bytes := [u8(0x28), 0xb5, 0x2f, 0xfd]
	bytes << env.files[input_path]
	env.files[output_path] = bytes
	env.events << 'compressed'
}

fn test_server_dump_close_compress_rename_persist_and_timeout() {
	unix_base := '/logs'
	unix_child := 'C:relative\\part'
	assert join_path(&unix_base, &unix_child, .linux) == '/logs/C:relative\\part'
	windows_base := 'C:\\logs'
	rooted_child := '\\dump'
	assert join_path(&windows_base, &rooted_child, .windows) == 'C:\\dump'
	assert with_extension('dir.ext\\leaf', 'dmp', .linux) == 'dir.dmp'
	assert with_extension('dir.ext\\leaf', 'dmp', .windows) == 'dir.ext\\leaf.dmp'
	for no_file in ['', '.', '..', '/'] {
		assert with_extension(no_file.clone(), 'dmp', .linux) == no_file
	}
	assert with_extension('C:\\', 'dmp', .windows) == 'C:\\'
	assert with_extension('/logs/name/', 'dmp', .linux) == '/logs/name.dmp'
	assert with_extension('/logs/.hidden', 'dmp', .linux) == '/logs/.hidden.dmp'
	mut env := Environment{ adapters: NativeAdapters{ compress_zstd: fixture_compress }, gpu_info: [GpuInfo{ device_name: 'GPU', device_pci_id: 42 }] }
	mut server := new_server('/logs')
	server.on_message(0, encode_message(&CrashServerMessage{ kind: .init, init_data: fixture_init() }) or { panic(err) })
	server.tags['sentry[z]'] = 'last'
	server.tags['sentry[a]'] = 'first'
	created := server.create_minidump_file(mut env) or { panic(err) }
	closed := created.file.closed.clone()
	path := created.path.clone()
	env.files[path] = 'dump'.bytes()
	assert server.on_minidump_created(created.into_dump(), mut env) == .exit
	assert closed.load()
	assert env.files['/logs/session-1.dmp'][..4] == [u8(0x28), 0xb5, 0x2f, 0xfd]
	assert env.events.index('compressed') < env.events.index('rename:/logs/session-1.zstd:/logs/session-1.dmp'), env.events.str()
	record_bytes := env.files['/logs/session-1.json'].clone()
	record := decode_crash_info(&record_bytes) or { panic(err) }
	assert record.init.session_id == 'session-1' && record.gpus.len == 1 && record.minidump_error == none
	assert record.tags['sentry[a]'] == 'first'
	assert server.on_minidump_created(DumpResult{ failure: 'native dump failure' }, mut env) == .exit
	failure_bytes := env.files['/logs/session-1.json'].clone()
	failure := decode_crash_info(&failure_bytes) or { panic(err) }
	assert failure.minidump_error or { '' } == 'native dump failure'
	socket := 'sidecar.sock'
	mut timed := crash_server(&socket, '/logs', mut env) or { panic('bind failed') }
	timed.advance(9999)
	assert timed.active
	timed.advance(1)
	assert !timed.active && timed.server.shutdown.load()
	mut connected := crash_server(&socket, '/logs', mut env) or { panic('bind failed') }
	assert connected.connected() == .continue_loop
	connected.advance(10000)
	assert connected.active
	connected.ping()
	connected.advance(59999)
	assert connected.active
	connected.advance(1)
	assert !connected.active
}
