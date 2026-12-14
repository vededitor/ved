// SPDX-License-Identifier: Apache-2.0
module wgpurenderer

import sync.arc

pub fn new_host(api NativeApi) Host {
	$if !ownership ? {
		$compile_error('wgpurenderer requires V -ownership')
	}
	return Host{ core: arc.new(HostCore{ apis: [api] }) }
}

pub fn (host &Host) clone() Host { return Host{ core: host.core.clone() } }

@[markused]
pub fn (mut host Host) drop() { host.core.drop() }

@[markused]
fn (mut host HostCore) drop() {
	host.api().close()
	unsafe { host.apis.free() }
}

fn (host &HostCore) api() &NativeApi { return &host.apis[0] }

pub fn adopt_resource(host Host, kind ResourceKind, id u64) Resource {
	return Resource{ core: arc.new(ResourceCore{ host: host, kind: kind, id: id }) }
}

pub fn (resource &Resource) clone() Resource { return Resource{ core: resource.core.clone() } }

pub fn (resource &Resource) id() u64 { return resource.core.get().id }

pub fn (resource &Resource) kind() ResourceKind { return resource.core.get().kind }

pub fn (resource &Resource) strong_count() u64 { return resource.core.strong_count() }

pub fn (resource &Resource) host() Host { return resource.core.get().host.clone() }

pub fn (resource &Resource) size() u64 { return resource.core.get().size }

pub fn (resource &Resource) width() u32 { return resource.core.get().width }

pub fn (resource &Resource) height() u32 { return resource.core.get().height }

@[markused]
pub fn (mut resource Resource) drop() { resource.core.drop() }

@[markused]
fn (mut resource ResourceCore) drop() {
	if resource.id != 0 {
		resource.host.core.get().api().release_resource(resource.kind, resource.id)
		resource.id = 0
	}
	// Native destruction happens while all dependencies remain alive.
	unsafe { resource.dependencies.free() }
	resource.host.drop()
}

struct ResourceRequest implements Owned {
mut:
	descriptor   ResourceDescriptor
	dependencies []Resource
}

fn make_resource(device &Resource, descriptor ResourceDescriptor, dependencies []Resource) Resource {
	mut request := ResourceRequest{ descriptor: descriptor, dependencies: dependencies }
	request.dependencies << device.clone()
	return make_owned_resource(device, request)
}

fn make_owned_resource(device &Resource, request ResourceRequest) Resource {
	host := device.host()
	id := host.core.get().api().create_resource(device.id(), &request.descriptor)
	mut kind := ResourceKind.buffer
	mut width := u32(0)
	mut height := u32(0)
	mut size := u64(0)
	mut format := rgba8_unorm
	match request.descriptor {
		BufferDescriptor {
			kind = .buffer
			size = request.descriptor.size
		}
		TextureDescriptor {
			kind = .texture
			width = request.descriptor.width
			height = request.descriptor.height
			format = request.descriptor.format
		}
		TextureViewDescriptor { kind = .texture_view }
		BindGroupLayoutDescriptor { kind = .bind_group_layout }
		BindGroupDescriptor { kind = .bind_group }
		SamplerDescriptor { kind = .sampler }
		ShaderDescriptor { kind = .shader }
		PipelineLayoutDescriptor { kind = .pipeline_layout }
		PipelineDescriptor { kind = .pipeline }
		EncoderDescriptor { kind = .encoder }
	}
	// Keep independent Arc owners in the result. The consumed request releases
	// its own input owners, avoiding a partial move through the generic Arc constructor.
	mut retained := []Resource{cap: request.dependencies.len}
	for index in 0 .. request.dependencies.len { retained << request.dependencies[index].clone() }
	return Resource{
		core: arc.new(ResourceCore{
			host:         host
			id:           id
			kind:         kind
			dependencies: retained
			width:        width
			height:       height
			format:       format
			size:         size
		})
	}
}

fn texture_view(device &Resource, texture &Resource) Resource {
	return make_resource(device, TextureViewDescriptor{ texture: texture.id() }, [texture.clone()])
}

pub fn adopt_context(host &Host, snapshot ContextSnapshot) WgpuContext {
	return WgpuContext{
		instance:                    adopt_resource(host.clone(), .instance, snapshot.instance)
		adapter:                     adopt_resource(host.clone(), .adapter, snapshot.adapter)
		device:                      adopt_resource(host.clone(), .device, snapshot.device)
		queue:                       adopt_resource(host.clone(), .queue, snapshot.queue)
		errors:                      adopt_resource(host.clone(), .errors, snapshot.errors)
		limits:                      snapshot.limits
		adapter_info:                snapshot.adapter_info
		uses_texture_instance_data:  snapshot.uses_texture_instance_data
		dual_source_blending:        snapshot.dual_source_blending
		device_dual_source_blending: snapshot.device_dual_source_blending
		transient_attachments:       snapshot.transient_attachments
		headless_format:             snapshot.headless_format
	}
}

pub fn (context &WgpuContext) ids() ContextIds {
	return ContextIds{
		instance: context.instance.id()
		adapter:  context.adapter.id()
		device:   context.device.id()
		queue:    context.queue.id()
		errors:   context.errors.id()
	}
}

pub fn (context &GpuContext) clone() GpuContext { return GpuContext{ slot: context.slot.clone() } }

pub fn (context &GpuContext) current() ?WgpuContext {
	return gpu_context_current_impl(context)
}

// The pinned compiler omits implicit cleanup in imported method bodies.
// A free function retains the same borrows/moves and emits all ownership drops.
fn gpu_context_current_impl(context &GpuContext) ?WgpuContext {
	host := context.slot.host()
	snapshot := host.core.get().api().context_snapshot(context.slot.id()) or { return none }
	return adopt_context(&host, snapshot)
}

fn new_atlas(context &WgpuContext) Resource {
	host := context.device.host()
	id := host.core.get().api().new_atlas(context.ids())
	return adopt_resource(host, .atlas, id)
}

fn (resource &Resource) log(level string, message string) {
	resource_log_impl(resource, level, message)
}

// The pinned compiler omits implicit cleanup in imported method bodies.
// A free function retains the same borrows/moves and emits all ownership drops.
fn resource_log_impl(resource &Resource, level string, message string) {
	host := resource.host()
	host.core.get().api().log(level, &message)
}

fn new_mapping_ticket(host &Host, id u64, buffer &Resource) arc.Arc[ResourceCore] {
	return arc.new(ResourceCore{ host: host.clone(), id: id, kind: .mapping_ticket, dependencies: [buffer.clone()] })
}
