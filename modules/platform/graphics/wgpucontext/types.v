// SPDX-License-Identifier: Apache-2.0
module wgpucontext

import modules.gpui.platformscheduler
import sync.arc

#flag linux -lpthread
#include "@VMODROOT/modules/platform/graphics/wgpucontext/native_mutex.h"

fn C.zed_v_wgpu_mutex_new() voidptr
fn C.zed_v_wgpu_mutex_lock(voidptr)
fn C.zed_v_wgpu_mutex_unlock(voidptr)
fn C.zed_v_wgpu_mutex_free(voidptr)

pub type Handle = platformscheduler.NativeHandle

pub fn empty_handle() Handle { return platformscheduler.empty_handle() }

pub fn native_handle(payload voidptr, release fn (voidptr)) Handle {
	return platformscheduler.native_handle(payload, release)
}

fn free_mutex(pointer voidptr) { C.zed_v_wgpu_mutex_free(pointer) }

fn new_mutex() Handle {
	value := C.zed_v_wgpu_mutex_new()
	if isnil(value) { panic('failed to create wgpu context mutex') }
	return native_handle(value, free_mutex)
}

pub enum BackendKind {
	browser_web_gpu
	gl
	vulkan
	metal
	dx12
	noop
}

pub enum DeviceType {
	discrete
	integrated
	other
	virtual_gpu
	cpu
}

pub enum TextureFormat {
	rgba8_unorm
	bgra8_unorm
}

pub enum WebBackendPreference {
	auto
	web_gpu
	web_gl
}

pub enum DeviceLostReason {
	destroyed
	unknown
}

pub enum LogLevel {
	info
	warning
	error
}

pub const texture_binding = u32(1)
pub const copy_dst = u32(2)
pub const render_attachment = u32(4)
pub const copy_src = u32(8)
pub const backend_browser_web_gpu = u32(1)
pub const backend_gl = u32(2)
pub const backend_vulkan = u32(4)
pub const backend_all = u32(0xffffffff)

pub struct AdapterInfo implements IClone {
pub:
	name        string
	vendor      u32
	device      u32
	backend     BackendKind
	device_type DeviceType
}

pub struct Limits {
pub:
	max_texture_dimension_1d            u32
	max_texture_dimension_2d            u32
	max_texture_dimension_3d            u32
	max_texture_array_layers            u32
	min_uniform_buffer_offset_alignment u32
	min_storage_buffer_offset_alignment u32
}

pub struct Adapter implements Owned, IClone, Drop {
pub:
	handle               Handle
	info                 AdapterInfo
	dual_source_blending bool
	vertex_storage       bool
	fragment_storage     bool
	bgra_usages          u32
	rgba_usages          u32
	limits               Limits
}

pub fn (adapter &Adapter) clone() Adapter {
	return Adapter{
		handle:               adapter.handle.clone()
		info:                 adapter.info.clone()
		dual_source_blending: adapter.dual_source_blending
		vertex_storage:       adapter.vertex_storage
		fragment_storage:     adapter.fragment_storage
		bgra_usages:          adapter.bgra_usages
		rgba_usages:          adapter.rgba_usages
		limits:               adapter.limits
	}
}

pub struct CompositorGpuHint {
pub:
	vendor_id u32
	device_id u32
}

pub struct WebDisplayHandle {
pub:
	web bool = true
}

pub struct WebDisplaySource {}

pub fn (_ WebDisplaySource) display_handle() WebDisplayHandle { return WebDisplayHandle{} }

pub struct InstanceDescriptor {
pub:
	backends                u32
	detect_web_gpu          bool
	web_display             bool
	default_flags           bool = true
	default_backend_options bool = true
	default_memory_budget   bool = true
	display                 []Handle
}

// Native WgpuSurfaceConfig and the renderer's chosen surface configuration are
// opaque owning leases; this source forwards them without inspecting fields.
pub struct SurfaceConfig {
pub:
	native Handle
}

pub struct SurfaceCapabilities {
pub:
	formats     []TextureFormat
	alpha_modes []int
}

pub struct DeviceDescriptor {
pub:
	label                          string = 'gpui_device'
	dual_source_blending           bool
	web_gl_limits                  bool
	resolution_and_alignment       Limits
	memory_usage_hint              bool = true
	trace_off                      bool = true
	experimental_features_disabled bool = true
	default_queue                  bool = true
}

// One-element slots make each native ownership transfer explicit even when
// extracting both parts of a request result.
pub struct DeviceQueue implements Owned, Drop {
pub mut:
	device []Handle
	queue  []Handle
}

pub struct PreparedDevice implements Owned, Drop {
pub:
	dual_source_blending bool
	color_texture_format TextureFormat
pub mut:
	parts DeviceQueue
}

pub struct SelectedDevice implements Owned, Drop {
pub mut:
	adapter  []Adapter
	prepared []PreparedDevice
}

pub enum EnvironmentKind {
	absent
	value
	invalid
}

pub struct EnvironmentValue {
pub:
	kind   EnvironmentKind
	value  string
	detail string
}

pub struct WebAdapterOptions {
pub:
	high_performance    bool = true
	force_fallback      bool
	apply_limit_buckets bool
}

pub interface Backend {
mut:
	log(level LogLevel, message &string)
	device_id_environment() EnvironmentValue
	make_instance(descriptor InstanceDescriptor) !Handle
	enumerate_adapters(instance &Handle, backends u32) ![]Adapter
	request_device(adapter &Adapter, descriptor &DeviceDescriptor) !DeviceQueue
	surface_capabilities(surface &Handle, adapter &Adapter) !SurfaceCapabilities
	surface_configuration(surface &Handle, adapter &Adapter, device &Handle, config &SurfaceConfig) !Handle
	push_validation_scope(device &Handle) Handle
	configure_surface(surface &Handle, device &Handle, config &Handle)
	pop_validation_scope(scope Handle) !ValidationOutcome
	install_error_callbacks(device &Handle, lost DeviceLostObserver, uncaptured DeviceErrorObserver)
	create_canvas_surface(instance &Handle, canvas &Handle) !Handle
	request_web_adapter(instance &Handle, surface &Handle, options WebAdapterOptions) !Adapter
	browser_has_transient_attachment() !bool
}

pub struct ValidationOutcome {
pub:
	has_error bool
	message   string
}

struct ErrorStorage implements Drop {
	mutex Handle
	lost  arc.Atomic[bool]
mut:
	generation u64
	last_error []string
}

pub struct DeviceErrorState implements Owned, Drop {
	storage arc.Arc[ErrorStorage]
}

pub fn new_device_error_state() DeviceErrorState {
	return DeviceErrorState{ storage: arc.new(ErrorStorage{ mutex: new_mutex(), lost: arc.new_atomic(false) }) }
}

pub fn (state &DeviceErrorState) clone() DeviceErrorState {
	return DeviceErrorState{ storage: state.storage.clone() }
}

pub fn (state &DeviceErrorState) owners() int { return state.storage.strong_count() }

pub fn (mut state DeviceErrorState) drop() { state.storage.drop() }

pub fn (state &DeviceErrorState) device_lost() bool { return state.storage.get().lost.load() }

pub struct ObservedError implements Owned, IClone {
pub:
	message string
}

// The Arc allocation is stable. Interior mutation is confined to this lock and
// never returns a reference into the protected string slot.
@[ignore_overflow]
pub fn (state &DeviceErrorState) record(message string) {
	mut storage := unsafe { &ErrorStorage(state.storage.get()) }
	C.zed_v_wgpu_mutex_lock(storage.mutex.payload())
	defer { C.zed_v_wgpu_mutex_unlock(storage.mutex.payload()) }
	storage.generation += u64(1)
	storage.last_error.clear()
	storage.last_error << message
}

pub struct ErrorCursor {
pub mut:
	generation u64
}

pub fn (state &DeviceErrorState) observe_error(mut cursor ErrorCursor) ?ObservedError {
	storage := state.storage.get()
	C.zed_v_wgpu_mutex_lock(storage.mutex.payload())
	defer { C.zed_v_wgpu_mutex_unlock(storage.mutex.payload()) }
	if cursor.generation == storage.generation { return none }
	cursor.generation = storage.generation
	if storage.last_error.len == 0 { return none }
	return ObservedError{ message: storage.last_error[0].clone() }
}

pub fn (state &DeviceErrorState) current_generation() u64 {
	storage := state.storage.get()
	C.zed_v_wgpu_mutex_lock(storage.mutex.payload())
	defer { C.zed_v_wgpu_mutex_unlock(storage.mutex.payload()) }
	return storage.generation
}

pub struct DeviceLostObserver implements Owned, Drop {
pub:
	state DeviceErrorState
}

pub struct DeviceErrorObserver implements Owned, Drop {
pub:
	state DeviceErrorState
}

pub fn (observer &DeviceLostObserver) notify(reason DeviceLostReason, message &string) {
	eprintln('wgpu device lost: reason=${reason}, message=${*message}')
	if reason != .destroyed { observer.state.storage.get().lost.store(true) }
}

pub fn (observer &DeviceErrorObserver) notify(message string) { observer.state.record(message) }

pub fn install_device_errors(device &Handle, mut backend Backend) DeviceErrorState {
	errors := new_device_error_state()
	backend.install_error_callbacks(device, DeviceLostObserver{errors.clone()}, DeviceErrorObserver{errors.clone()})
	return errors
}

pub struct WgpuContext implements Owned, IClone, Drop {
pub:
	instance             Handle
	adapter              Adapter
	device               Handle
	queue                Handle
	native_backend       bool = true
	backend_kind         BackendKind
	dual_source_blending bool
	color_format         TextureFormat
	error_state          DeviceErrorState
}

pub fn (context &WgpuContext) clone() WgpuContext {
	return WgpuContext{
		instance:             context.instance.clone()
		adapter:              context.adapter.clone()
		device:               context.device.clone()
		queue:                context.queue.clone()
		native_backend:       context.native_backend
		backend_kind:         context.backend_kind
		dual_source_blending: context.dual_source_blending
		color_format:         context.color_format
		error_state:          context.error_state.clone()
	}
}

pub struct BackendIdentity {
pub:
	native bool
	kind   BackendKind
}

pub fn (context &WgpuContext) backend() BackendIdentity {
	return BackendIdentity{context.native_backend, context.backend_kind}
}

pub fn (context &WgpuContext) supports_dual_source_blending() bool {
	return context.dual_source_blending
}

pub fn (context &WgpuContext) color_texture_format() TextureFormat { return context.color_format }

pub fn (context &WgpuContext) device_lost() bool { return context.error_state.device_lost() }

pub fn (context &'a WgpuContext) errors['a]() &'a DeviceErrorState { return &context.error_state }

pub fn (context &WgpuContext) uses_texture_instance_data() bool {
	return requires_texture_instance_data(&context.adapter)
}

pub struct PreparedWebGraphics implements Owned, Drop {
pub:
	context WgpuContext
	surface Handle
}

pub struct HeadlessGraphics implements Owned, IClone, Drop {
pub:
	context WgpuContext
	format  TextureFormat
}

pub fn (graphics &HeadlessGraphics) clone() HeadlessGraphics {
	return HeadlessGraphics{graphics.context.clone(), graphics.format}
}

pub struct HeadlessCache implements Owned, Drop {
	mutex Handle
mut:
	values []HeadlessGraphics
}

pub fn new_headless_cache() HeadlessCache { return HeadlessCache{ mutex: new_mutex() } }

// Each call operates on an exclusive owner during Drop. NativeHandle's public
// Arc field is released in place; cloning it here would leak the original lease.
fn release_handle(mut value Handle) {
	mut owner := unsafe { &arc.Arc[platformscheduler.NativeResource](&value.resource) }
	owner.drop()
}

@[markused]
pub fn (mut adapter Adapter) drop() {
	release_handle(mut adapter.handle)
	unsafe { adapter.info.name.free() }
}

@[markused]
pub fn (mut queue DeviceQueue) drop() {
	queue.device.clear()
	queue.queue.clear()
	unsafe {
		queue.device.free()
		queue.queue.free()
	}
}

@[markused]
pub fn (mut ready PreparedDevice) drop() { ready.parts.drop() }

@[markused]
pub fn (mut selected SelectedDevice) drop() {
	selected.adapter.clear()
	selected.prepared.clear()
	unsafe {
		selected.adapter.free()
		selected.prepared.free()
	}
}

@[markused]
fn (mut storage ErrorStorage) drop() {
	release_handle(mut storage.mutex)
	storage.last_error.clear()
	unsafe { storage.last_error.free() }
	storage.lost.drop()
}

@[markused]
pub fn (mut observer DeviceLostObserver) drop() { observer.state.drop() }

@[markused]
pub fn (mut observer DeviceErrorObserver) drop() { observer.state.drop() }

@[markused]
pub fn (mut context WgpuContext) drop() {
	release_handle(mut context.instance)
	context.adapter.drop()
	release_handle(mut context.device)
	release_handle(mut context.queue)
	context.error_state.drop()
}

@[markused]
pub fn (mut graphics PreparedWebGraphics) drop() {
	graphics.context.drop()
	release_handle(mut graphics.surface)
}

@[markused]
pub fn (mut graphics HeadlessGraphics) drop() { graphics.context.drop() }

@[markused]
pub fn (mut cache HeadlessCache) drop() {
	cache.values.clear()
	unsafe { cache.values.free() }
	release_handle(mut cache.mutex)
}

struct AdapterList implements Owned, Drop {
mut:
	values []Adapter
}

@[markused]
fn (mut values AdapterList) drop() {
	values.values.clear()
	unsafe { values.values.free() }
}
