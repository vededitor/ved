// vtest vflags: -ownership
module iosplatform

import sync.arc

#include "@VMODROOT/modules/platform/ios/iosplatform/ownership_checks/heap_checks.h"

fn C.zed_cleanup_begin()
fn C.zed_cleanup_end() int
fn C.zed_cleanup_allocations() int
fn C.zed_cleanup_live_size(index int) u64

fn begin_state_cleanup_check() {
	$if track_heap ? {
		C.zed_cleanup_begin()
	}
}

fn finish_state_cleanup_check(label string) {
	$if track_heap ? {
		live := C.zed_cleanup_end()
		assert C.zed_cleanup_allocations() > 0
		if live > 0 {
			for index in 0 .. live {
				println('${label}: live allocation size ${C.zed_cleanup_live_size(index)}')
			}
		}
		assert live == 0, label
	}
}

fn cleanup_native(id u64) Resource { return native_resource(id, StaticRelease{}) }

fn cleanup_create_resource(_ &Resource, kind ResourceKind, _ &NativeObjects) Resource {
	return cleanup_native(u64(kind) + 100)
}

struct CleanupObserver implements Owned, Drop {
	id u64
mut:
	notifier DisplayNotifier
}

fn (observer &CleanupObserver) identity() u64 { return observer.id }

fn (mut observer CleanupObserver) drop() { observer.notifier.drop() }

fn cleanup_add_observer(_ &Resource, kind DisplayNotification, notifier DisplayNotifier) Resource {
	return unsafe { resource(CleanupObserver{ id: u64(kind) + 200, notifier: notifier }) }
}

fn cleanup_remove_observer(_ &Resource, _ &Resource) {}

struct CleanupDisplayTask implements Owned, Drop {
mut:
	task DisplayTask
}

fn (_ &CleanupDisplayTask) identity() u64 { return 300 }

fn (mut owner CleanupDisplayTask) drop() { owner.task.drop() }

fn cleanup_spawn_display(_ &Resource, _ &Resource, task DisplayTask) Resource {
	return unsafe { resource(CleanupDisplayTask{ task: task }) }
}

fn cleanup_log(_ &Resource, _ LogLevel, _ &string) {}

fn cleanup_dispatch(_ &Resource, _ &IosPlatform, event CallbackEvent) bool {
	defer { drop_owned(event) }
	return event.action.len > 0
}

fn cleanup_callback(id u64) Callback {
	return Callback{ capture: cleanup_native(id), dispatch: unsafe { callback_dispatch(cleanup_dispatch) } }
}

fn cleanup_api() NativeApi {
	return unsafe {
		native_api(NativeApiDefinition{
			create_resource:         cleanup_create_resource
			add_display_observer:    cleanup_add_observer
			remove_display_observer: cleanup_remove_observer
			spawn_display_task:      cleanup_spawn_display
			log:                     cleanup_log
		})
	}
}

fn check_owned_platform_cleanup() {
	mut platform := new_platform(cleanup_native(1), cleanup_api())
	mut second := platform.clone()
	mut weak := platform.downgrade()
	platform.on_displays_changed(cleanup_callback(10))
	platform.on_displays_changed(cleanup_callback(11))
	platform.on_quit(cleanup_callback(12))
	assert platform.deliver(.displays, CallbackEvent{ action: 'notify'.to_owned() })
	assert platform.deliver(.quit, CallbackEvent{})
	platform.drop()
	assert second.inner.strong_count() == 1
	second.drop()
	assert weak.upgrade() == none
	weak.drop()
}

fn test_platform_releases_inline_state_mutexes_observers_and_callbacks() {
	begin_state_cleanup_check()
	check_owned_platform_cleanup()
	finish_state_cleanup_check('platform, display queue, and callback owners')
}

fn cleanup_result() TaskResult {
	return TaskResult{
		errors:      ['owned error'.to_owned()]
		paths:       ['owned path'.to_owned()]
		credentials: [Credentials{ username: 'owned user'.to_owned(), password: [
			u8(1),
			2,
			3,
		] }]
	}
}

fn check_completed_channel_cleanup() {
	mut sender, mut receiver := channel()
	assert sender.send(cleanup_result())
	result := receiver.try_receive() or { panic('missing result') }
	assert result.errors.len == 1 && result.errors[0] == 'owned error'
	assert result.credentials[0].password.len == 3
	assert result.credentials[0].password[0] == 1 && result.credentials[0].password[1] == 2 && result.credentials[0].password[2] == 3
	drop_owned(result)
	sender.drop()
	receiver.drop()
}

fn check_cancelled_channel_cleanup() {
	mut sender, mut receiver := channel()
	receiver.drop()
	assert !sender.send(cleanup_result())
	sender.drop()
	mut other_sender, mut other_receiver := channel()
	other_sender.drop()
	result := other_receiver.try_receive() or { panic('missing cancellation') }
	assert result.errors.len == 1 && result.errors[0] == 'oneshot sender was dropped'
	drop_owned(result)
	other_receiver.drop()
	mut task := ready_task(cleanup_result())
	task.drop()
}

fn test_channels_release_state_and_payloads_after_completion_and_cancellation() {
	begin_state_cleanup_check()
	check_completed_channel_cleanup()
	check_cancelled_channel_cleanup()
	finish_state_cleanup_check('channel completion, cancellation, and queued payloads')
}

fn check_display_queue_cleanup() {
	mut platform := new_platform(cleanup_native(2), cleanup_api())
	weak := platform.downgrade()
	platform.drop()
	mut queue := arc.new(DisplayQueue{ data: state_cell(DisplayQueueData{}) })
	mut notifier := DisplayNotifier{ queue: queue.clone(), native: cleanup_native(20), log: cleanup_log }
	mut task := DisplayTask{ queue: queue.clone(), state: weak }
	notifier.notify()
	notifier.notify()
	task.pump()
	assert queue.get().data.value.pending == 0
	task.drop()
	notifier.notify()
	assert !queue.get().data.value.receiver_open
	notifier.drop()
	queue.drop()
}

fn test_display_queue_releases_its_last_owner_after_receiver_cancellation() {
	begin_state_cleanup_check()
	check_display_queue_cleanup()
	finish_state_cleanup_check('standalone display queue and mutex')
}

fn cleanup_notify_many(notifier DisplayNotifier, count int) {
	defer { drop_owned(notifier) }
	for _ in 0 .. count { notifier.notify() }
}

fn test_concurrent_notifications_are_serialized_without_losing_events() {
	mut queue := arc.new(DisplayQueue{ data: state_cell(DisplayQueueData{}) })
	mut notifier := DisplayNotifier{ queue: queue.clone(), native: cleanup_native(21), log: cleanup_log }
	first := spawn cleanup_notify_many(notifier.clone(), 500)
	second := spawn cleanup_notify_many(notifier.clone(), 500)
	first.wait()
	second.wait()
	assert queue.get().data.value.pending == 1000
	notifier.drop()
	queue.drop()
}
