// SPDX-License-Identifier: Apache-2.0
module directxrenderer

import sync.arc

pub fn new_renderer(backend Backend, hwnd u64, source &DirectXDevices, disable_composition bool) !DirectXRenderer {
	owner := arc.new(backend)
	if disable_composition { native_log(&owner, .info, 'Direct Composition is disabled.') }
	devices := new_renderer_devices(&owner, source, disable_composition) or { return error('Creating DirectX devices: ' + err.msg()) }
	atlas := native_handle(&owner, NativeCall{ op: .create_atlas, target: devices.device.get().id(), other: devices.device_context.get().id() })!
	resources := new_resources(&owner, &devices, 1, 1, hwnd, disable_composition) or { return error('Creating DirectX resources: ' + err.msg()) }
	globals := new_globals(&owner, devices.device.get()) or { return error('Creating DirectX global elements: ' + err.msg()) }
	pipelines := new_pipelines(&owner, devices.device.get()) or { return error('Creating DirectX render pipelines: ' + err.msg()) }
	mut composition := []DirectComposition{}
	if !disable_composition {
		item := new_composition(&owner, devices.dxgi_device[0].get(), hwnd) or { return error('Creating DirectComposition: ' + err.msg()) }
		item.set_swap_chain(&owner, resources.swap_chain.get()) or { return error('Setting swap chain for DirectComposition: ' + err.msg()) }
		composition << item
	}
	info := get_font_info(&owner)
	return DirectXRenderer{ backend: owner, hwnd: hwnd, atlas: atlas, devices: [devices], resources: [resources], globals: globals, pipelines: pipelines, composition: composition, font_info: info }
}

pub fn (renderer &DirectXRenderer) sprite_atlas() arc.Arc[directxrenderer.NativeHandle] {
	return renderer.atlas.clone()
}

pub fn (renderer &DirectXRenderer) size() Size {
	return Size{ width: int(renderer.width), height: int(renderer.height) }
}

pub fn (renderer &DirectXRenderer) recovering() bool { return renderer.skip_draws }

pub fn (mut renderer DirectXRenderer) mark_drawable() { renderer.skip_draws = false }

fn (renderer &'a DirectXRenderer) devices_ref['a]() !&'a RendererDevices {
	if renderer.devices.len == 0 { return error('devices missing') }
	return &renderer.devices[0]
}

fn (renderer &'a DirectXRenderer) resources_ref['a]() !&'a Resources {
	if renderer.resources.len == 0 { return error('resources missing') }
	return &renderer.resources[0]
}

pub fn (mut renderer DirectXRenderer) handle_device_lost(source &DirectXDevices) ! {
	mut attempt := 0
	for {
		renderer.handle_device_lost_impl(source) or {
			message := 'DirectXRenderer handling device lost: ' + err.msg()
			retry := renderer.backend.get().recovery_decision(&renderer.backend.get().resource, attempt, &message)!
			if !retry { return error(message) }
			attempt++
			continue
		}
		return
	}
}

fn (mut renderer DirectXRenderer) handle_device_lost_impl(source &DirectXDevices) ! {
	disable_composition := renderer.composition.len == 0
	if renderer.backend.get().debug && renderer.devices.len > 0 {
		report_live_objects(&renderer.backend, renderer.devices[0].device.get()) or {
			native_log(&renderer.backend, .error, 'Failed to report live objects after device lost: ' + err.msg())
		}
	}
	for renderer.resources.len > 0 {
		old := renderer.resources.pop()
		drop_owned(old)
	}
	if renderer.devices.len > 0 {
		context := renderer.devices[0].device_context.get()
		_ := native_call(&renderer.backend, NativeCall{ op: .set_render_targets, target: context.id() })!
		_ := native_call(&renderer.backend, NativeCall{ op: .clear_state, target: context.id() })!
		_ := native_call(&renderer.backend, NativeCall{ op: .flush, target: context.id() })!
		if renderer.backend.get().debug {
			report_live_objects(&renderer.backend, renderer.devices[0].device.get()) or {
				native_log(&renderer.backend, .error, 'Failed to report live objects after device lost: ' + err.msg())
			}
		}
	}
	for renderer.composition.len > 0 {
		old := renderer.composition.pop()
		drop_owned(old)
	}
	for renderer.devices.len > 0 {
		old := renderer.devices.pop()
		drop_owned(old)
	}
	mut replacement := build_device_replacement(&renderer.backend, source, renderer.width, renderer.height, renderer.hwnd, disable_composition)!
	defer { drop_owned(replacement) }
	_ := native_call(&renderer.backend, NativeCall{ op: .atlas_device_lost, target: renderer.atlas.get().id(), other: replacement.devices[0].device.get().id(), third: replacement.devices[0].device_context.get().id() })!
	_ := native_call(&renderer.backend, NativeCall{
		op:     .set_render_targets
		target: replacement.devices[0].device_context.get().id()
		ids:    optional_binding_ids(&replacement.resources[0].render_target_view)
		other:  if replacement.resources[0].depth_view.len > 0 {
			replacement.resources[0].depth_view[0].get().id()
		} else {
			0
		}
	})!
	renderer.devices << replacement.devices.pop()
	renderer.resources << replacement.resources.pop()
	renderer.globals = replacement.globals.pop()
	renderer.pipelines = replacement.pipelines.pop()
	for replacement.composition.len > 0 { renderer.composition << replacement.composition.pop() }
	renderer.skip_draws = true
}

fn build_device_replacement(backend &arc.Arc[directxrenderer.Backend], source &DirectXDevices, width u32, height u32, hwnd u64, disable_composition bool) !DeviceReplacement {
	devices := new_renderer_devices(backend, source, disable_composition) or { return error('Recreating DirectX devices: ' + err.msg()) }
	resources := new_resources(backend, &devices, width, height, hwnd, disable_composition) or { return error('Creating DirectX resources: ' + err.msg()) }
	globals := new_globals(backend, devices.device.get()) or { return error('Creating DirectXGlobalElements: ' + err.msg()) }
	pipelines := new_pipelines(backend, devices.device.get()) or { return error('Creating DirectXRenderPipelines: ' + err.msg()) }
	mut composition := []DirectComposition{}
	if !disable_composition {
		item := new_composition(backend, devices.dxgi_device[0].get(), hwnd)!
		item.set_swap_chain(backend, resources.swap_chain.get())!
		composition << item
	}
	return DeviceReplacement{ devices: [devices], resources: [resources], globals: [globals], pipelines: [pipelines], composition: composition }
}

pub fn (mut renderer DirectXRenderer) resize(size Size) ! {
	width := u32(if size.width < 1 { 1 } else { size.width })
	height := u32(if size.height < 1 { 1 } else { size.height })
	if renderer.width == width && renderer.height == height { return }
	renderer.width = width
	renderer.height = height
	if renderer.devices.len == 0 { return error('devices missing') }
	devices := renderer.devices[0].clone()
	defer { drop_owned(devices) }
	_ := native_call(&renderer.backend, NativeCall{ op: .set_render_targets, target: devices.device_context.get().id() })!
	if renderer.resources.len == 0 { return error('resources missing') }
	mut resources := &renderer.resources[0]
	for resources.render_target.len > 0 {
		old := resources.render_target.pop()
		drop_owned(old)
	}
	for resources.render_target_view.len > 0 {
		old := resources.render_target_view.pop()
		drop_owned(old)
	}
	_ := native_call(&renderer.backend, NativeCall{ op: .resize_buffers, target: resources.swap_chain.get().id(), count: u64(buffer_count), texture: TextureDescriptor{ width: width, height: height, format: .bgra8_unorm }, flags: 0 }) or {
		return error('Failed to resize swap chain: ' + err.msg())
	}
	resources.recreate_resources(&renderer.backend, &devices, width, height)!
	_ := native_call(&renderer.backend, NativeCall{
		op:     .set_render_targets
		target: devices.device_context.get().id()
		ids:    optional_binding_ids(&resources.render_target_view)
		other:  if resources.depth_view.len > 0 {
			resources.depth_view[0].get().id()
		} else {
			0
		}
	})!
}

fn utf16_lossy_trim_nul(units &[]u16) string {
	mut first := 0
	mut last := units.len
	for first < last && (*units)[first] == 0 { first++ }
	for last > first && (*units)[last - 1] == 0 { last-- }
	mut codepoints := []rune{}
	mut index := first
	for index < last {
		value := (*units)[index]
		index++
		if value >= 0xd800 && value <= 0xdbff {
			if index < last && (*units)[index] >= 0xdc00 && (*units)[index] <= 0xdfff {
				low := (*units)[index]
				index++
				codepoints << rune(0x10000 + (u32(value) - 0xd800) * 0x400 + u32(low) - 0xdc00)
			} else {
				codepoints << rune(0xfffd)
			}
		} else if value >= 0xdc00 && value <= 0xdfff {
			codepoints << rune(0xfffd)
		} else {
			codepoints << rune(value)
		}
	}
	return codepoints.string()
}

pub fn (renderer &DirectXRenderer) gpu_specs() !GpuSpecs {
	if renderer.devices.len == 0 { return error('devices missing') }
	adapter := renderer.devices[0].adapter.get().id()
	return read_gpu_specs(renderer.backend.clone(), adapter)
}

// This snapshot owns its strings and keeps no borrow of the renderer or adapter.
fn read_gpu_specs(backend arc.Arc[directxrenderer.Backend], adapter u64) !GpuSpecs {
	defer { drop_owned(backend) }
	desc := native_call(&backend, NativeCall{ op: .adapter_description, target: adapter })!
	defer { drop_owned(desc) }
	name := utf16_lossy_trim_nul(&desc.description)
	driver := match desc.vendor_id {
		0x10de { 'NVIDIA Corporation' }
		0x1002 { 'AMD Corporation' }
		0x8086 { 'Intel Corporation' }
		else { 'Unknown Vendor (ID: 0x' + desc.vendor_id.hex().to_upper() + ')' }
	}
	mut version := 'Unknown Driver'.to_owned()
	if reply := native_call(&backend, NativeCall{ op: .adapter_driver_version, target: adapter }) {
		value := i64(reply.integer)
		version = (value >> 48).str() + '.' + ((value >> 32) & 0xffff).str() + '.' + ((value >> 16) & 0xffff).str() + '.' + (value & 0xffff).str()
		drop_owned(reply)
	} else {
		native_log(&backend, .error, 'Failed to get gpu driver info: ' + err.msg())
	}
	return GpuSpecs{ is_software_emulated: (desc.adapter_flags & 2) != 0, device_name: name.clone(), driver_name: driver.clone(), driver_info: version.clone() }
}

pub fn get_font_info(backend &arc.Arc[directxrenderer.Backend]) FontInfo {
	font_cache.mutex.lock()
	defer { font_cache.mutex.unlock() }
	if font_cache.initialized { return font_cache.value }
	factory := native_handle(backend, NativeCall{ op: .dwrite_factory }) or { panic(err.msg()) }
	defer { drop_owned(factory) }
	params := native_handle(backend, NativeCall{ op: .dwrite_rendering_params, target: factory.get().id() }) or { panic(err.msg()) }
	defer { drop_owned(params) }
	reply := native_call(backend, NativeCall{ op: .dwrite_font_parameters, target: params.get().id() }) or { panic(err.msg()) }
	defer { drop_owned(reply) }
	ratios := backend.get().gamma_ratios(&backend.get().resource, reply.gamma) or { panic(err.msg()) }
	font_cache.value = FontInfo{ gamma_ratios: ratios, grayscale_enhanced_contrast: reply.grayscale_contrast, subpixel_enhanced_contrast: reply.subpixel_contrast, is_bgr: reply.pixel_geometry_bgr }
	font_cache.initialized = true
	return font_cache.value
}
