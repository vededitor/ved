// SPDX-License-Identifier: GPL-3.0-or-later
module editorgit

import sync.arc

pub fn new_native(id u64, release fn (u64)) Native {
	$if !ownership ? {
		$compile_error('editorgit requires V -ownership')
	}
	shared state := NativeParents{}
	return Native{ id: id, valid: true, core: [arc.new(NativeCore{ id: id, release: release, state: state })] }
}

pub fn clone_native(value &Native) Native {
	if !value.valid || value.core.len == 0 { return Native{} }
	return Native{ id: value.id, valid: true, core: [value.core[0].clone()] }
}

pub fn (value &Native) clone() Native { return clone_native(value) }

@[markused]
pub fn (mut value Native) drop() {
	for i in 0 .. value.core.len { value.core[i].drop() }
	value.core.clear()
}

@[markused]
fn (mut value NativeCore) drop() { release_native(mut value) }

fn release_native(mut value NativeCore) {
	value.release(value.id)
	mut retained := Natives{}
	lock value.state {
		retained.values = value.state.keepers.clone()
		value.state.keepers.clear()
	}
}

pub fn native_strong_count(value &Native) u64 {
	if !value.valid || value.core.len == 0 { return 0 }
	return value.core[0].strong_count()
}

pub fn native_with_parent(id u64, release fn (u64), parent &Native) Native {
	value := new_native(id, release)
	retain_parent(&value, parent)
	return clone_native(&value)
}

fn retain_parent(value &Native, parent &Native) {
	if !value.valid || !parent.valid || arc.ptr_eq(&value.core[0], &parent.core[0]) { return }
	core := value.core[0].get()
	lock core.state {
		mut present := false
		for keeper in core.state.keepers {
			if arc.ptr_eq(&keeper.core[0], &parent.core[0]) { present = true }
		}
		if !present { core.state.keepers << clone_native(parent) }
	}
}

pub fn downgrade_native(value &Native) WeakNative {
	if !value.valid { return WeakNative{} }
	return WeakNative{ id: value.id, valid: true, core: [value.core[0].downgrade()] }
}

pub fn (value &WeakNative) clone() WeakNative {
	if !value.valid { return WeakNative{} }
	return WeakNative{ id: value.id, valid: true, core: [value.core[0].clone()] }
}

@[markused]
pub fn (mut value WeakNative) drop() {
	for i in 0 .. value.core.len { value.core[i].drop() }
	value.core.clear()
}

pub fn upgrade_native(value &WeakNative) Natives {
	if value.valid {
		if core := value.core[0].upgrade() {
			return Natives{ values: [Native{ id: value.id, valid: true, core: [core] }] }
		}
	}
	return Natives{}
}

pub fn new_editor(init EditorInit) EditorHandle {
	retain_parent(&init.entity, &init.host.owner)
	retain_parent(&init.buffer, &init.host.owner)
	retain_parent(&init.focus, &init.host.owner)
	for value in init.project { retain_parent(&value, &init.host.owner) }
	for value in init.workspace { retain_parent(&value, &init.host.owner) }
	shared storage := EditorStorage{
		values: [Editor{
			host:               init.host.clone()
			entity:             clone_native(&init.entity)
			buffer:             clone_native(&init.buffer)
			focus:              clone_native(&init.focus)
			project:            init.project.clone()
			workspace:          init.workspace.clone()
			read_only:          init.read_only
			show_review_button: init.show_review_button
		}]
	}
	handle := EditorHandle{ core: [arc.new(EditorCore{ state: storage })] }
	core := handle.core[0].get()
	lock core.state {
		core.state.values[0].identity << downgrade_editor(&handle)
	}
	return clone_editor(&handle)
}

pub fn clone_editor(value &EditorHandle) EditorHandle {
	return EditorHandle{ core: [value.core[0].clone()] }
}

pub fn (value &EditorHandle) clone() EditorHandle { return clone_editor(value) }

@[markused]
pub fn (mut value EditorHandle) drop() {
	for i in 0 .. value.core.len { value.core[i].drop() }
	value.core.clear()
}

@[markused]
fn (mut value EditorCore) drop() { release_editor(mut value) }

fn release_editor(mut value EditorCore) {
	lock value.state {
		value.state.values.clear()
	}
}

pub fn downgrade_editor(value &EditorHandle) WeakEditor {
	return WeakEditor{ core: [value.core[0].downgrade()] }
}

pub fn (value &WeakEditor) clone() WeakEditor { return WeakEditor{ core: [value.core[0].clone()] } }

@[markused]
pub fn (mut value WeakEditor) drop() {
	for i in 0 .. value.core.len { value.core[i].drop() }
	value.core.clear()
}

pub fn upgrade_editor(value &WeakEditor) Editors {
	if core := value.core[0].upgrade() { return Editors{ values: [EditorHandle{ core: [core] }] } }
	return Editors{}
}

pub fn editor_strong_count(value &EditorHandle) u64 { return value.core[0].strong_count() }

pub fn update_editor(value &EditorHandle, callback fn (mut Editor)) {
	core := value.core[0].get()
	lock core.state {
		callback(mut core.state.values[0])
	}
}

fn editor_owner(editor &Editor) EditorHandle {
	assert editor.identity.len == 1
	owners := upgrade_editor(&editor.identity[0])
	assert owners.values.len == 1
	return clone_editor(&owners.values[0])
}

fn weak_editor(editor &Editor) WeakEditor {
	assert editor.identity.len == 1
	return editor.identity[0].clone()
}

fn retain_reply(reply &Reply, host &Host) {
	for value in reply.natives { retain_parent(&value, &host.owner) }
	for value in reply.buffers { retain_parent(&value.owner, &host.owner) }
	for value in reply.blames { retain_parent(&value.owner, &host.owner) }
	for value in reply.details { retain_parent(&value.owner, &host.owner) }
	for value in reply.spans { retain_parent(&value.buffer, &host.owner) }
	for value in reply.snapshots {
		retain_parent(&value.owner, &host.owner)
		retain_parent(&value.buffer, &host.owner)
		retain_parent(&value.display, &host.owner)
		for buffer in value.buffers { retain_parent(&buffer.owner, &host.owner) }
	}
}

fn query(host &Host, request Query) Reply {
	result := host.query(host.owner.id, &request) or { panic(err) }
	retain_reply(&result, host)
	return result.clone()
}

fn command(host &Host, request Command) { host.command(host.owner.id, &request) or { panic(err) } }

fn create(host &Host, request CreateRequest) Reply {
	result := host.create(host.owner.id, &request) or { panic(err) }
	retain_reply(&result, host)
	return result.clone()
}

fn subscribe(host &Host, callback Callback) Native {
	result := host.subscribe(host.owner.id, callback) or { panic(err) }
	retain_parent(&result, &host.owner)
	return clone_native(&result)
}

fn spawn_task(host &Host, task Task) Native {
	result := host.spawn(host.owner.id, task) or { panic(err) }
	retain_parent(&result, &host.owner)
	return clone_native(&result)
}

fn receiver_poll(host &Host, receiver &Native) PollReply {
	result := host.poll(host.owner.id, receiver) or { return PollReply{ kind: .failed, message: err.msg() } }
	for value in result.natives { retain_parent(&value, &host.owner) }
	return result.clone()
}

pub fn materialize(host &Host, node Node) Native {
	result := host.render(host.owner.id, node) or { panic(err) }
	retain_parent(&result, &host.owner)
	return clone_native(&result)
}

@[markused]
pub fn (mut callback Callback) drop() { release_callback(mut callback) }

fn release_callback(mut callback Callback) {
	callback.natives.clear()
	callback.key.clear()
	callback.weak_editor.clear()
	callback.strong_editor.clear()
	callback.host.owner.drop()
}

@[markused]
pub fn (mut task Task) drop() { release_task(mut task) }

fn release_task(mut task Task) {
	task.receivers.clear()
	task.results.clear()
	task.joined.clear()
	task.captures.clear()
	task.blames.clear()
	task.ranges.clear()
	task.weak_editor.clear()
	task.strong_editor.clear()
	task.message = ''
	task.host.owner.drop()
}

fn missing_query(_ u64, _ &Query) !Reply {
	return error('editorgit snapshot/sibling query adapter is required')
}

fn missing_command(_ u64, _ &Command) ! {
	return error('editorgit native command adapter is required')
}

fn missing_create(_ u64, _ &CreateRequest) !Reply {
	return error('editorgit native factory adapter is required')
}

fn missing_subscribe(_ u64, _ Callback) !Native {
	return error('editorgit owning subscription adapter is required')
}

fn missing_spawn(_ u64, _ Task) !Native {
	return error('editorgit owning task executor adapter is required')
}

fn missing_poll(_ u64, _ &Native) !PollReply {
	return error('editorgit native receiver adapter is required')
}

fn missing_render(_ u64, _ Node) !Native {
	return error('editorgit native UI materializer adapter is required')
}

fn missing_release(_ u64) { panic('editorgit native release adapter is required') }
