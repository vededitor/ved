// vtest vflags: -ownership
module wasmhostv080

#include "@VMODROOT/modules/extensions/wasmhostv080/runtime_fixture.h"

fn C.runtime_test_reset()
fn C.runtime_test_allocate(int, int, uint) u64
fn C.runtime_test_context(u64) voidptr
fn C.runtime_test_touch(u64) int
fn C.runtime_test_poll(u64) int
fn C.runtime_test_release(u64)
fn C.runtime_test_allocated() u32
fn C.runtime_test_released() u32
fn C.runtime_test_cancelled() u32
fn C.runtime_test_polled() u32
fn C.runtime_test_live() u32

fn runtime_test_release(id u64) { C.runtime_test_release(id) }

fn runtime_test_handle(kind NativeKind, outcome int) Handle {
	id := C.runtime_test_allocate(int(kind == .future), outcome, 0)
	return handle(id, kind, runtime_test_release)
}

fn runtime_test_poll_unit(native &Handle) NativePoll[Unit] {
	return match C.runtime_test_poll(native.id()) {
		0 { native_pending[Unit]() }
		1 { native_ready[Unit](Unit{}) }
		2 {
			native_failed[Unit](Failure{ display: 'native display'.clone(), debug: 'native debug chain'.clone() })
		}
		else { panic('invalid runtime fixture outcome') }
	}
}

fn runtime_test_text(_ Unit) string { return 'translated result'.clone() }

fn runtime_test_alive(weak &WeakHandle) bool {
	mut owner := weak.upgrade() or { return false }
	defer { owner.drop() }
	_ = C.runtime_test_touch(owner.id())
	return true
}

fn runtime_test_check_lease(owner &Handle, expected_id u64, expected_kind NativeKind) {
	lease := owner.lease()
	assert lease.id == expected_id && lease.kind == expected_kind
	_ = C.runtime_test_touch(lease.id)
}

fn test_runtime_test_native_allocation_and_idempotent_handle_release() {
	C.runtime_test_reset()
	mut owner := runtime_test_handle(.state, 0)
	assert C.runtime_test_allocated() == 1 && C.runtime_test_live() == 1
	assert owner.kind() == .state && C.runtime_test_touch(owner.id()) == 0
	assert owner.owner.strong_count() == 1
	owner.drop()
	assert C.runtime_test_released() == 1 && C.runtime_test_live() == 0
	owner.drop()
	assert C.runtime_test_released() == 1 && C.runtime_test_cancelled() == 0
}

fn test_runtime_test_arc_clone_weak_upgrade_and_borrowed_lease_lifetime() {
	C.runtime_test_reset()
	mut original := runtime_test_handle(.response, 0)
	id := original.id()
	mut weak := original.downgrade()
	mut weak_copy := weak.clone()
	mut retained := original.clone()
	assert original.owner.strong_count() == 2
	mut upgraded := weak.upgrade() or { panic('live Arc must upgrade') }
	assert upgraded.owner.strong_count() == 3
	runtime_test_check_lease(&upgraded, id, .response)
	original.drop()
	assert retained.owner.strong_count() == 2 && C.runtime_test_released() == 0
	upgraded.drop()
	assert retained.owner.strong_count() == 1
	runtime_test_check_lease(&retained, id, .response)
	assert runtime_test_alive(&weak_copy)
	retained.drop()
	assert !runtime_test_alive(&weak) && !runtime_test_alive(&weak_copy)
	assert C.runtime_test_released() == 1 && C.runtime_test_live() == 0
	weak.drop()
	weak_copy.drop()
	weak_copy.drop()
}

fn test_runtime_test_job_pending_ready_and_idempotent_drop() {
	C.runtime_test_reset()
	mut pending := job[Unit](runtime_test_handle(.future, 1), runtime_test_poll_unit)
	first := pending.poll()
	assert first.state == .pending && first.values.len == 0
	assert C.runtime_test_polled() == 1 && C.runtime_test_live() == 1
	mut completed := pending.poll()
	assert completed.state == .ready
	_ = completed.take()
	assert completed.values.len == 0 && C.runtime_test_polled() == 2
	pending.drop()
	pending.drop()
	assert C.runtime_test_released() == 1 && C.runtime_test_cancelled() == 0
}

fn test_runtime_test_call_completion_releases_state_and_future() {
	C.runtime_test_reset()
	state := runtime_test_handle(.state, 0)
	future := runtime_test_handle(.future, 1)
	weak_state := state.downgrade()
	weak_future := future.downgrade()
	mut task := call_task[Unit, string](state, job[Unit](future, runtime_test_poll_unit), runtime_test_text, false)
	assert task.poll().state == .pending
	assert runtime_test_alive(&weak_state) && runtime_test_alive(&weak_future)
	assert C.runtime_test_released() == 0
	mut result := task.poll()
	assert result.state == .ready
	text := result.take()
	assert text == 'translated result' && result.values.len == 0
	assert !runtime_test_alive(&weak_state) && !runtime_test_alive(&weak_future)
	assert C.runtime_test_allocated() == 2 && C.runtime_test_released() == 2
	assert C.runtime_test_cancelled() == 0
}

fn runtime_test_pending_scope(state Handle, future Handle) {
	mut task := call_task[Unit, string](state, job[Unit](future, runtime_test_poll_unit), runtime_test_text, false)
	assert task.poll().state == .pending
	assert C.runtime_test_live() == 2
}

fn test_runtime_test_dropped_pending_call_cancels_and_releases_captures() {
	C.runtime_test_reset()
	state := runtime_test_handle(.state, 0)
	future := runtime_test_handle(.future, 0)
	weak_state := state.downgrade()
	weak_future := future.downgrade()
	runtime_test_pending_scope(state, future)
	assert !runtime_test_alive(&weak_state) && !runtime_test_alive(&weak_future)
	assert C.runtime_test_released() == 2 && C.runtime_test_live() == 0
	assert C.runtime_test_cancelled() == 1 && C.runtime_test_polled() == 1
}

fn test_runtime_test_initial_trap_and_native_display_debug_failures() {
	C.runtime_test_reset()
	mut trapped := failed_task[Unit, string](runtime_test_handle(.state, 0), Failure{ display: 'trap display'.clone(), debug: 'trap debug chain'.clone() }, true, runtime_test_text)
	trap := trapped.poll()
	assert trap.state == .trap && trap.message == 'trap debug chain' && trap.values.len == 0
	assert C.runtime_test_released() == 1 && C.runtime_test_polled() == 0
	mut displayed := call_task[Unit, string](runtime_test_handle(.state, 0), job[Unit](runtime_test_handle(.future, 2), runtime_test_poll_unit), runtime_test_text, true)
	assert displayed.poll().state == .pending
	display := displayed.poll()
	assert display.state == .failed && display.message == 'native display' && display.values.len == 0
	assert C.runtime_test_released() == 3
	mut debugged := call_task[Unit, string](runtime_test_handle(.state, 0), job[Unit](runtime_test_handle(.future, 2), runtime_test_poll_unit), runtime_test_text, false)
	assert debugged.poll().state == .pending
	debug := debugged.poll()
	assert debug.state == .failed && debug.message == 'native debug chain' && debug.values.len == 0
	assert C.runtime_test_allocated() == 5 && C.runtime_test_released() == 5
	assert C.runtime_test_cancelled() == 0 && C.runtime_test_polled() == 4
}

struct RuntimeTestLinkerCapture {
mut:
	executor Handle @[required]
}

fn runtime_test_linker_release(id u64) {
	mut capture := unsafe { &RuntimeTestLinkerCapture(C.runtime_test_context(id)) }
	capture.executor.drop()
	C.runtime_test_release(id)
}

struct RuntimeTestLinkerHost {
mut:
	created    int
	registered int
}

fn (mut host RuntimeTestLinkerHost) new_linker(executor Handle) Handle {
	assert executor.kind() == .executor
	_ = C.runtime_test_touch(executor.id())
	host.created++
	id := C.runtime_test_allocate(0, 0, sizeof(RuntimeTestLinkerCapture))
	unsafe { *(&RuntimeTestLinkerCapture(C.runtime_test_context(id))) = RuntimeTestLinkerCapture{ executor: executor } }
	return handle(id, .linker, runtime_test_linker_release)
}

fn (mut host RuntimeTestLinkerHost) add_extension_to_linker(value &Handle) {
	assert value.kind() == .linker
	_ = C.runtime_test_touch(value.id())
	host.registered++
}

fn test_runtime_test_linker_once_and_returned_owners_outlive_cache() {
	C.runtime_test_reset()
	mut executor := runtime_test_handle(.executor, 0)
	weak_executor := executor.downgrade()
	mut host := RuntimeTestLinkerHost{}
	mut cache := LinkerCache{}
	mut first := linker(&executor, mut cache, mut host)
	mut second := linker(&executor, mut cache, mut host)
	weak_linker := first.downgrade()
	assert host.created == 1 && host.registered == 1
	assert first.id() == second.id() && first.owner.strong_count() == 3
	assert executor.owner.strong_count() == 2 && C.runtime_test_allocated() == 2
	executor.drop()
	cache.drop()
	cache.drop()
	assert first.owner.strong_count() == 2 && C.runtime_test_released() == 0
	assert runtime_test_alive(&weak_executor) && runtime_test_alive(&weak_linker)
	first.drop()
	assert second.owner.strong_count() == 1
	assert C.runtime_test_touch(second.id()) == 0
	second.drop()
	assert !runtime_test_alive(&weak_linker) && !runtime_test_alive(&weak_executor)
	assert C.runtime_test_released() == 2 && C.runtime_test_live() == 0
	assert C.runtime_test_cancelled() == 0
}
