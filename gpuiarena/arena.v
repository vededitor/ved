module gpuiarena

import sync.arc

#include <stdlib.h>
fn C.malloc(uint) voidptr
fn C.free(voidptr)

pub struct Layout {
pub:
	size uint
	alignment uint
}
pub fn layout(size uint, alignment uint) Layout {
	assert alignment > 0 && alignment & (alignment - 1) == 0
	return Layout{size: size, alignment: alignment}
}
pub struct Allocator {
pub:
	allocate fn (uint) voidptr = native_allocate
	deallocate fn (voidptr, uint) = native_deallocate
}
fn native_allocate(size uint) voidptr { return unsafe { C.malloc(size) } }
fn native_deallocate(pointer voidptr, _ uint) { unsafe { C.free(pointer) } }
pub struct Logger {
pub:
	debug fn (&string) = discard_log
	trace fn (&string) = discard_log
}
fn discard_log(_ &string) {}

struct ArenaElement implements Drop {
	value voidptr
	@[required]
	destroy fn (voidptr)
}
fn (mut element ArenaElement) drop() { element.destroy(element.value) }
struct Chunk implements Drop {
mut:
	start voidptr
	end uint
	offset uint
	size uint
	allocator Allocator
}
fn (mut chunk Chunk) drop() {
	if !isnil(chunk.start) {
		// SAFETY: This succeeded during allocation.
		chunk.allocator.deallocate(chunk.start, chunk.size)
		chunk.start = unsafe { nil }
	}
}
fn new_chunk(chunk_size uint, allocator Allocator) Chunk {
	// this only fails if chunk_size is unreasonably huge
	assert chunk_size > 0 && chunk_size <= (~uint(0) >> 1)
	start := allocator.allocate(chunk_size)
	if isnil(start) { panic('failed to allocate arena chunk of ${chunk_size} bytes') }
	base := uint(start)
	end := checked_add(base, chunk_size) or { panic('arena chunk address overflow') }
	return Chunk{start: start, end: end, offset: base, size: chunk_size, allocator: allocator}
}
fn checked_add(left uint, right uint) ?uint {
	if right > ~uint(0) - left { return none }
	return left + right
}
fn (mut chunk Chunk) allocate(request Layout) ?voidptr {
	assert request.alignment > 0 && request.alignment & (request.alignment - 1) == 0
	base := chunk.offset
	padding := (request.alignment - base % request.alignment) % request.alignment
	aligned := checked_add(base, padding) or { return none }
	next := checked_add(aligned, request.size) or { return none }
	if next > chunk.end { return none }
	chunk.offset = next
	return unsafe { voidptr(aligned) }
}
fn (mut chunk Chunk) reset() { chunk.offset = uint(chunk.start) }

pub struct Arena implements Drop {
mut:
	chunks []Chunk
	elements []ArenaElement
	valid []arc.Atomic[bool]
	current_chunk_index int
	chunk_size uint
	scope_depth uint
	allocator Allocator
	logger Logger
}
pub fn new(chunk_size uint) Arena { return new_with_adapters(chunk_size, Allocator{}, Logger{}) }
pub fn new_with_adapters(chunk_size uint, allocator Allocator, logger Logger) Arena {
	assert chunk_size > 0
	return Arena{chunks: [new_chunk(chunk_size, allocator)], valid: [arc.new_atomic(true)], chunk_size: chunk_size, allocator: allocator, logger: logger}
}
pub fn (arena &Arena) capacity() uint { return uint(arena.chunks.len) * arena.chunk_size }
pub fn (mut arena Arena) begin_scope() { arena.scope_depth++ }
pub fn (mut arena Arena) end_scope() {
	assert arena.scope_depth > 0, 'Arena::end_scope called without a matching begin_scope'
	arena.scope_depth--
}
pub fn (mut arena Arena) clear() {
	if arena.scope_depth == 0 { arena.force_clear() }
	else {
		message := 'deferring arena clear; ${arena.scope_depth} enclosing scope(s) still active'
		arena.logger.debug(&message)
	}
}
fn (mut arena Arena) force_clear() {
	arena.valid[0].store(false)
	arena.valid.clear()
	arena.valid << arc.new_atomic(true)
	arena.elements.clear()
	for index in 0 .. arena.current_chunk_index + 1 { arena.chunks[index].reset() }
	arena.current_chunk_index = 0
}
fn (mut arena Arena) drop() {
	arena.force_clear()
	unsafe { arena.elements.free(); arena.chunks.free(); arena.valid.free() }
}
struct AlignmentProbe[T] { prefix u8; value T }

// A consumed explicit context is the V representation of an FnOnce capture.
// Allocation is completed before the factory is invoked, exactly as in Rust.
pub fn (mut arena Arena) alloc[T, C](context C, factory fn (C) T) ArenaBox[T] {
	return allocate_value[T, C](mut arena, context, factory)
}
fn allocate_value[T, C](mut arena Arena, context C, factory fn (C) T) ArenaBox[T] {
	request := layout(uint(sizeof(T)), uint(__offsetof(AlignmentProbe[T], value)))
	pointer := arena.chunks[arena.current_chunk_index].allocate(request) or { arena.allocate_next_chunk(request) }
	inner_writer[T, C](pointer, context, factory)
	arena.elements << ArenaElement{value: pointer, destroy: drop_value[T]}
	return ArenaBox[T]{pointer: pointer, valid: [arena.valid[0].clone()]}
}
fn inner_writer[T, C](pointer voidptr, context C, factory fn (C) T) {
	write_value[T](pointer, factory(context))
}
// This is the narrow equivalent of ptr::write: storage receives the owned bits,
// and this frame must not also destroy them. Call-site move checking stays on.
@[manualfree]
fn write_value[T](pointer voidptr, value T) {
	unsafe { C.memcpy(pointer, &value, sizeof(T)) }
}
// drop_owned is the ownership compiler's in-place destructor intrinsic. Using
// the raw addressed T directly avoids copying or cloning the arena's payload.
@[manualfree]
fn drop_value[T](pointer voidptr) {
	unsafe { drop_owned(*(&T(pointer))) }
}
fn (mut arena Arena) allocate_next_chunk(request Layout) voidptr {
	arena.current_chunk_index++
	if arena.current_chunk_index >= arena.chunks.len {
		arena.chunks << new_chunk(arena.chunk_size, arena.allocator)
		assert arena.current_chunk_index == arena.chunks.len - 1
		message := 'increased element arena capacity to ${arena.capacity() / 1024}kb'
		arena.logger.trace(&message)
	}
	return arena.chunks[arena.current_chunk_index].allocate(request) or {
		panic('Arena chunk_size of ${arena.chunk_size} is too small to allocate ${request.size} bytes')
	}
}

pub struct ArenaBox[T] implements Drop {
	pointer voidptr
mut:
	valid []arc.Atomic[bool]
}
fn (mut boxed ArenaBox[T]) drop() { unsafe { boxed.valid.free() } }
pub fn (boxed ArenaBox[T]) map[U](project fn (mut T) &U) ArenaBox[U] {
	return map_box[T, U](boxed, project)
}
fn map_box[T, U](boxed ArenaBox[T], project fn (mut T) &U) ArenaBox[U] {
	mut owned := boxed
	owned.validate()
	mut value := unsafe { &T(owned.pointer) }
	projected := project(mut value)
	return ArenaBox[U]{pointer: voidptr(projected), valid: [owned.valid.pop()]}
}
pub fn (boxed &ArenaBox[T]) is_valid() bool { return boxed.valid.len == 1 && boxed.valid[0].load() }
pub fn (boxed &ArenaBox[T]) validate() {
	assert boxed.is_valid(), 'attempted to dereference an ArenaRef after its Arena was cleared'
}
pub fn (boxed &'a ArenaBox[T]) deref['a]() &'a T {
	boxed.validate()
	return unsafe { &T(boxed.pointer) }
}
pub fn (mut boxed ArenaBox[T]) deref_mut() &T {
	boxed.validate()
	return unsafe { &T(boxed.pointer) }
}
