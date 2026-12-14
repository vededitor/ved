// vtest vflags: -ownership
module gpuientitymap

import sync.arc
import modules.project.lsplogstore as native

fn test_identity_counts_generation_and_deferred_release() {
	mut entities := new_entity_map()
	slot := entities.reserve[string]()
	mut entity := entities.insert(slot, 'first'.clone())
	id := entity.entity_id()
	assert id.as_non_zero_u64() == (u64(1) << 32) | 1
	counts := entities.ref_counts_drop_handle()
	assert counts.count(id)? == 1
	mut second := entity.clone()
	weak := entity.downgrade()
	assert counts.count(id)? == 2
	entity.release()
	assert weak.is_upgradable()
	mut third := weak.upgrade()?
	assert counts.count(id)? == 2
	third.release()
	second.release()
	assert !weak.is_upgradable() && counts.count(id)? == 0
	assert weak.release_error()?.contains('effect cycle')
	dropped := entities.take_dropped()
	assert dropped.len() == 1 && dropped.at(0).id == id
	assert counts.count(id) == none
	weak.assert_released()
	mut replacement := entities.insert(entities.reserve[string](), 'second'.clone())
	assert u32(replacement.entity_id().value) == u32(id.value)
	assert replacement.entity_id() != id
	assert !weak.is_upgradable()
	replacement.release()
	_ = entities.take_dropped()
}

fn expired_count_allocation() arc.Weak[SharedRefCounts] {
	mut entities := new_entity_map_with_runtime(false, Runtime{})
	allocation := entities.ref_counts.owner.downgrade()
	mut entity := entities.insert(entities.reserve[int](), 7)
	mut clone := entity.clone()
	weak := entity.downgrade()
	assert weak.is_upgradable()
	mut upgraded := weak.upgrade() or { panic('live entity did not upgrade') }
	entities.assert_valid_context(&upgraded.any_entity)
	upgraded.release()
	clone.release()
	entity.release()
	_ = entities.take_dropped()
	weak.assert_released()
	return allocation
}

fn test_reference_count_allocation_expires_after_map_scope() {
	allocation := expired_count_allocation()
	assert allocation.upgrade() == none
}

fn erased_payload_scope() native.WeakEntity {
	mut entities := new_entity_map_with_runtime(false, Runtime{})
	owner := native.new_entity(90, release_placeholder)
	weak := owner.downgrade()
	mut entity := entities.insert(entities.reserve[native.Entity](), owner)
	lease := entities.lease(&entity)
	assert lease.get().id() == 90
	entities.end_lease(lease)
	assert entities.read(&entity).id() == 90
	entity.release()
	dropped := entities.take_dropped()
	assert dropped.len() == 1
	assert_native_payload_alive(&weak)
	return weak
}

fn assert_native_payload_alive(weak &native.WeakEntity) {
	mut value := weak.upgrade() or { panic('deferred payload was released too early') }
	defer { value.release() }
	assert value.id() == 90
}

fn test_erased_owned_payload_drops_with_collected_values() {
	weak := erased_payload_scope()
	assert weak.upgrade() == none
}

fn pop_owned_payload(owner native.Entity) DroppedEntity {
	mut entities := new_entity_map_with_runtime(false, Runtime{})
	mut entity := entities.insert(entities.reserve[native.Entity](), owner)
	entity.release()
	mut dropped := entities.take_dropped()
	value := dropped.pop()
	assert dropped.len() == 0
	return value
}

fn consume_owned_payload(value DroppedEntity) {
	assert value.values.len == 1
}

fn test_popped_erased_payload_outlives_collection_and_drops_once() {
	owner := native.new_entity(90, release_placeholder)
	weak := owner.downgrade()
	value := pop_owned_payload(owner)
	assert_native_payload_alive(&weak)
	consume_owned_payload(value)
	assert weak.upgrade() == none
}

fn test_heterogeneous_storage_leases_and_borrows() {
	mut entities := new_entity_map()
	mut text := entities.insert(entities.reserve[string](), 'hello'.clone())
	mut number := entities.insert(entities.reserve[int](), 5)
	assert *entities.read(&text) == 'hello'
	assert *number.read(&entities) == 5
	mut lease := entities.lease(&number)
	assert lease.with_mut[bool](fn (mut value int) bool {
		value = 8
		return true
	})
	assert *lease.get() == 8
	entities.end_lease(lease)
	assert *entities.read(&number) == 8
	text.release()
	number.release()
	assert entities.take_dropped().len() == 2
}

fn test_access_scopes_record_only_inner_work_and_filter_cleaned_ids() {
	mut entities := new_entity_map()
	mut first := entities.insert(entities.reserve[int](), 1)
	mut second := entities.insert(entities.reserve[string](), 'second'.clone())
	entities.clear_accessed()
	_ = first.read(&entities)
	entities.push_access_scope()
	_ = second.read(&entities)
	entities.push_access_scope()
	_ = first.read(&entities)
	inner := entities.pop_access_scope()
	assert inner.values.len == 1 && inner.contains(first.entity_id())
	outer := entities.pop_access_scope()
	assert outer.values.len == 2
	frame := entities.take_accessed()
	assert frame.values.len == 2
	entities.restore_accessed(frame.clone())
	entities.push_access_scope()
	entities.extend_accessed([first.entity_id(), second.entity_id()])
	first.release()
	assert entities.take_dropped().len() == 1
	remaining := entities.pop_access_scope()
	assert remaining.values.len == 1 && remaining.contains(second.entity_id())
	entities.clear_accessed()
	entities.extend_accessed(frame.ids())
	assert entities.take_accessed().values.len == 1
	second.release()
	_ = entities.take_dropped()
}

fn reserve_without_insert(entities &EntityMap) EntityId {
	slot := entities.reserve[int]()
	return slot.entity.entity_id()
}

fn test_reserved_slot_can_drop_without_an_inserted_value() {
	mut entities := new_entity_map()
	id := reserve_without_insert(&entities)
	counts := entities.ref_counts_drop_handle()
	assert counts.count(id)? == 0
	assert entities.take_dropped().len() == 0
	assert counts.count(id) == none
}

fn test_downcast_returns_original_handle_on_type_mismatch() {
	mut entities := new_entity_map()
	mut original := entities.insert(entities.reserve[string](), 'value'.clone())
	counts := entities.ref_counts_drop_handle()
	id := original.entity_id()
	mut wrong := original.clone().into_any().downcast[int]()
	assert wrong.typed.len == 0 && wrong.rejected.len == 1
	assert counts.count(id)? == 2
	mut correct := wrong.rejected.pop().downcast[string]()
	mut typed := correct.typed.pop()
	assert *typed.read(&entities) == 'value'
	assert typed.entity_type() == type_id[string]()
	typed.release()
	original.release()
	assert entities.take_dropped().len() == 1
}

fn churn_handles(entity AnyEntity) {
	for _ in 0 .. 100 {
		mut cloned := entity.clone()
		cloned.release()
	}
}

fn test_strong_clones_are_synchronized_across_threads() {
	mut entities := new_entity_map()
	mut entity := entities.insert(entities.reserve[int](), 7)
	counts := entities.ref_counts_drop_handle()
	first := spawn churn_handles(entity.clone().into_any())
	second := spawn churn_handles(entity.clone().into_any())
	first.wait()
	second.wait()
	assert counts.count(entity.entity_id())? == 1
	entity.release()
	assert entities.take_dropped().len() == 1
}

struct HashRecorder {
mut:
	ids []EntityId
}

fn (mut recorder HashRecorder) write_entity_id(id EntityId) { recorder.ids << id }

fn test_invalid_weak_identity_ordering_hash_and_ffi_roundtrip() {
	first := new_invalid_weak_entity[int]()
	second := new_invalid_weak_entity[int]()
	assert first.entity_id() != second.entity_id()
	assert !first.is_upgradable() && first.upgrade() == none
	first.assert_released()
	assert entity_id_from_u64(1).value == (u64(1) << 32) | 1
	assert id_cmp(EntityId{ value: (u64(3) << 32) | 1 }, EntityId{ value: (u64(1) << 32) | 2 }) < 0
	mut state := HashRecorder{}
	first.hash(mut state)
	assert state.ids == [first.entity_id()]
	assert first.clone().equals(&first)
	assert first.partial_cmp(&first)? == 0
}

fn test_leak_snapshot_release_tracking_and_diagnostics() {
	mut detector := new_leak_detector(true, Runtime{})
	old_id := EntityId{ value: 1 }
	new_id := EntityId{ value: 2 }
	old := detector.handle_created(old_id, 'Old')
	snapshot := detector.snapshot()
	new_a := detector.handle_created(new_id, 'New')
	new_b := detector.handle_created(new_id, none)
	message := detector.new_leaks_error(&snapshot)?
	assert message.contains('New entity leaks detected since snapshot')
	assert !message.contains('Old') && message.count('Leaked handle for entity New') == 2
	detector.handle_released(new_id, new_a)
	detector.handle_released(new_id, new_b)
	detector.assert_no_new_leaks(&snapshot)
	detector.handle_released(old_id, old)
	detector.assert_released(old_id)
	detector.check_drop()
	_ = detector.handle_created(new_id, 'Leaked')
	assert detector.take_release_error(new_id)?.contains('Handles for Leaked leaked:')
	assert detector.take_release_error(new_id) == none
}

fn fixture_trace_frame(name string, label string) TraceFrame {
	return TraceFrame{ symbols: [TraceSymbol{ name: name, path: '/repo/src/file.v' }], label: label }
}

fn test_backtrace_stripping_and_short_path_rendering() {
	runtime := Runtime{
		current_dir:    fn () ?string { return '/repo' }
		format_context: fn (full bool) string { return if full { 'full:' } else { 'short:' } }
		format_frame:   fn (frame &TraceFrame, _ bool, paths &[]string) string {
			return '${frame.label}=${(*paths)[0]};'
		}
	}
	trace := Backtrace{
		frames: [fixture_trace_frame('internal', 'hidden'),
			fixture_trace_frame('gpui::app::entity_map::LeakDetector::handle_created', 'allocation'),
			fixture_trace_frame('caller', 'caller'),
			fixture_trace_frame('test::run_test_in_process', 'test'),
			fixture_trace_frame('internal', 'hidden2'),
			fixture_trace_frame('gpui::app::entity_map::LeakDetector::handle_created', 'allocation2'),
			fixture_trace_frame('zed::main', 'main')]
	}
	assert format_backtrace(&trace, false, &runtime) == 'short:caller=src/file.v;main=src/file.v;'
	assert format_backtrace(&trace, true, &runtime) == 'full:caller=/repo/src/file.v;main=/repo/src/file.v;'
}

fn test_leak_allocation_capture_is_resolved_when_reported() {
	runtime := Runtime{
		capture_backtraces: true
		capture:            fn () Backtrace {
			return Backtrace{
				frames: [
					fixture_trace_frame('gpui::app::entity_map::LeakDetector::handle_created', 'skip'),
					fixture_trace_frame('caller', 'allocation'),
				]
			}
		}
		resolve:            fn (trace &Backtrace) Backtrace { return trace.clone() }
		format_frame:       fn (frame &TraceFrame, _ bool, _ &[]string) string {
			return frame.label.clone()
		}
	}
	mut detector := new_leak_detector(true, runtime)
	_ = detector.handle_created(EntityId{ value: 9 }, 'Traced')
	assert detector.take_release_error(EntityId{ value: 9 })?.contains('Leaked handle:\nallocation')
	detector.check_drop()
}

struct BorrowContext {
mut:
	values []Payload
}

fn (mut cx BorrowContext) as_mut[T, 'a](_ &Entity[T]) GpuiBorrow[T, 'a] {
	if mut cx.values[0] is EntityBox[T] {
		return GpuiBorrow[T, 'a]{ native_owner: native.new_entity(12, release_placeholder), value: &cx.values[0].value }
	}
	panic('borrow type mismatch')
}

struct BorrowedRecord {
mut:
	count int
}

fn test_context_mutable_borrow_preserves_native_guard_and_type() {
	mut entities := new_entity_map()
	mut entity := entities.insert(entities.reserve[BorrowedRecord](), BorrowedRecord{ count: 1 })
	mut cx := BorrowContext{ values: [Payload(EntityBox[BorrowedRecord]{ value: BorrowedRecord{ count: 1 } })] }
	mut borrowed := entity.as_mut[BorrowContext](mut cx)
	borrowed.value.count = 2
	assert borrowed.value.count == 2 && borrowed.native_owner.id() == 12
	entity.release()
	_ = entities.take_dropped()
}

fn release_placeholder(_ u64) {}

struct TestContext {
mut:
	entities      EntityMap
	notifications arc.Atomic[u64] @[required]
	has_window    bool = true
}

fn (cx &TestContext) read_entity[T, R](entity &Entity[T], action fn (&T, &App) R) R {
	app := App{ native_owner: native.new_entity(10, release_placeholder) }
	return action(entity.read(&cx.entities), &app)
}

fn (mut cx TestContext) update_entity[T, R](entity &Entity[T], action fn (mut T, mut Context[T]) R) R {
	mut lease := cx.entities.lease(entity)
	count := cx.notifications.clone()
	mut context := Context[T]{
		id:             entity.entity_id()
		notify_handler: fn [count] (_ EntityId) {
			count.add(1)
		}
	}
	result := lease.update[R](mut context, action)
	cx.entities.end_lease(lease)
	return result
}

fn (mut cx TestContext) with_window_entity[T, R](entity &Entity[T], action fn (mut T, mut Window, mut Context[T]) R) !R {
	if !cx.has_window { return error('closed') }
	mut lease := cx.entities.lease(entity)
	count := cx.notifications.clone()
	mut context := Context[T]{
		id:             entity.entity_id()
		notify_handler: fn [count] (_ EntityId) {
			count.add(1)
		}
	}
	mut window := Window{ native_owner: native.new_entity(11, release_placeholder) }
	result := lease.update_in[R](mut window, mut context, action)
	cx.entities.end_lease(lease)
	return result
}

fn (mut cx TestContext) update_window_entity[T, R](entity &Entity[T], action fn (mut T, mut Window, mut Context[T]) R) !R {
	return cx.with_window_entity[T, R](entity, action)
}

fn test_context_read_update_write_and_weak_window_errors() {
	mut cx := TestContext{ entities: new_entity_map(), notifications: arc.new_atomic(u64(0)) }
	mut entity := cx.entities.insert(cx.entities.reserve[int](), 2)
	weak := entity.downgrade()
	assert entity.read_with[TestContext, int](&cx, fn (value &int, _ &App) int { return *value }) == 2
	entity.write(mut cx, 3)
	assert cx.notifications.load() == 1
	assert weak.update[TestContext, int](mut cx, fn (mut value int, mut _ Context[int]) int {
		value++
		return value
	})! == 4
	assert entity.update_in[TestContext, int](mut cx, fn (mut value int, mut _ Window, mut _ Context[int]) int {
		value++
		return value
	})! == 5
	cx.has_window = false
	if _ := weak.update_in[TestContext, int](mut cx, fn (mut value int, mut _ Window, mut _ Context[int]) int {
		return value
	}) {
		assert false
	} else {
		assert err.msg().contains('entity has no current window')
	}
	entity.release()
	if _ := weak.read_with[TestContext, int](&cx, fn (value &int, _ &App) int { return *value }) {
		assert false
	} else {
		assert err.msg() == 'entity released'
	}
	_ = cx.entities.take_dropped()
}
