module wgpucontext

#include "@VMODROOT/modules/platform/graphics/wgpucontext/fixture.h"

fn C.wgc_reset()
fn C.wgc_new(int) voidptr
fn C.wgc_release(voidptr)
fn C.wgc_released(int) int

fn fixture_release(value voidptr) { C.wgc_release(value) }

fn fixture_handle(id int) Handle { return native_handle(C.wgc_new(id), fixture_release) }

fn fixture_adapter(id u32, kind DeviceType, backend_kind BackendKind) Adapter {
	return Adapter{ handle: fixture_handle(10 + int(id)), info: AdapterInfo{ name: 'gpu-${id}', vendor: 8, device: id, backend: backend_kind, device_type: kind }, dual_source_blending: true, vertex_storage: true, fragment_storage: true, bgra_usages: 15, rgba_usages: 15, limits: Limits{ max_texture_dimension_1d: 8192, max_texture_dimension_2d: 16384, max_texture_dimension_3d: 2048, max_texture_array_layers: 256, min_uniform_buffer_offset_alignment: 256, min_storage_buffer_offset_alignment: 128 } }
}

struct RequestRecord {
	id           u32
	label        string
	dual         bool
	web_gl       bool
	limits       Limits
	memory       bool
	trace        bool
	experimental bool
	queue        bool
}

struct FixtureBackend implements Drop {
mut:
	adapters         []Adapter
	logs             []string
	levels           []LogLevel
	env              EnvironmentValue
	descriptors      []InstanceDescriptor
	requests         []RequestRecord
	configured       []u32
	no_formats       []u32
	no_alpha         []u32
	request_fail     []u32
	config_fail      []u32
	validation_fail  []u32
	current          u32
	scopes           int
	pops             int
	canvas_fail      bool
	web_adapter_fail bool
	web_index        int
	web_requests     int
	transient        bool
	transient_error  bool
	lost             []DeviceLostObserver
	uncaptured       []DeviceErrorObserver
}

fn (mut backend FixtureBackend) drop() {
	backend.adapters.clear()
	backend.logs.clear()
	backend.descriptors.clear()
	backend.requests.clear()
	backend.lost.clear()
	backend.uncaptured.clear()
	unsafe {
		backend.adapters.free()
		backend.logs.free()
		backend.levels.free()
		backend.descriptors.free()
		backend.requests.free()
		backend.configured.free()
		backend.no_formats.free()
		backend.no_alpha.free()
		backend.request_fail.free()
		backend.config_fail.free()
		backend.validation_fail.free()
		backend.lost.free()
		backend.uncaptured.free()
	}
}

fn (mut backend FixtureBackend) log(level LogLevel, message &string) {
	backend.logs << message.clone()
	backend.levels << level
}

fn (mut backend FixtureBackend) device_id_environment() EnvironmentValue {
	return EnvironmentValue{ kind: backend.env.kind, value: backend.env.value.clone(), detail: backend.env.detail.clone() }
}

fn (mut backend FixtureBackend) make_instance(descriptor InstanceDescriptor) !Handle {
	backend.descriptors << descriptor
	return fixture_handle(1)
}

fn (mut backend FixtureBackend) enumerate_adapters(_ &Handle, backends u32) ![]Adapter {
	assert backends == backend_all
	return backend.adapters.clone()
}

fn (mut backend FixtureBackend) request_device(adapter &Adapter, descriptor &DeviceDescriptor) !DeviceQueue {
	id := adapter.info.device
	backend.requests << RequestRecord{id, descriptor.label.clone(), descriptor.dual_source_blending, descriptor.web_gl_limits, descriptor.resolution_and_alignment, descriptor.memory_usage_hint, descriptor.trace_off, descriptor.experimental_features_disabled, descriptor.default_queue}
	if id in backend.request_fail { return error('device rejected') }
	return DeviceQueue{ device: [fixture_handle(100 + int(id))], queue: [fixture_handle(150 + int(id))] }
}

fn (mut backend FixtureBackend) surface_capabilities(_ &Handle, adapter &Adapter) !SurfaceCapabilities {
	return SurfaceCapabilities{
		formats:     if adapter.info.device in backend.no_formats {
			[]TextureFormat{}
		} else {
			[TextureFormat.bgra8_unorm]
		}
		alpha_modes: if adapter.info.device in backend.no_alpha { []int{} } else { [1] }
	}
}

fn (mut backend FixtureBackend) surface_configuration(_ &Handle, adapter &Adapter, _ &Handle, _ &SurfaceConfig) !Handle {
	backend.current = adapter.info.device
	if backend.current in backend.config_fail { return error('configuration unavailable') }
	return fixture_handle(200 + int(backend.current))
}

fn (mut backend FixtureBackend) push_validation_scope(_ &Handle) Handle {
	backend.scopes++
	return fixture_handle(230 + int(backend.current))
}

fn (mut backend FixtureBackend) configure_surface(_ &Handle, _ &Handle, _ &Handle) {
	backend.configured << backend.current
}

fn (mut backend FixtureBackend) pop_validation_scope(scope Handle) !ValidationOutcome {
	assert !isnil(scope.payload())
	drop_owned(scope)
	backend.pops++
	return ValidationOutcome{ has_error: backend.current in backend.validation_fail, message: 'bad surface' }
}

fn (mut backend FixtureBackend) install_error_callbacks(_ &Handle, lost DeviceLostObserver, uncaptured DeviceErrorObserver) {
	backend.lost << lost
	backend.uncaptured << uncaptured
}

fn (mut backend FixtureBackend) create_canvas_surface(_ &Handle, _ &Handle) !Handle {
	if backend.canvas_fail { return error('canvas rejected') }
	return fixture_handle(2)
}

fn (mut backend FixtureBackend) request_web_adapter(_ &Handle, _ &Handle, options WebAdapterOptions) !Adapter {
	assert options.high_performance
	assert !options.force_fallback
	assert !options.apply_limit_buckets
	backend.web_requests++
	if backend.web_adapter_fail { return error('adapter rejected') }
	return backend.adapters[backend.web_index].clone()
}

fn (mut backend FixtureBackend) browser_has_transient_attachment() !bool {
	if backend.transient_error { return error('missing global') }
	return backend.transient
}

fn test_pci_unicode_trim_and_environment_errors() {
	for value in ['0xABCD', 'ABCD', 'abcd', ' 0X1234 ', '\u2003\u0085ABCD\u3000', '0000'] {
		expected := if value.contains('1234') {
			u32(0x1234)
		} else if value == '0000' {
			u32(0)
		} else {
			u32(0xabcd)
		}
		assert parse_pci_id(&value) or { panic(err) } == expected
	}
	for value in ['123', '12345', '0x123', 'abcdz', '\u200bABCD', '+ABC', 'ＡBCD'] {
		parse_pci_id(&value) or {
			assert err.msg() == 'Expected a 4 digit PCI ID in hexadecimal format'
			continue
		}
		assert false
	}
	mut backend := FixtureBackend{}
	assert device_id_filter(mut backend) == none
	assert backend.logs.len == 0
	backend.env = EnvironmentValue{ kind: .invalid, detail: 'not unicode' }
	assert device_id_filter(mut backend) == none
	assert backend.levels.last() == .error
	backend.env = EnvironmentValue{ kind: .value, value: '0' }
	assert device_id_filter(mut backend) == none
	backend.env = EnvironmentValue{ kind: .value, value: '0000' }
	assert (device_id_filter(mut backend) or { panic('filter') }) == 0
}

fn test_stable_adapter_priorities_and_zero_device_nonmatches() {
	C.wgc_reset()
	mut values := [fixture_adapter(0, .other, .gl), fixture_adapter(2, .cpu, .vulkan),
		fixture_adapter(3, .discrete, .gl), fixture_adapter(4, .discrete, .vulkan),
		fixture_adapter(5, .integrated, .vulkan), fixture_adapter(6, .other, .vulkan),
		fixture_adapter(7, .virtual_gpu, .vulkan)]
	defer { drop_owned(values) }
	sort_adapters(mut values, u32(2), CompositorGpuHint{8, 5})
	assert values.map(it.info.device) == [u32(2), 5, 4, 3, 6, 0, 7]
	sort_adapters(mut values, u32(0), CompositorGpuHint{8, 0})
	assert values.map(it.info.device) == [u32(4), 3, 5, 6, 0, 7, 2]
	mut tied := [fixture_adapter(8, .discrete, .vulkan), fixture_adapter(9, .discrete, .vulkan)]
	defer { drop_owned(tied) }
	sort_adapters(mut tied, none, none)
	assert tied[0].info.device == 8
	assert tied[1].info.device == 9
}

fn test_texture_features_and_native_device_descriptor() {
	C.wgc_reset()
	mut backend := FixtureBackend{}
	adapter := fixture_adapter(1, .integrated, .gl)
	assert select_color_texture_format(&adapter, false, mut backend) or { panic(err) } == .bgra8_unorm
	assert select_color_texture_format(&adapter, true, mut backend) or { panic(err) } == .rgba8_unorm
	assert !requires_texture_instance_data(&adapter)
	limited := Adapter{ handle: fixture_handle(12), info: AdapterInfo{ name: 'limited', device: 2, backend: .gl }, rgba_usages: texture_binding | copy_dst, limits: adapter.limits }
	assert requires_texture_instance_data(&limited)
	prepared := create_device(&limited, true, mut backend) or { panic(err) }
	assert !prepared.dual_source_blending
	assert prepared.color_texture_format == .rgba8_unorm
	request := backend.requests[0]
	assert request.label == 'gpui_device'
	assert !request.dual
	assert request.web_gl
	assert request.limits == adapter.limits
	assert request.memory && request.trace && request.experimental && request.queue
	none_adapter := Adapter{ handle: fixture_handle(13), info: AdapterInfo{ name: 'none', device: 3, backend: .vulkan } }
	select_color_texture_format(&none_adapter, false, mut backend) or { assert err.msg().contains('does not support a usable color atlas texture format') }
	backend.request_fail = [u32(1)]
	create_device(&adapter, false, mut backend) or { assert err.msg() == 'Failed to create wgpu device: device rejected' }
}

fn test_surface_selection_retries_configuration_and_releases_failed_devices() {
	C.wgc_reset()
	{
		mut backend := FixtureBackend{
			adapters:        [
				fixture_adapter(1, .discrete, .vulkan),
				fixture_adapter(2, .discrete, .vulkan),
				fixture_adapter(3, .discrete, .vulkan),
				fixture_adapter(4, .discrete, .vulkan),
			]
			no_formats:      [u32(1)]
			no_alpha:        [u32(2)]
			validation_fail: [u32(3)]
		}
		surface := fixture_handle(2)
		config := SurfaceConfig{fixture_handle(6)}
		context := new_context(fixture_handle(1), &surface, &config, none, mut backend) or { panic(err) }
		assert context.adapter.info.device == 4
		assert context.backend() == BackendIdentity{true, .vulkan}
		assert context.supports_dual_source_blending()
		assert context.color_texture_format() == .bgra8_unorm
		assert backend.requests.map(it.id) == [u32(3), 4]
		assert backend.configured == [u32(3), 4]
		assert backend.scopes == 2
		assert backend.pops == 2
		assert C.wgc_released(103) == 1
		assert C.wgc_released(153) == 1
		assert C.wgc_released(203) == 1
		assert C.wgc_released(233) == 1
		context.check_compatible_with_surface(&surface, mut backend) or { panic(err) }
		backend.no_formats << u32(4)
		context.check_compatible_with_surface(&surface, mut backend) or { assert err.msg().contains('not compatible with the display surface') }
		assert context.supports_transient_attachments(false, mut backend)
	}
	assert C.wgc_released(1) == 1
	assert C.wgc_released(104) == 1
	assert C.wgc_released(154) == 1
	assert C.wgc_released(14) == 1
}

fn test_software_rejection_and_capability_or_configuration_failures() {
	C.wgc_reset()
	mut backend := FixtureBackend{ adapters: [fixture_adapter(1, .cpu, .vulkan)] }
	surface := fixture_handle(2)
	config := SurfaceConfig{fixture_handle(6)}
	new_rejecting_software(fixture_handle(1), &surface, &config, none, mut backend) or { assert err.msg() == 'No GPU adapter found that can configure the display surface' }
	assert backend.requests.len == 0
	backend.adapters.clear()
	new_context(fixture_handle(1), &surface, &config, none, mut backend) or { assert err.msg() == 'No GPU adapters found' }
	backend.adapters << fixture_adapter(2, .integrated, .vulkan)
	backend.config_fail = [u32(2)]
	adapter := backend.adapters[0].clone()
	try_adapter_with_surface(&adapter, &surface, &config, mut backend) or { assert err.msg() == 'configuration unavailable' }
	assert C.wgc_released(102) == 1
	assert C.wgc_released(152) == 1
	assert backend.scopes == 0
}

fn test_device_error_observers_coalesce_independently_and_wrap() {
	state := new_device_error_state()
	mut first := ErrorCursor{}
	mut second := ErrorCursor{}
	assert state.observe_error(mut first) == none
	state.record('old'.clone())
	state.record('latest'.clone())
	if error := state.observe_error(mut first) {
		assert error.message == 'latest'
	} else {
		assert false
	}
	assert state.observe_error(mut first) == none
	if error := state.observe_error(mut second) {
		assert error.message == 'latest'
	} else {
		assert false
	}
	assert state.current_generation() == 2
	late := state.clone()
	lost := DeviceLostObserver{state.clone()}
	uncaptured := DeviceErrorObserver{state.clone()}
	assert state.owners() == 4
	text := 'lost'
	lost.notify(.destroyed, &text)
	assert !late.device_lost()
	lost.notify(.unknown, &text)
	assert late.device_lost()
	uncaptured.notify('uncaptured'.clone())
	if error := state.observe_error(mut second) {
		assert error.message == 'uncaptured'
	} else {
		assert false
	}
	mut storage := unsafe { &ErrorStorage(state.storage.get()) }
	C.zed_v_wgpu_mutex_lock(storage.mutex.payload())
	storage.generation = ~u64(0)
	C.zed_v_wgpu_mutex_unlock(storage.mutex.payload())
	state.record('wrapped'.clone())
	assert state.current_generation() == 0
	mut zero := ErrorCursor{}
	assert state.observe_error(mut zero) == none
}

fn test_web_backend_choices_surface_errors_and_transient_feature() {
	C.wgc_reset()
	mut backend := FixtureBackend{ adapters: [fixture_adapter(1, .integrated, .browser_web_gpu)], transient: true }
	canvas := fixture_handle(7)
	graphics := new_web(&canvas, .auto, mut backend) or { panic(err) }
	assert graphics.context.backend() == BackendIdentity{false, .browser_web_gpu}
	assert backend.descriptors[0].detect_web_gpu
	assert backend.descriptors[0].backends == backend_browser_web_gpu | backend_gl
	assert backend.descriptors[0].web_display
	assert graphics.context.supports_transient_attachments(true, mut backend)
	backend.transient_error = true
	assert !graphics.context.supports_transient_attachments(true, mut backend)
	backend.adapters.clear()
	backend.adapters << fixture_adapter(2, .integrated, .gl)
	web_gl := new_web(&canvas, .web_gl, mut backend) or { panic(err) }
	assert web_gl.context.color_texture_format() == .rgba8_unorm
	assert web_gl.context.supports_transient_attachments(true, mut backend)
	assert !backend.descriptors[1].detect_web_gpu
	assert backend.descriptors[1].backends == backend_gl
	backend.canvas_fail = true
	new_web(&canvas, .web_gpu, mut backend) or { assert err.msg() == 'Failed to create browser graphics surface: canvas rejected' }
	backend.canvas_fail = false
	backend.web_adapter_fail = true
	new_web(&canvas, .web_gpu, mut backend) or { assert err.msg().contains('adapter compatible with the canvas: adapter rejected') }
	backend.web_adapter_fail = false
	backend.adapters.clear()
	backend.adapters << fixture_adapter(3, .discrete, .vulkan)
	new_web(&canvas, .web_gpu, mut backend) or { assert err.msg().contains('unexpected backend') }
	assert WebDisplaySource{}.display_handle().web
}

fn test_headless_cache_reuses_live_device_and_recovers_after_loss() {
	C.wgc_reset()
	{
		mut backend := FixtureBackend{ adapters: [fixture_adapter(1, .cpu, .vulkan)] }
		mut cache := new_headless_cache()
		first := new_headless(mut cache, true, mut backend) or { panic(err) }
		second := new_headless(mut cache, true, mut backend) or { panic(err) }
		assert backend.requests.len == 1
		assert first.context.device.payload() == second.context.device.payload()
		assert first.format == .rgba8_unorm
		assert backend.descriptors[0].backends == backend_vulkan | backend_gl
		assert !backend.descriptors[0].web_display
		assert backend.levels.contains(.error)
		text := 'lost'
		backend.lost[0].notify(.unknown, &text)
		third := new_headless(mut cache, false, mut backend) or { panic(err) }
		assert backend.requests.len == 2
		assert third.context.device.payload() != first.context.device.payload()
		assert !third.context.device_lost()
		assert first.context.device_lost()
	}
	assert C.wgc_released(1) == 2
	assert C.wgc_released(101) == 2
	assert C.wgc_released(151) == 2
	assert C.wgc_released(11) == 1
	mut unsupported := FixtureBackend{ adapters: [Adapter{ handle: fixture_handle(12), info: AdapterInfo{ name: 'none', device: 2 } }] }
	create_headless(false, mut unsupported) or { assert err.msg() == 'No usable headless GPU adapter found' }
}

fn test_error_callback_owners_survive_context_replacement() {
	C.wgc_reset()
	mut backend := FixtureBackend{ adapters: [fixture_adapter(1, .discrete, .vulkan)] }
	surface := fixture_handle(2)
	config := SurfaceConfig{fixture_handle(6)}
	mut retained := []DeviceErrorState{}
	{
		context := new_context(fixture_handle(1), &surface, &config, none, mut backend) or { panic(err) }
		retained << context.errors().clone()
		assert context.errors().owners() == 4
	}
	assert retained[0].owners() == 3
	backend.lost.clear()
	backend.uncaptured.clear()
	assert retained[0].owners() == 1
	retained.clear()
	assert C.wgc_released(101) == 1
	assert C.wgc_released(151) == 1
}
