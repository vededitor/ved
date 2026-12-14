// SPDX-License-Identifier: Apache-2.0
// vtest vflags: -ownership -enable-globals -d gpui_hot_reload
module gpuiapp

import modules.gpui.gpuihotreload as hot

struct ReloadFixture {
mut:
	fail bool = true
}

fn (mut f ReloadFixture) reference() u64 { return 42 }

__global (
	reload_socket_closes int
)

fn close_reload_socket(_ u64) {
	reload_socket_closes++
}

fn (mut f ReloadFixture) connect(_ &string) !hot.Socket {
	return hot.Socket{id: 1, release: close_reload_socket}
}

fn (mut f ReloadFixture) open_websocket(_ u64, _ &string) ! {}

fn (mut f ReloadFixture) next_frame(_ u64) !hot.Frame {
	return hot.Frame{
		kind: .text
		text: '{"HotReload":{"templates":[],"assets":[],"ms_elapsed":0,"for_build_id":1,"for_pid":2,"jump_table":{"lib":"fixture","map":{},"aslr_reference":0,"new_base_address":0,"ifunc_count":0}}}'
	}
}

fn (mut f ReloadFixture) apply_patch(_ hot.JumpTable) ! {
	if f.fail { return error('fixture') }
}

fn (mut f ReloadFixture) log(_ hot.Level, _ string) {}

fn check_refresh(mut app App) int {
	mut host := ReloadFixture{}
	cfg := hot.Config{address: 'fixture', endpoint: 'ws://fixture', build_id: 1, process_id: 2}
	app.hot_reload.init_hot_reload(&cfg, mut host)
	app.windows_by_id[1] = [Window{handle: WindowHandle{id: 1}}]
	app.hot_reload.receive_patches(mut host)
	assert !app.apply_hot_reload(mut host)
	app.flush_effects()
	assert !app.windows_by_id[1][0].refreshing
	host.fail = false
	app.hot_reload.receive_patches(mut host)
	assert app.apply_hot_reload(mut host)
	app.flush_effects()
	assert app.windows_by_id[1][0].refreshing && app.windows_by_id[1][0].dirty
	return 0
}

fn run_reload_fixture() {
	cell := new_app(new_platform(PlatformSnapshot{family: .linux}),
		new_resource(11, unsafe { static_resource_release(no_release) }),
		new_resource(12, unsafe { static_resource_release(no_release) }))
	borrow := cell.borrow_mut(@FILE_LINE)
	assert borrow.update(check_refresh) == 0
}

fn test_refresh_only_after_success_and_close_on_teardown() {
	reload_socket_closes = 0
	run_reload_fixture()
	assert reload_socket_closes == 1
}
