// SPDX-License-Identifier: Apache-2.0
module directxrenderer

import sync.arc

fn native_call(backend &arc.Arc[directxrenderer.Backend], call NativeCall) !NativeReply {
	return backend.get().call(&backend.get().resource, &call)
}

fn native_handle(backend &arc.Arc[directxrenderer.Backend], call NativeCall) !arc.Arc[directxrenderer.NativeHandle] {
	reply := native_call(backend, call)!
	defer { drop_owned(reply) }
	return reply.handle() or { return error('directxrenderer native operation returned no retained object') }
}

fn retained_handles(values &[]arc.Arc[directxrenderer.NativeHandle]) []arc.Arc[directxrenderer.NativeHandle] {
	mut result := []arc.Arc[directxrenderer.NativeHandle]{cap: values.len}
	for index in 0 .. values.len { result << (*values)[index].clone() }
	return result
}

fn native_optional(backend &arc.Arc[directxrenderer.Backend], call NativeCall) ![]arc.Arc[directxrenderer.NativeHandle] {
	reply := native_call(backend, call)!
	defer { drop_owned(reply) }
	if reply.handles.len > 1 {
		return error('directxrenderer optional native result contains multiple objects')
	}
	return retained_handles(&reply.handles)
}

fn ids(handles &[]arc.Arc[directxrenderer.NativeHandle]) []u64 {
	mut result := []u64{cap: handles.len}
	for index in 0 .. handles.len { result << (*handles)[index].get().id() }
	return result
}

fn required_id(handles &[]arc.Arc[directxrenderer.NativeHandle], label string) !u64 {
	if handles.len == 0 { return error(label + ' missing') }
	return (*handles)[0].get().id()
}

fn native_log(backend &arc.Arc[directxrenderer.Backend], level LogLevel, text string) {
	backend.get().log(&backend.get().resource, level, &text)
}

fn new_annotation['a](backend &'a arc.Arc[directxrenderer.Backend], handle &'a NativeHandle, label &string) !Annotation['a] {
	_ := native_call(backend, NativeCall{ op: .begin_event, target: handle.id(), text: label.clone() })!
	return unsafe { Annotation{ backend: backend, handle: handle } }
}

@[markused]
fn (mut annotation Annotation) drop() {
	if annotation.ended { return }
	annotation.ended = true
	_ := native_call(annotation.backend, NativeCall{ op: .end_event, target: annotation.handle.id() }) or {
		native_log(annotation.backend, .error, err.msg())
		return
	}
}

fn report_live_objects(backend &arc.Arc[directxrenderer.Backend], device &NativeHandle) ! {
	debug_device := native_handle(backend, NativeCall{ op: .cast_debug_device, target: device.id() })!
	defer { drop_owned(debug_device) }
	_ := native_call(backend, NativeCall{ op: .report_live_objects, target: debug_device.get().id(), boolean: true })!
}

fn release_devices(mut values []RendererDevices) { drop_owned(values) }

fn release_resources(mut values []Resources) { drop_owned(values) }

fn release_composition(mut values []DirectComposition) { drop_owned(values) }

fn release_globals(mut value GlobalElements) { drop_owned(value) }

fn release_pipelines(mut value RenderPipelines) { drop_owned(value) }

fn release_global_slots(mut values []GlobalElements) { drop_owned(values) }

fn release_pipeline_slots(mut values []RenderPipelines) { drop_owned(values) }

@[markused]
fn (mut replacement DeviceReplacement) drop() {
	if replacement.released { return }
	replacement.released = true
	mut resources := unsafe { &replacement.resources }
	release_resources(mut resources)
	mut composition := unsafe { &replacement.composition }
	release_composition(mut composition)
	mut globals := unsafe { &replacement.globals }
	release_global_slots(mut globals)
	mut pipelines := unsafe { &replacement.pipelines }
	release_pipeline_slots(mut pipelines)
	mut devices := unsafe { &replacement.devices }
	release_devices(mut devices)
}

@[markused]
fn (mut renderer DirectXRenderer) drop() {
	if renderer.released { return }
	renderer.released = true
	if renderer.backend.get().debug && renderer.devices.len > 0 {
		report_live_objects(&renderer.backend, renderer.devices[0].device.get()) or {}
	}
	// A custom V destructor must destroy its original fields, not clones of
	// borrowed projections. Mutable helpers keep these exact payloads in place.
	mut resources := unsafe { &renderer.resources }
	release_resources(mut resources)
	mut composition := unsafe { &renderer.composition }
	release_composition(mut composition)
	mut globals := unsafe { &renderer.globals }
	release_globals(mut globals)
	mut pipelines := unsafe { &renderer.pipelines }
	release_pipelines(mut pipelines)
	mut devices := unsafe { &renderer.devices }
	release_devices(mut devices)
	renderer.atlas.drop()
	renderer.backend.drop()
}
