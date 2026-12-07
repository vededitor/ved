module gpuiutil

import math

pub struct Counter[T] {
pub mut:
 value T
}
pub fn post_inc[T](mut cell Counter[T]) T {
 previous := cell.value
 cell.value += T(1)
 return previous
}
pub fn is_utf8_char_boundary(value u8) bool { return i8(value) >= -0x40 }
pub fn canonical_float_bits(value f32) u32 { return if value == 0 { u32(0) } else { math.f32_bits(value) } }

pub struct Command implements Owned, Drop {
 creation_flags u32
mut:
 program_name string
 released bool
}
pub fn new_std_command(program string, windows bool) Command {
 return Command{program_name:program,creation_flags:if windows { u32(0x08000000) } else { u32(0) }}
}
pub fn (command &'a Command) program['a]() &'a string { return &command.program_name }
pub fn (command &Command) flags() u32 { return command.creation_flags }
pub fn (mut command Command) drop() {
 if command.released { return }
 command.released = true
 unsafe { command.program_name.free() }
}

pub fn some_or_debug_panic[T](value ?T, debug_assertions bool) ?T {
 if value == none && debug_assertions { panic('Unexpected None') }
 return value
}

pub struct Deferred[F] implements Owned, Drop {
mut:
 action []F
 armed bool = true
 released bool
}
pub fn defer_call[F](action F) Deferred[F] { return Deferred[F]{action:[action]} }
pub fn (guard Deferred[F]) abort() {
 mut owned := guard
 owned.armed = false
 owned.drop()
}
pub fn (mut guard Deferred[F]) drop() {
 if guard.released { return }
 guard.released = true
 if guard.action.len > 0 {
  mut action := guard.action.pop()
  if guard.armed { action.run() }
  drop_owned(action)
 }
 unsafe { guard.action.free() }
}

pub struct TypeIdHashBuilder {}
pub struct TypeIdHasher {
mut:
 value u64
}
pub fn (_ &TypeIdHashBuilder) build_hasher() TypeIdHasher { return TypeIdHasher{} }
pub fn (mut hasher TypeIdHasher) write(bytes &[]u8, debug_assertions bool, caller Location, mut logger Logger) {
 if bytes.len < 8 {
  message := 'expected a 64-bit value, did you use this hasher with something other than a TypeId?'
  debug_panic(&message,debug_assertions,caller,mut logger)
  return
 }
 mut value := u64(0)
 $if little_endian { for index in 0 .. 8 { value |= u64((*bytes)[index]) << (8*index) } }
 $else { for index in 0 .. 8 { value = (value << 8) | u64((*bytes)[index]) } }
 hasher.value = value
}
pub fn (hasher &TypeIdHasher) finish() u64 { return hasher.value }

pub fn truncate_to_bottom_n_sorted_by[T](mut items []T, limit int, compare fn (&T, &T) int) {
 assert limit >= 0
 if limit == 0 { items.clear() }
 if items.len <= limit { stable_sort(mut items,compare); return }
 select_nth(mut items,limit,compare)
 items.trim(limit)
 stable_sort(mut items,compare)
}
fn stable_sort[T](mut items []T, compare fn (&T, &T) int) {
 // Stable insertion sorting preserves the source's sort_by ordering of equal keys.
 for index in 1 .. items.len {
  mut position := index
  for position > 0 && compare(&items[position],&items[position-1]) < 0 {
   items[position],items[position-1] = items[position-1],items[position]
   position--
  }
 }
}
fn select_nth[T](mut items []T, nth int, compare fn (&T, &T) int) {
 mut low := 0
 mut high := items.len-1
 for low < high {
  middle := low + (high-low)/2
  if compare(&items[middle],&items[low]) < 0 { items[middle],items[low] = items[low],items[middle] }
  if compare(&items[high],&items[low]) < 0 { items[high],items[low] = items[low],items[high] }
  if compare(&items[high],&items[middle]) < 0 { items[high],items[middle] = items[middle],items[high] }
  items[middle],items[high] = items[high],items[middle]
  mut pivot := low
  for cursor in low .. high {
   if compare(&items[cursor],&items[high]) < 0 {
    if cursor != pivot { items[cursor],items[pivot] = items[pivot],items[cursor] }
    pivot++
   }
  }
  if pivot != high { items[pivot],items[high] = items[high],items[pivot] }
  if pivot == nth { return }
  if pivot < nth { low = pivot+1 } else { high = pivot-1 }
 }
}
