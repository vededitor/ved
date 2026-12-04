// SPDX-License-Identifier: GPL-3.0-or-later
module predictioncli

import sync
import sync.arc

pub struct Resource implements Owned, Drop {
pub:
	id      u64
	context voidptr
	release fn (voidptr, u64) = missing_release
mut:
	released bool
}

fn missing_release(_ voidptr, _ u64) {
	panic('predictioncli: nonempty resource has no release adapter')
}

@[markused]
fn (mut r Resource) drop() {
	if r.released { return }
	r.released = true
	if r.id != 0 { r.release(r.context, r.id) }
}

struct NativeObject implements Owned, Drop {
	resource Resource
	kind     ObjectKind
}

@[markused]
fn (mut n NativeObject) drop() { n.resource.drop() }

pub struct Object implements IClone, Drop {
mut:
	owner arc.Arc[predictioncli.NativeObject]
}

pub fn new_object(resource Resource, kind ObjectKind) Object {
	return Object{ owner: arc.new(NativeObject{ resource: resource, kind: kind }) }
}

pub fn (o &Object) clone() Object { return Object{ owner: o.owner.clone() } }

pub fn (o &'a Object) resource['a]() &'a Resource { return &o.owner.get().resource }

pub fn (o &Object) kind() ObjectKind { return o.owner.get().kind }

pub fn (o &Object) strong_count() u64 { return o.owner.strong_count() }

@[markused]
fn (mut o Object) drop() { o.owner.drop() }

struct Backend implements Owned, Drop {
	resource  Resource
	api       HostApi
	formats   FormatApi
	constants Constants
}

@[markused]
fn (mut b Backend) drop() {
	b.resource.drop()
	unsafe {
		b.constants.data_dir.free()
		b.constants.cache_db.free()
		b.constants.run_dir.free()
		b.constants.failed_examples_dir.free()
	}
}

pub struct Host implements IClone, Drop {
mut:
	owner arc.Arc[predictioncli.Backend]
}

pub fn new_host(resource Resource, api HostApi, formats FormatApi, constants Constants) Host {
	return Host{ owner: arc.new(Backend{ resource: resource, api: api, formats: formats, constants: constants }) }
}

pub fn (h &Host) clone() Host { return Host{ owner: h.owner.clone() } }

@[markused]
fn (mut h Host) drop() { h.owner.drop() }

pub fn (h &'a Host) formats['a]() &'a FormatApi { return &h.owner.get().formats }

pub fn (h &'a Host) constants['a]() &'a Constants { return &h.owner.get().constants }

struct RequestOwner implements Owned, Drop {
mut:
	value Request
}

@[markused]
fn (mut r RequestOwner) drop() { r.value.drop() }

fn (h &Host) request(request Request) !Reply {
	mut held := RequestOwner{ value: request }
	defer { held.drop() }
	backend := h.owner.get()
	return backend.api.call(&backend.resource, &held.value)
}

fn (h &Host) context_sources(types &[]string) []int {
	b := h.owner.get()
	return b.api.context_sources(&b.resource, types)
}

fn (h &Host) effect(request Request) ! {
	mut response := h.request(request)!
	defer { response.drop() }
}

fn release_objects(mut values []Object) {
	for values.len > 0 {
		mut item := values.pop()
		item.drop()
	}
	unsafe { values.free() }
}

fn release_strings(mut values []string) {
	for values.len > 0 {
		item := values.pop()
		drop_owned(item)
	}
	unsafe { values.free() }
}

@[markused]
fn (mut r Reply) drop() {
	if r.released { return }
	r.released = true
	release_objects(mut r.objects)
	release_strings(mut r.strings)
	for r.examples.len > 0 {
		item := r.examples.pop()
		drop_owned(item)
	}
	for r.lines.len > 0 {
		item := r.lines.pop()
		drop_owned(item)
	}
	for r.stamps.len > 0 {
		item := r.stamps.pop()
		drop_owned(item)
	}
	unsafe {
		r.examples.free()
		r.lines.free()
		r.stamps.free()
		r.numbers.free()
		r.signature.free()
	}
}

fn (r &Reply) text() string {
	if r.strings.len == 0 { return '' }
	return r.strings[0].clone()
}

fn (r &Reply) object() !Object {
	if r.objects.len == 0 {
		return error('predictioncli: native operation returned no required object')
	}
	return r.objects[0].clone()
}

struct RunData implements Owned {
	args    EpArgs
	command Command
	output  []string
}

pub struct RunOwner implements IClone, Drop {
mut:
	owner arc.Arc[predictioncli.RunData]
}

fn new_run(args EpArgs, command Command, output []string) RunOwner {
	return RunOwner{ owner: arc.new(RunData{ args: args, command: command, output: output }) }
}

pub fn (r &RunOwner) clone() RunOwner { return RunOwner{ owner: r.owner.clone() } }

@[markused]
fn (mut r RunOwner) drop() { r.owner.drop() }

fn (r &'a RunOwner) data['a]() &'a RunData { return r.owner.get() }

struct QueueData implements Owned, Drop {
mut:
	mutex    sync.Mutex
	batches  []ExampleBatch
	finished []Example
	released bool
}

@[markused]
fn (mut q QueueData) drop() {
	if q.released { return }
	q.released = true
	for q.batches.len > 0 {
		item := q.batches.pop()
		drop_owned(item)
	}
	for q.finished.len > 0 {
		item := q.finished.pop()
		drop_owned(item)
	}
	unsafe {
		q.batches.free()
		q.finished.free()
	}
	q.mutex.destroy()
}

pub struct QueueOwner implements IClone, Drop {
mut:
	owner arc.Arc[predictioncli.QueueData]
}

fn new_queue(batches []ExampleBatch) QueueOwner {
	owner := arc.new(QueueData{ batches: batches })
	mut data := unsafe { owner.get() }
	data.mutex.init()
	return QueueOwner{ owner: owner }
}

pub fn (q &QueueOwner) clone() QueueOwner { return QueueOwner{ owner: q.owner.clone() } }

@[markused]
fn (mut q QueueOwner) drop() { q.owner.drop() }

fn (q &QueueOwner) next_batch() []ExampleBatch {
	mut data := unsafe { q.owner.get() }
	data.mutex.lock()
	defer { data.mutex.unlock() }
	if data.batches.len == 0 { return []ExampleBatch{} }
	value := data.batches.pop_left()
	return [value]
}

fn (q &QueueOwner) append_finished(examples &[]Example) {
	mut data := unsafe { q.owner.get() }
	data.mutex.lock()
	defer { data.mutex.unlock() }
	for i in 0 .. examples.len { data.finished << examples[i].clone() }
}

fn (q &QueueOwner) take_finished() []Example {
	mut data := unsafe { q.owner.get() }
	data.mutex.lock()
	defer { data.mutex.unlock() }
	mut result := []Example{}
	for data.finished.len > 0 { result << data.finished.pop_left() }
	return result
}

fn (q &QueueOwner) restore_finished(examples []Example) {
	mut data := unsafe { q.owner.get() }
	data.mutex.lock()
	defer { data.mutex.unlock() }
	data.finished = examples
}

fn (q &QueueOwner) snapshot() []Example {
	mut data := unsafe { q.owner.get() }
	data.mutex.lock()
	defer { data.mutex.unlock() }
	return clone_examples(&data.finished)
}

@[markused]
fn (mut r Request) drop() {
	if r.released { return }
	r.released = true
	release_objects(mut r.objects)
	release_strings(mut r.strings)
	for r.examples.len > 0 {
		value := r.examples.pop()
		drop_owned(value)
	}
	for r.stamps.len > 0 {
		value := r.stamps.pop()
		drop_owned(value)
	}
	for r.command.len > 0 {
		value := r.command.pop()
		drop_owned(value)
	}
	unsafe {
		r.text.free()
		r.path.free()
		r.other_path.free()
		r.examples.free()
		r.stamps.free()
		r.signature.free()
		r.other_signature.free()
		r.command.free()
		r.context_filter.sources.free()
	}
}
