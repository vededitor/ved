// vtest vflags: -ownership
module visualtestcontext

#include "@VMODROOT/modules/gpui/visualtestcontext/ownership_checks/heap_checks.h"

fn C.zed_cleanup_begin()
fn C.zed_cleanup_end() int
fn C.zed_cleanup_allocations() int
fn C.zed_visual_reset_releases()
fn C.zed_visual_release()
fn C.zed_visual_releases() int

fn cleanup_release(id u64) {
	assert id == 91
	C.zed_visual_release()
}

fn cleanup_mark_test(mut app App) int {
	app.mode = .test
	return 23
}

fn cleanup_is_test(app &App) bool {
	return app.mode == .test
}

fn exercise_owned_app_cell() {
	mut cell := app_cell(App{ native: native_resource(91, unsafe { static_release(cleanup_release) }) })
	mut cloned := cell.clone()
	mut weak := cell.core.downgrade()
	assert cell.core.strong_count() == 2
	assert cell.update[int](cleanup_mark_test) == 23
	assert cloned.read[bool](cleanup_is_test)
	assert cell.borrow_count() == 0
	cell.drop()
	assert cloned.core.strong_count() == 1
	assert C.zed_visual_releases() == 0
	cloned.drop()
	assert C.zed_visual_releases() == 1
	assert weak.upgrade() == none
	weak.drop()
}

fn test_app_cell_releases_inline_state_atomic_and_native_owner() {
	for _ in 0 .. 32 {
		C.zed_visual_reset_releases()
		$if track_heap ? {
			C.zed_cleanup_begin()
		}
		exercise_owned_app_cell()
		$if track_heap ? {
			live := C.zed_cleanup_end()
			assert C.zed_cleanup_allocations() > 0
			assert live == 0
		}
	}
}
