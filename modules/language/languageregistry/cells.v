// SPDX-License-Identifier: GPL-3.0-or-later
module languageregistry

import sync
import sync.arc

@[heap]
struct CellData[T] implements Drop { mut: value T; mutex &sync.RwMutex }
@[markused]
fn (mut data CellData[T]) drop() {
	drop_owned(data.value)
	data.mutex.destroy()
	unsafe { free(data.mutex) }
}
struct Cell[T] implements IClone, Drop { owner arc.Arc[CellData[T]] @[required] }
fn cell[T](value T) Cell[T] { return Cell[T]{owner:arc.new(CellData[T]{value:value,mutex:sync.new_rwmutex()})} }
fn (value &Cell[T]) clone() Cell[T] { return Cell[T]{owner:value.owner.clone()} }
@[markused]
fn (mut value Cell[T]) drop() { value.owner.drop() }
struct Guard[T] implements Drop { owner arc.Arc[CellData[T]] @[required]; write bool; mut: released bool }
fn (value &Cell[T]) read() Guard[T] {
	mut data := unsafe { value.owner.get() }
	data.mutex.rlock()
	return Guard[T]{owner:value.owner.clone()}
}
fn (value &Cell[T]) try_read() ?Guard[T] {
	mut data := unsafe { value.owner.get() }
	if !data.mutex.try_rlock() { return none }
	return Guard[T]{owner:value.owner.clone()}
}
fn (value &Cell[T]) write() Guard[T] {
	mut data := unsafe { value.owner.get() }
	data.mutex.lock()
	return Guard[T]{owner:value.owner.clone(),write:true}
}
fn (guard &'a Guard[T]) value['a]() &'a T { return &guard.owner.get().value }
@[markused]
fn (mut guard Guard[T]) drop() {
	if guard.released { return }
	guard.released = true
	mut data := unsafe { guard.owner.get() }
	if guard.write { data.mutex.unlock() } else { data.mutex.runlock() }
	guard.owner.drop()
}

pub interface NativeResource { mut: drop() }
pub struct Resource implements Drop { pub: id u64; mut: native []NativeResource }
pub fn resource(id u64, native NativeResource) arc.Arc[Resource] { return arc.new(Resource{id:id,native:[native]}) }
@[markused]
fn (mut value Resource) drop() { for value.native.len>0 { drop_owned(value.native.pop()) }; unsafe { value.native.free() } }
pub struct Text { pub: value string }
pub fn shared_text(value string) arc.Arc[Text] { return arc.new(Text{value:value}) }
pub struct NativePath implements IClone { pub: bytes []u8; windows bool }
pub struct Failure { pub: message string; causes []arc.Arc[Failure]; native []arc.Arc[Resource] }
pub fn failure(message string) arc.Arc[Failure] { return arc.new(Failure{message:message}) }
fn wrap_failure(message string, cause &arc.Arc[Failure]) arc.Arc[Failure] { return arc.new(Failure{message:message,causes:[cause.clone()]}) }
fn resource_at(values &'a []arc.Arc[Resource]) &'a arc.Arc[Resource] { return unsafe { &values[0] } }
fn text_at(values &'a []arc.Arc[Text]) &'a arc.Arc[Text] { return unsafe { &values[0] } }
fn failure_at(values &'a []arc.Arc[Failure]) &'a arc.Arc[Failure] { return unsafe { &values[0] } }
fn language_at(values &'a []arc.Arc[Language]) &'a arc.Arc[Language] { return unsafe { &values[0] } }
