// vtest vflags: -ownership
// SPDX-License-Identifier: Apache-2.0
module gpuihotreload

fn test_decode() {
	text := '{"HotReload":{"templates":[],"assets":[],"ms_elapsed":0,"for_build_id":1,"for_pid":2,"jump_table":{"lib":"unused-test-patch","map":{"7":8},"aslr_reference":0,"new_base_address":0,"ifunc_count":0}}}'
	m := decode(&text)!
	assert m.build? == 1 && m.pid? == 2
	assert m.table?.addresses[7] == 8
}

struct Fixture {
mut:
	frames []Frame
	logs []string
	applied []string
	fail string
	url string
	reads int
	references int
}

fn release_fixture(id u64) { assert id == 7 }

fn (mut f Fixture) reference() u64 {
	f.references++
	return 99
}

fn (mut f Fixture) connect(address &string) !Socket {
	assert *address == 'localhost:1234'
	if f.fail == 'connect' { return error('unavailable') }
	return Socket{id: 7, release: release_fixture}
}

fn (mut f Fixture) open_websocket(id u64, endpoint &string) ! {
	assert id == 7
	if f.fail == 'open' { return error('handshake') }
	f.url = endpoint.clone()
}

fn (mut f Fixture) next_frame(id u64) !Frame {
	assert id == 7
	f.reads++
	if f.fail == 'read' { return error('read') }
	if f.frames.len == 0 { return Frame{} }
	return f.frames.pop_left()
}

fn (mut f Fixture) apply_patch(table JumpTable) ! {
	if table.lib == 'bad' { return error('incompatible') }
	f.applied << table.lib.clone()
}

fn (mut f Fixture) log(level Level, message string) {
	f.logs << '${level} ${message}'
}

fn config() Config {
	return Config{address: 'localhost:1234', endpoint: 'ws://localhost:1234/ws', build_id: 1, process_id: 2}
}

fn patch(build string, pid string, name string) Frame {
	return Frame{kind: .text, text: '{"HotReload":{"templates":[],"assets":[],"ms_elapsed":0,"for_build_id":${build},"for_pid":${pid},"jump_table":{"lib":"${name}","map":{},"aslr_reference":0,"new_base_address":0,"ifunc_count":0}}}'}
}

fn test_initialization_filtering_and_drain() {
	mut f := Fixture{frames: [Frame{}, Frame{kind: .other},
		Frame{kind: .text, text: '"HotPatchStart"'},
		Frame{kind: .text, text: '"FullReloadCommand"'},
		Frame{kind: .text, text: '{"HotReload":{"templates":[],"assets":[],"ms_elapsed":0,"for_build_id":1,"for_pid":2}}'},
		patch('null','2','no build'), patch('1','null','no pid'),
		patch('3','2','other build'), patch('1','3','other pid'),
		patch('1','2','bad'), patch('1','2','ok'), Frame{kind: .close}]}
	mut s := HotReload{}
	s.init_hot_reload(&Config{}, mut f)
	assert s.phase() == .idle && f.logs[0].contains('dx serve')
	cfg := config()
	s.init_hot_reload(&cfg, mut f)
	s.init_hot_reload(&cfg, mut f)
	assert f.references == 1 && s.phase() == .connecting
	for _ in 0 .. 9 { s.receive_patches(mut f) }
	assert f.url == 'ws://localhost:1234/ws?aslr_reference=99&build_id=1&pid=2'
	assert f.logs.last().contains('full application restart')
	assert s.phase() == .receiving && s.pending() == 0
	for _ in 0 .. 3 { s.receive_patches(mut f) }
	assert s.phase() == .disconnected && s.socket.len == 0 && s.pending() == 2
	assert !s.apply_next(mut f)
	assert f.logs.last().contains('incompatible')
	assert s.apply_next(mut f)
	assert !s.apply_next(mut f)
	assert f.applied == ['ok']
}

fn test_backpressure_and_order() {
	mut s := HotReload{}
	mut f := Fixture{}
	cfg := config()
	s.init_hot_reload(&cfg, mut f)
	for i in 0 .. 17 { f.frames << patch('1','2',i.str()) }
	for _ in 0 .. 17 { s.receive_patches(mut f) }
	assert s.pending() == 16 && f.reads == 16
	assert s.apply_next(mut f)
	s.receive_patches(mut f)
	assert f.reads == 17
	for _ in 0 .. 16 { assert s.apply_next(mut f) }
	for i in 0 .. 17 { assert f.applied[i] == i.str() }
}

fn test_terminal_errors() {
	for stage in ['connect','open','read','decod'] {
		mut f := Fixture{fail: stage.clone(), frames: [Frame{kind: .text, text: '{'}]}
		mut s := HotReload{}
		cfg := config()
		s.init_hot_reload(&cfg, mut f)
		s.receive_patches(mut f)
		assert s.phase() == .disconnected && s.socket.len == 0
		assert f.logs.last().contains('${stage}ing')
		assert f.logs.last().contains('Restart dx serve')
		s.init_hot_reload(&cfg, mut f)
		s.receive_patches(mut f)
		assert f.references == 1 && s.phase() == .disconnected
	}
}
