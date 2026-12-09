// vtest vflags: -ownership
module gpuifacade

import sync.arc

struct Counter { mut: value int name string }
fn increment(mut counter Counter, mut context GlobalContext[Counter]) int {
	assert !context.has_global()
	counter.value++
	return counter.value
}
fn test_global_leases_restore_ownership_and_default_once() {
	mut context := GlobalContext[Counter]{}
	assert update_default_global[Counter, int, GlobalContext[Counter]](mut context, increment) == 1
	assert context.has_global()
	assert update_default_global[Counter, int, GlobalContext[Counter]](mut context, increment) == 2
	set_global[Counter, GlobalContext[Counter]](mut context, Counter{value: 8, name: 'owned'.to_owned()})
	assert update_global[Counter, int, GlobalContext[Counter]](mut context, increment) == 9
	mut leased := context.lease_global()
	assert leased.name == 'owned'
	leased.value = 20
	context.end_global_lease(leased)
	assert update_global[Counter, int, GlobalContext[Counter]](mut context, increment) == 21
}
fn test_reservation_id_and_owned_gpu_specs() {
	reservation := reserve[int](EntityId{value: 42})
	assert reservation.entity_id().value == 42
	specs := GpuSpecs{device_name: 'llvmpipe'.to_owned(), is_software_emulated: true}
	copy := specs.clone()
	assert specs.device_name == copy.device_name && copy.is_software_emulated
}

struct LeaseSlot implements Drop {
 count arc.Atomic[int]
}
fn (_ &LeaseSlot) entity_id() EntityId { return EntityId{value: 12} }
fn (mut slot LeaseSlot) drop() { slot.count.add(1) }
fn use_reserved_slot(count arc.Atomic[int]) {
 reservation := reserve_slot[int](LeaseSlot{count: count})
 assert reservation.entity_id().value == 12
}
fn test_reservation_drops_its_owned_slot_once() {
 count := arc.new_atomic(0)
 use_reserved_slot(count.clone())
 assert count.load() == 1
}
