// SPDX-License-Identifier: Apache-2.0
module wgpucontext

fn log(mut backend Backend, level LogLevel, message string) { backend.log(level, &message) }

fn unicode_space(value rune) bool {
	return (value >= 0x9 && value <= 0xd) || value == 0x20 || value == 0x85 || value == 0xa0 || value == 0x1680 || (value >= 0x2000 && value <= 0x200a) || value == 0x2028 || value == 0x2029 || value == 0x202f || value == 0x205f || value == 0x3000
}

fn trim_unicode_space(value &string) string {
	chars := value.runes()
	mut start := 0
	mut end := chars.len
	for start < end && unicode_space(chars[start]) { start++ }
	for end > start && unicode_space(chars[end - 1]) { end-- }
	return chars[start..end].string()
}

pub fn parse_pci_id(value &string) !u32 {
	mut text := trim_unicode_space(value)
	if text.starts_with('0x') || text.starts_with('0X') { text = text[2..] }
	if text.len != 4 { return error('Expected a 4 digit PCI ID in hexadecimal format') }
	mut result := u32(0)
	for byte in text.bytes() {
		mut digit := u32(0)
		if byte >= `0` && byte <= `9` {
			digit = u32(byte - `0`)
		} else if byte >= `a` && byte <= `f` {
			digit = u32(byte - `a` + 10)
		} else if byte >= `A` && byte <= `F` {
			digit = u32(byte - `A` + 10)
		} else {
			return error('Expected a 4 digit PCI ID in hexadecimal format')
		}
		result = result * 16 + digit
	}
	return result
}

pub fn device_id_filter(mut backend Backend) ?u32 {
	value := backend.device_id_environment()
	if value.kind == .absent { return none }
	if value.kind == .invalid {
		log(mut backend, .error, 'Failed to read value of `ZED_DEVICE_ID` environment variable: ${value.detail}')
		return none
	}
	return parse_pci_id(&value.value) or {
		log(mut backend, .error, 'Failed to parse device ID from `ZED_DEVICE_ID` environment variable: ${err.msg()}')
		return none
	}
}

pub fn instance(display []Handle, mut backend Backend) !Handle {
	return backend.make_instance(InstanceDescriptor{ backends: backend_vulkan | backend_gl, display: display })!
}

pub fn new_context(native_instance Handle, surface &Handle, config &SurfaceConfig, hint ?CompositorGpuHint, mut backend Backend) !WgpuContext {
	return new_with_options(native_instance, surface, config, hint, false, mut backend)!
}

pub fn new_rejecting_software(native_instance Handle, surface &Handle, config &SurfaceConfig, hint ?CompositorGpuHint, mut backend Backend) !WgpuContext {
	return new_with_options(native_instance, surface, config, hint, true, mut backend)!
}

pub fn new_with_options(native_instance Handle, surface &Handle, config &SurfaceConfig, hint ?CompositorGpuHint, reject_software bool, mut backend Backend) !WgpuContext {
	filter := device_id_filter(mut backend)
	mut selected := select_adapter_and_device(&native_instance, filter, surface, config, hint, reject_software, mut backend)!
	adapter := selected.adapter.pop()
	device := selected.prepared.pop()
	return from_native_adapter_and_device(native_instance, adapter, device, mut backend)
}

pub fn from_native_adapter_and_device(native_instance Handle, adapter Adapter, prepared PreparedDevice, mut backend Backend) WgpuContext {
	mut ready := prepared
	assert ready.parts.device.len == 1 && ready.parts.queue.len == 1
	device := ready.parts.device.pop()
	queue := ready.parts.queue.pop()
	errors := install_device_errors(&device, mut backend)
	log(mut backend, .info, 'Selected GPU adapter: ${adapter.info.name} (${adapter.info.backend})')
	return WgpuContext{
		instance:             native_instance
		backend_kind:         adapter.info.backend
		adapter:              adapter
		device:               device
		queue:                queue
		error_state:          errors
		dual_source_blending: ready.dual_source_blending
		color_format:         ready.color_texture_format
	}
}

pub fn requires_texture_instance_data(adapter &Adapter) bool {
	return adapter.info.backend == .gl && !(adapter.vertex_storage && adapter.fragment_storage)
}

pub fn select_color_texture_format(adapter &Adapter, web bool, mut backend Backend) !TextureFormat {
	required := texture_binding | copy_dst
	if web && adapter.info.backend == .gl && adapter.rgba_usages & required == required {
		return .rgba8_unorm
	}
	if adapter.bgra_usages & required == required { return .bgra8_unorm }
	if adapter.rgba_usages & required == required {
		log(mut backend, .warning, 'Adapter ${adapter.info.name} (${adapter.info.backend}) does not support Bgra8Unorm atlas textures with usages ${required}; falling back to Rgba8Unorm atlas textures.')
		return .rgba8_unorm
	}
	return error('Adapter ${adapter.info.name} (${adapter.info.backend}, device=0x${adapter.info.device:04x}) does not support a usable color atlas texture format with usages ${required}. Bgra8Unorm allowed usages: ${adapter.bgra_usages}; Rgba8Unorm allowed usages: ${adapter.rgba_usages}.')
}

pub fn create_device(adapter &Adapter, web bool, mut backend Backend) !PreparedDevice {
	dual := adapter.dual_source_blending
	if !dual {
		log(mut backend, .warning, 'Dual-source blending not available on this GPU. Subpixel text antialiasing will be disabled.')
	}
	format := select_color_texture_format(adapter, web, mut backend)!
	descriptor := DeviceDescriptor{ dual_source_blending: dual, web_gl_limits: requires_texture_instance_data(adapter), resolution_and_alignment: adapter.limits }
	parts := backend.request_device(adapter, &descriptor) or { return error('Failed to create wgpu device: ${err.msg()}') }
	if parts.device.len != 1 || parts.queue.len != 1 {
		return error('device binding must return one device and one queue')
	}
	return PreparedDevice{ parts: parts, dual_source_blending: dual, color_texture_format: format }
}

fn priority_key(adapter &Adapter, filter ?u32, hint ?CompositorGpuHint) [4]int {
	known := adapter.info.device != 0
	user := if id := filter {
		if known && adapter.info.device == id { 0 } else { 1 }
	} else {
		1
	}
	compositor := if gpu := hint {
		if known && adapter.info.vendor == gpu.vendor_id && adapter.info.device == gpu.device_id {
			0
		} else {
			1
		}
	} else {
		1
	}
	type_priority := match adapter.info.device_type {
		.discrete { 0 }
		.integrated { 1 }
		.other { 2 }
		.virtual_gpu { 3 }
		.cpu { 4 }
	}
	backend_priority := if adapter.info.backend in [.vulkan, .metal, .dx12] { 0 } else { 1 }
	return [user, compositor, type_priority, backend_priority]!
}

fn priority_less(a &Adapter, b &Adapter, filter ?u32, hint ?CompositorGpuHint) bool {
	first, second := priority_key(a, filter, hint), priority_key(b, filter, hint)
	for i in 0 .. 4 { if first[i] != second[i] { return first[i] < second[i] } }
	return false
}

pub fn sort_adapters(mut adapters []Adapter, filter ?u32, hint ?CompositorGpuHint) {
	mut ordered := AdapterList{ values: []Adapter{cap: adapters.len} }
	for adapters.len > 0 {
		entry := adapters.pop_left()
		mut position := ordered.values.len
		for i in 0 .. ordered.values.len {
			// Insertion happens only after this non-escaping read has returned.
			if priority_less(&entry, unsafe { &ordered.values[i] }, filter, hint) {
				position = i
				break
			}
		}
		ordered.values.insert(position, entry)
	}
	for ordered.values.len > 0 { adapters << ordered.values.pop_left() }
}

pub fn try_adapter_with_surface(adapter &Adapter, surface &Handle, config &SurfaceConfig, mut backend Backend) !PreparedDevice {
	caps := backend.surface_capabilities(surface, adapter)!
	if caps.formats.len == 0 { return error('no compatible surface formats') }
	if caps.alpha_modes.len == 0 { return error('no compatible alpha modes') }
	ready := create_device(adapter, false, mut backend)!
	chosen := backend.surface_configuration(surface, adapter, &ready.parts.device[0], config)!
	scope := backend.push_validation_scope(&ready.parts.device[0])
	backend.configure_surface(surface, &ready.parts.device[0], &chosen)
	outcome := backend.pop_validation_scope(scope)!
	if outcome.has_error { return error('surface configuration failed: ${outcome.message}') }
	return ready
}

pub fn select_adapter_and_device(native_instance &Handle, filter ?u32, surface &Handle, config &SurfaceConfig, hint ?CompositorGpuHint, reject_software bool, mut backend Backend) !SelectedDevice {
	mut candidates := AdapterList{ values: backend.enumerate_adapters(native_instance, backend_all)! }
	if candidates.values.len == 0 { return error('No GPU adapters found') }
	if id := filter { log(mut backend, .info, 'ZED_DEVICE_ID filter: 0x${id:04x}') }
	sort_adapters(mut candidates.values, filter, hint)
	log(mut backend, .info, 'Found ${candidates.values.len} GPU adapter(s):')
	for adapter in candidates.values {
		log(mut backend, .info, '  - ${adapter.info.name} (vendor=0x${adapter.info.vendor:04x}, device=0x${adapter.info.device:04x}, backend=${adapter.info.backend}, type=${adapter.info.device_type})')
	}
	for candidates.values.len > 0 {
		adapter := candidates.values.pop_left()
		if reject_software && adapter.info.device_type == .cpu {
			log(mut backend, .info, 'Skipping software renderer: ${adapter.info.name} (${adapter.info.backend})')
			continue
		}
		log(mut backend, .info, 'Testing adapter: ${adapter.info.name} (${adapter.info.backend})...')
		ready := try_adapter_with_surface(&adapter, surface, config, mut backend) or {
			log(mut backend, .info, '  Adapter ${adapter.info.name} (${adapter.info.backend}) failed: ${err.msg()}, trying next...')
			continue
		}
		log(mut backend, .info, 'Selected GPU (passed configuration test): ${adapter.info.name} (${adapter.info.backend})')
		return SelectedDevice{ adapter: [adapter], prepared: [ready] }
	}
	return error('No GPU adapter found that can configure the display surface')
}

pub fn (context &WgpuContext) check_compatible_with_surface(surface &Handle, mut backend Backend) ! {
	caps := backend.surface_capabilities(surface, &context.adapter)!
	if caps.formats.len == 0 {
		return error('Adapter ${context.adapter.info.name} (backend=${context.adapter.info.backend}, device=0x${context.adapter.info.device:04x}) is not compatible with the display surface for this window.')
	}
}

pub fn (context &WgpuContext) supports_transient_attachments(web bool, mut backend Backend) bool {
	if web && !context.native_backend && context.backend_kind == .browser_web_gpu {
		return backend.browser_has_transient_attachment() or { false }
	}
	return true
}

pub fn new_web(canvas &Handle, preference WebBackendPreference, mut backend Backend) !PreparedWebGraphics {
	return new_web_with_backend(canvas, preference, mut backend)!
}

pub fn new_web_with_backend(canvas &Handle, preference WebBackendPreference, mut backend Backend) !PreparedWebGraphics {
	backends := match preference {
		.auto { backend_browser_web_gpu | backend_gl }
		.web_gpu { backend_browser_web_gpu }
		.web_gl { backend_gl }
	}
	native_instance := backend.make_instance(InstanceDescriptor{ backends: backends, detect_web_gpu: preference == .auto, web_display: true })!
	surface := backend.create_canvas_surface(&native_instance, canvas) or { return error('Failed to create browser graphics surface: ${err.msg()}') }
	adapter := backend.request_web_adapter(&native_instance, &surface, WebAdapterOptions{}) or { return error('Failed to request a ${preference} adapter compatible with the canvas: ${err.msg()}') }
	if adapter.info.backend !in [.browser_web_gpu, .gl] {
		return error('Browser graphics initialization selected unexpected backend ${adapter.info.backend}')
	}
	mut ready := create_device(&adapter, true, mut backend)!
	device := ready.parts.device.pop()
	queue := ready.parts.queue.pop()
	errors := install_device_errors(&device, mut backend)
	log(mut backend, .info, 'Browser graphics initialized: requested=${preference}, selected=${adapter.info.backend}, adapter=${adapter.info.name}, limits=${adapter.limits}, dual_source_blending=${ready.dual_source_blending}')
	context := WgpuContext{
		native_backend:       false
		instance:             native_instance
		backend_kind:         adapter.info.backend
		adapter:              adapter
		device:               device
		queue:                queue
		error_state:          errors
		dual_source_blending: ready.dual_source_blending
		color_format:         ready.color_texture_format
	}
	return PreparedWebGraphics{context, surface}
}

pub fn headless_target_format(adapter &Adapter) ?TextureFormat {
	required := render_attachment | copy_src
	if adapter.rgba_usages & required == required { return .rgba8_unorm }
	if adapter.bgra_usages & required == required { return .bgra8_unorm }
	return none
}

pub fn create_headless(bench_support bool, mut backend Backend) !HeadlessGraphics {
	native_instance := instance([]Handle{}, mut backend)!
	filter := device_id_filter(mut backend)
	mut candidates := AdapterList{ values: backend.enumerate_adapters(&native_instance, backend_all)! }
	sort_adapters(mut candidates.values, filter, none)
	for candidates.values.len > 0 {
		adapter := candidates.values.pop_left()
		format := headless_target_format(&adapter) or {
			log(mut backend, .warning, 'Adapter ${adapter.info.name} has no supported headless render target format')
			continue
		}
		ready := create_device(&adapter, false, mut backend) or {
			log(mut backend, .warning, 'Failed to create a headless device for adapter ${adapter.info.name}: ${err.msg()}')
			continue
		}
		if bench_support && adapter.info.device_type == .cpu {
			log(mut backend, .error, 'Headless renderer selected software adapter ${adapter.info.name}; benchmark results measure CPU software rendering, not hardware GPU rendering')
		}
		return HeadlessGraphics{ context: from_native_adapter_and_device(native_instance, adapter, ready, mut backend), format: format }
	}
	return error('No usable headless GPU adapter found')
}

// The native application retains one cache for process lifetime, matching the
// Rust static. Tests can explicitly scope a cache to observe final ownership.
pub fn new_headless(mut cache HeadlessCache, bench_support bool, mut backend Backend) !HeadlessGraphics {
	C.zed_v_wgpu_mutex_lock(cache.mutex.payload())
	defer { C.zed_v_wgpu_mutex_unlock(cache.mutex.payload()) }
	if cache.values.len > 0 && !cache.values[0].context.device_lost() {
		return cache.values[0].clone()
	}
	created := create_headless(bench_support, mut backend)!
	cache.values.clear()
	cache.values << created.clone()
	return created
}
