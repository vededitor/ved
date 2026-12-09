module gpuiarena

import sync.arc

#include <unistd.h>
#include <sys/wait.h>
fn C.fork() int
fn C.waitpid(int, &int, int) int
fn C.close(int) int
fn C._exit(int)

__global (
	fixture_allocations = 0
	fixture_deallocations = 0
	fixture_debug = []string{}
	fixture_trace = []string{}
)
fn fixture_allocate(size uint) voidptr { fixture_allocations++; return unsafe { C.malloc(size) } }
fn fixture_deallocate(pointer voidptr, _ uint) { fixture_deallocations++; unsafe { C.free(pointer) } }
fn fixture_log_debug(message &string) { fixture_debug << message.clone() }
fn fixture_log_trace(message &string) { fixture_trace << message.clone() }
fn fixture_arena(size uint) Arena { return new_with_adapters(size, Allocator{allocate: fixture_allocate, deallocate: fixture_deallocate}, Logger{debug: fixture_log_debug, trace: fixture_log_trace}) }
fn identity[T](value T) T { return value }
struct Pair { left u64; right u64 }
fn select_right(mut pair Pair) &u64 { return &pair.right }
struct Resource { name string; owner arc.Arc[int] }
struct Guard implements Drop { counter arc.Atomic[int]; name string }
fn (mut guard Guard) drop() { guard.counter.add(1); guard.counter.drop(); unsafe { guard.name.free() } }

fn test_typed_allocation_alignment_mutation_mapping_and_reuse() {
	mut arena := fixture_arena(256)
	a := arena.alloc[u8, u8](1, identity[u8])
	b := arena.alloc[u16, u16](2, identity[u16])
	c := arena.alloc[u32, u32](3, identity[u32])
	d := arena.alloc[u64, u64](4, identity[u64])
	assert *a.deref() == 1 && *b.deref() == 2 && *c.deref() == 3 && *d.deref() == 4
	assert uint(b.pointer) % uint(__offsetof(AlignmentProbe[u16], value)) == 0
	assert uint(c.pointer) % uint(__offsetof(AlignmentProbe[u32], value)) == 0
	assert uint(d.pointer) % uint(__offsetof(AlignmentProbe[u64], value)) == 0
	pair := arena.alloc[Pair, Pair](Pair{left: 10, right: 20}, identity[Pair])
	mut mapped := pair.map[u64](select_right)
	assert *mapped.deref() == 20
	mut pointer := mapped.deref_mut()
	unsafe { *pointer = 21 }
	assert *mapped.deref() == 21
	arena.clear()
	assert !a.is_valid() && !mapped.is_valid()
	reused := arena.alloc[u8, u8](8, identity[u8])
	assert uint(reused.pointer) == uint(a.pointer)
	assert *reused.deref() == 8
}
fn growth_scope() {
	mut arena := fixture_arena(8)
	arena.alloc[u64, u64](1, identity[u64])
	arena.alloc[u64, u64](2, identity[u64])
	assert arena.capacity() == 16
	arena.alloc[u32, u32](3, identity[u32])
	arena.alloc[u32, u32](4, identity[u32])
	assert arena.capacity() == 24
	arena.clear()
	arena.alloc[u64, u64](5, identity[u64])
	arena.alloc[u64, u64](6, identity[u64])
	assert arena.capacity() == 24
}
fn test_growth_reuses_chunks_and_releases_every_native_allocation() {
	before_allocations := fixture_allocations
	before_deallocations := fixture_deallocations
	growth_scope()
	assert fixture_allocations - before_allocations == 3
	assert fixture_deallocations - before_deallocations == 3
	assert fixture_trace.len >= 2
}
fn resource_scope() arc.Weak[int] {
	owner := arc.new(9)
	weak := owner.downgrade()
	mut arena := fixture_arena(1024)
	resource := arena.alloc[Resource, Resource](Resource{name: 'payload'.to_owned(), owner: owner}, identity[Resource])
	assert resource.deref().name == 'payload'
	arena.clear()
	assert !resource.is_valid()
	assert weak.upgrade() == none
	return weak
}
fn test_clear_runs_generic_destructors_and_defers_nested_draws() {
	weak := resource_scope()
	assert weak.upgrade() == none
	counter := arc.new_atomic(0)
	mut arena := fixture_arena(1024)
	arena.begin_scope()
	outer := arena.alloc[u64, u64](42, identity[u64])
	arena.alloc[Guard, Guard](Guard{counter: counter.clone(), name: 'outer'.to_owned()}, identity[Guard])
	arena.begin_scope()
	inner := arena.alloc[u64, u64](7, identity[u64])
	arena.alloc[Guard, Guard](Guard{counter: counter.clone(), name: 'inner'.to_owned()}, identity[Guard])
	arena.end_scope()
	arena.clear()
	assert *outer.deref() == 42 && *inner.deref() == 7
	assert counter.load() == 0
	assert fixture_debug.last() == 'deferring arena clear; 1 enclosing scope(s) still active'
	arena.end_scope()
	arena.clear()
	assert counter.load() == 2
	assert !outer.is_valid() && !inner.is_valid()
}
fn stale_box() ArenaBox[u64] {
	mut arena := fixture_arena(32)
	return arena.alloc[u64, u64](8, identity[u64])
}
fn test_arena_drop_invalidates_outstanding_boxes() {
	box := stale_box()
	assert !box.is_valid()
}
fn test_checked_integer_bounds_precede_pointer_creation() {
	mut chunk := new_chunk(8, Allocator{})
	initial := chunk.offset
	assert chunk.allocate(layout(~uint(0), 1)) == none
	assert chunk.offset == initial
	chunk.offset = ~uint(0) - 3
	chunk.end = ~uint(0)
	assert chunk.allocate(layout(0, 8)) == none
	assert chunk.offset == ~uint(0) - 3
	assert checked_add(~uint(0), 1) == none
}
fn panic_after_clear() {
	mut arena := new(16)
	value := arena.alloc[u64, u64](1, identity[u64])
	arena.clear()
	_ = value.deref()
}
fn panic_unbalanced_scope() { mut arena := new(16); arena.end_scope() }
fn panic_zero_size() { _ := new(0) }
fn panic_too_small() { mut arena := new(1); arena.alloc[u64, u64](1, identity[u64]) }
fn expect_panic(callback fn ()) {
	pid := C.fork()
	assert pid >= 0
	if pid == 0 {
		C.close(1); C.close(2)
		callback()
		C._exit(0)
	}
	mut status := 0
	assert C.waitpid(pid, &status, 0) == pid
	assert status != 0
}
fn test_invalid_dereference_and_layout_scope_guards_panic() {
	expect_panic(panic_after_clear)
	expect_panic(panic_unbalanced_scope)
	expect_panic(panic_zero_size)
	expect_panic(panic_too_small)
}
