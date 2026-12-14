// SPDX-License-Identifier: Apache-2.0
module wgpurenderer

pub fn (renderer &WgpuRenderer) core() ?&WgpuRendererCore {
	if renderer.state == .released { return none }
	return &renderer.cores[0]
}

pub fn (mut renderer WgpuRenderer) core_mut() ?&WgpuRendererCore {
	if renderer.state == .released { return none }
	return &renderer.cores[0]
}

fn is_srgb(format TextureFormat) bool { return format.srgb }

// BEGIN WGPU SOURCE COMMENTS choose_surface_configuration
// Source L116: Preferred presentation mode. When a present option, the renderer will use this
// Source L117: mode if supported by the surface, falling back to `.fifo`.
// Source L118: When `none`, defaults to `.fifo` (VSync).
// Source L119:
// Source L120: Mobile platforms may prefer `.mailbox` (triple-buffering) to avoid
// Source L121: blocking in `NativeApi.acquire_frame` during lifecycle transitions.
// END WGPU SOURCE COMMENTS
pub fn choose_surface_configuration(caps &SurfaceCapabilities, maximum u32, config &SurfaceOptions, adapter_name &string) !(SurfaceConfiguration, AlphaMode, AlphaMode) {
	if caps.formats.len == 0 {
		return error('Surface reports no supported texture formats for adapter ${*adapter_name}')
	}
	mut format := caps.formats[0]
	for candidate in caps.formats {
		if !is_srgb(candidate) {
			format = candidate
			break
		}
	}
	for candidate in [bgra8_unorm, rgba8_unorm] {
		if candidate in caps.formats {
			format = candidate
			break
		}
	}
	transparent := pick_alpha_mode(caps, [.pre_multiplied, .inherit], adapter_name)!
	opaque := pick_alpha_mode(caps, [.opaque, .inherit], adapter_name)!
	width := u32(max(1, min(u64(u32(config.size.width)), u64(maximum))))
	height := u32(max(1, min(u64(u32(config.size.height)), u64(maximum))))
	mut present := PresentMode.fifo
	if requested := config.preferred_present_mode {
		if requested in caps.present_modes { present = requested }
	}
	return SurfaceConfiguration{
		format:       format
		width:        width
		height:       height
		present_mode: present
		alpha_mode:   if config.transparent { transparent } else { opaque }
	}, transparent, opaque
}

fn pick_alpha_mode(caps &SurfaceCapabilities, preferences []AlphaMode, adapter_name &string) !AlphaMode {
	for candidate in preferences { if candidate in caps.alpha_modes { return candidate } }
	if caps.alpha_modes.len > 0 { return caps.alpha_modes[0] }
	return error('Surface reports no supported alpha modes for adapter ${*adapter_name}')
}

// BEGIN WGPU SOURCE COMMENTS surface_configuration
// Source L388: Returns the surface configuration for `config`, along with the transparent and
// Source L389: opaque alpha modes that the surface supports.
// END WGPU SOURCE COMMENTS
pub fn surface_configuration(surface &Resource, context &WgpuContext, config &SurfaceOptions) !(SurfaceConfiguration, AlphaMode, AlphaMode) {
	host := surface.host()
	caps := host.core.get().api().surface_capabilities(surface.id(), context.adapter.id())
	maximum := context.limits.max_texture_dimension_2d
	requested_width := u32(config.size.width)
	requested_height := u32(config.size.height)
	if requested_width > maximum || requested_height > maximum {
		surface.log('warn', 'Requested surface size (${requested_width}, ${requested_height}) exceeds maximum texture dimension ${maximum}. Clamping to (${min(requested_width, maximum)}, ${min(requested_height, maximum)}). Window content may not fill the entire window.')
	}
	return choose_surface_configuration(&caps, maximum, config, &context.adapter_info.name)
}

// BEGIN WGPU SOURCE COMMENTS create_surface
// Source L2529: Fall back to the display handle already provided via InstanceDescriptor::display.
// END WGPU SOURCE COMMENTS
pub fn create_surface(instance &Resource, raw_window_handle u64) !Resource {
	host := instance.host()
	id := host.core.get().api().create_surface(instance.id(), raw_window_handle, false)!
	return adopt_resource(host, .surface, id)
}

// BEGIN WGPU SOURCE COMMENTS new_renderer
// Source L181: Shared GPU context reference, used to coordinate device recovery across multiple windows.
// Source L289: Creates a new WgpuRenderer from raw window handles.
// Source L290:
// Source L291: The `gpu_context` is a shared reference that coordinates GPU context across
// Source L292: multiple windows. The first window to create a renderer will initialize the
// Source L293: context; subsequent windows will share it.
// Source L294:
// Source L295: # Safety
// Source L296: The caller must ensure that the window handle remains valid for the lifetime
// Source L297: of the returned renderer.
// Source L313: Fall back to the display handle already provided via InstanceDescriptor::display.
// Source L318: Use the existing context's instance if available, otherwise create a new one.
// Source L319: The surface must be created with the same instance that will be used for
// Source L320: adapter selection, otherwise wgpu will panic.
// Source L327: Safety: The caller guarantees that the window handle is valid for the
// Source L328: lifetime of this renderer. In practice, the RawWindow struct is created
// Source L329: from the native window handles and the surface is dropped before the window.
// END WGPU SOURCE COMMENTS
pub fn new_renderer(gpu_context GpuContext, window u64, config SurfaceOptions, compositor_gpu ?u64) !WgpuRenderer {
	host := gpu_context.slot.host()
	window_handle := host.core.get().api().window_handle(window) or { return error('Failed to get window handle: ${err}') }
	instance := context_instance(&gpu_context, window)
	surface := create_surface(&instance, window_handle) or { return error('Failed to create surface: ${err}') }
	context, configured := context_for_surface(&gpu_context, &instance, &surface, &config, compositor_gpu)!
	atlas := new_atlas(&context)
	return new_renderer_internal([gpu_context], &context, surface, config, configured, compositor_gpu, atlas, false)
}

pub fn new_renderer_from_canvas(context &WgpuContext, canvas u64, config SurfaceOptions) !WgpuRenderer {
	host := context.instance.host()
	id := host.core.get().api().create_surface(context.instance.id(), canvas, true) or { return error('Failed to create surface: ${err}') }
	return new_renderer_from_surface(context, adopt_resource(host, .surface, id), config)
}

pub fn new_renderer_from_surface(context &WgpuContext, surface Resource, config SurfaceOptions) !WgpuRenderer {
	atlas := new_atlas(context)
	return new_renderer_internal([], context, surface, config, false, none, atlas, true)
}

// BEGIN WGPU SOURCE COMMENTS new_renderer_internal
// Source L237: GPU resources of a windowed renderer. A surface is only ever configured against the
// Source L238: device that owns `core`, so it cannot outlive it: there is no surface-only state.
// Source L240: Frames can be drawn.
// Source L245: The native surface is gone (Android `TerminateWindow`, browser context loss) but
// Source L246: the device, pipelines, and atlas remain so `WgpuRenderer.replace_surface` can resume without
// Source L247: re-uploading cached textures.
// Source L249: Released by `WgpuRenderer.destroy`, or dropped for a device recovery that has not succeeded yet.
// Source L254: Shared GPU context for device recovery coordination (unused on WASM).
// Source L257: Compositor GPU hint for adapter selection (unused on WASM).
// Source L499: Adapter selection configures the surface with this same configuration when it
// Source L500: creates the context, so only configure it here when that did not happen.
// END WGPU SOURCE COMMENTS
pub fn new_renderer_internal(gpu_context []GpuContext, context &WgpuContext, surface Resource,
	config SurfaceOptions, configured bool, compositor_gpu ?u64, atlas Resource, browser bool) !WgpuRenderer {
	configuration, transparent, opaque := surface_configuration(&surface, context, &config)!
	if !configured {
		host := surface.host()
		host.core.get().api().configure_surface(surface.id(), context.device.id(), &configuration)
	}
	core := new_renderer_core(context, atlas.clone(), configuration.format, configuration.alpha_mode)
	return WgpuRenderer{
		context:                gpu_context
		compositor_gpu:         compositor_gpu
		state:                  .ready
		cores:                  [core]
		surfaces:               [surface]
		surface_config:         configuration
		atlas:                  atlas
		transparent_alpha_mode: transparent
		opaque_alpha_mode:      opaque
		max_texture_dimension:  context.limits.max_texture_dimension_2d
		device_errors:          context.errors.clone()
		browser:                browser
	}
}

// BEGIN WGPU SOURCE COMMENTS WgpuRenderer.update_drawable_size
// Source L1001: Records the new drawable size and reconfigures the surface when one is present.
// Source L1002: The size is kept even without GPU resources so that recovery restores it.
// END WGPU SOURCE COMMENTS
pub fn (mut renderer WgpuRenderer) update_drawable_size(size Size) {
	wgpu_renderer_update_drawable_size_impl(mut renderer, size)
}

// The pinned compiler omits implicit cleanup in imported method bodies.
// A free function retains the same borrows/moves and emits all ownership drops.
fn wgpu_renderer_update_drawable_size_impl(mut renderer WgpuRenderer, size Size) {
	width := u32(size.width)
	height := u32(size.height)
	if width == renderer.surface_config.width && height == renderer.surface_config.height { return }
	maximum := renderer.max_texture_dimension
	clamped_width := u32(min(width, maximum))
	clamped_height := u32(min(height, maximum))
	if width != clamped_width || height != clamped_height {
		renderer.atlas.log('warn', 'Requested surface size (${width}, ${height}) exceeds maximum texture dimension ${maximum}. Clamping to (${clamped_width}, ${clamped_height}). Window content may not fill the entire window.')
	}
	renderer.surface_config.width = u32(max(clamped_width, 1))
	renderer.surface_config.height = u32(max(clamped_height, 1))
	renderer.configure_if_ready()
}

fn (renderer &WgpuRenderer) configure_if_ready() {
	wgpu_renderer_configure_if_ready_impl(renderer)
}

// The pinned compiler omits implicit cleanup in imported method bodies.
// A free function retains the same borrows/moves and emits all ownership drops.
fn wgpu_renderer_configure_if_ready_impl(renderer &WgpuRenderer) {
	if renderer.state == .ready {
		host := renderer.surfaces[0].host()
		host.core.get().api().configure_surface(renderer.surfaces[0].id(), renderer.cores[0].res.device.id(), &renderer.surface_config)
	}
}

pub fn (mut renderer WgpuRenderer) set_subpixel_layout(is_bgr bool) {
	renderer.is_bgr = is_bgr
	if renderer.state != .released { renderer.cores[0].is_bgr = is_bgr }
}

pub fn (mut renderer WgpuRenderer) update_transparency(transparent bool) {
	wgpu_renderer_update_transparency_impl(mut renderer, transparent)
}

// The pinned compiler omits implicit cleanup in imported method bodies.
// A free function retains the same borrows/moves and emits all ownership drops.
fn wgpu_renderer_update_transparency_impl(mut renderer WgpuRenderer, transparent bool) {
	alpha := if transparent { renderer.transparent_alpha_mode } else { renderer.opaque_alpha_mode }
	if alpha == renderer.surface_config.alpha_mode { return }
	renderer.surface_config.alpha_mode = alpha
	if renderer.state == .released { return }
	renderer.cores[0].rebuild_pipelines(renderer.surface_config.format, alpha)
	renderer.configure_if_ready()
}

pub fn (renderer &WgpuRenderer) viewport_size() Size {
	return Size{ width: int(renderer.surface_config.width), height: int(renderer.surface_config.height) }
}

pub fn (renderer &WgpuRenderer) sprite_atlas() &Resource { return &renderer.atlas }

pub fn (renderer &WgpuRenderer) supports_dual_source_blending() bool {
	return renderer.state != .released && renderer.cores[0].dual_source_blending
}

// BEGIN WGPU SOURCE COMMENTS WgpuRenderer.gpu_specs
// Source L1073: Returns `none` once GPU resources have been released by `WgpuRenderer.destroy` or a pending
// Source L1074: device recovery.
// END WGPU SOURCE COMMENTS
pub fn (renderer &WgpuRenderer) gpu_specs() ?GpuSpecs {
	if renderer.state == .released { return none }
	info := &renderer.cores[0].adapter_info
	return GpuSpecs{ is_software_emulated: info.is_cpu, device_name: info.name.clone(), driver_name: info.driver.clone(), driver_info: info.driver_info.clone() }
}

pub fn (renderer &WgpuRenderer) max_texture_size() u32 { return renderer.max_texture_dimension }

// BEGIN WGPU SOURCE COMMENTS WgpuRenderer.draw
// Source L1101: Bail out early if the surface has been unconfigured (e.g. during
// Source L1102: Android background/rotation transitions).  Attempting to acquire
// Source L1103: a texture from an unconfigured surface can block indefinitely on
// Source L1104: some drivers (Adreno).
// Source L1119: TBD. Does retrying more actually help?
// Source L1135: Textures must be destroyed before the surface can be reconfigured.
// Source L1153: The acquired texture is the authority on frame dimensions; the surface
// Source L1154: configuration is only a request.
// END WGPU SOURCE COMMENTS
pub fn (mut renderer WgpuRenderer) draw(scene &Scene) bool {
	return wgpu_renderer_draw_impl(mut renderer, scene)
}

// The pinned compiler omits implicit cleanup in imported method bodies.
// A free function retains the same borrows/moves and emits all ownership drops.
fn wgpu_renderer_draw_impl(mut renderer WgpuRenderer, scene &Scene) bool {
	if renderer.browser && renderer.device_lost() {
		if renderer.state == .ready {
			renderer.atlas.log('error', 'Browser graphics context was lost; rendering has stopped. Reload the page to recover.')
			renderer.unconfigure_surface()
		}
		return false
	}
	if renderer.state != .ready { return false }
	host := renderer.atlas.host()
	mut observed := ?string(none)
	if previous := renderer.last_surface_error {
		observed = previous.clone()
		renderer.last_surface_error = none
	} else {
		observation := host.core.get().api().observe_error(renderer.device_errors.id(), renderer.observed_error_generation)
		renderer.observed_error_generation = observation.generation
		observed = observation.message
	}
	if message := observed {
		renderer.failed_frame_count++
		renderer.atlas.log('error', 'GPU error during frame (failure ${renderer.failed_frame_count} of 10): ${message}')
		if renderer.failed_frame_count > 10 {
			panic('Too many consecutive GPU errors. Last error: ${message}')
		} else if renderer.failed_frame_count > 5 {
			host.core.get().api().atlas_clear(renderer.atlas.id())
			renderer.redraw = true
			renderer.failed_frame_count = 0
			return false
		}
	} else {
		renderer.failed_frame_count = 0
	}
	frame_info := host.core.get().api().acquire_frame(renderer.surfaces[0].id())
	match frame_info.status {
		.success {}
		.suboptimal {
			mut frame := adopt_resource(host.clone(), .frame, frame_info.id)
			frame.drop()
			renderer.configure_if_ready()
			return false
		}
		.lost, .outdated {
			renderer.configure_if_ready()
			return false
		}
		.timeout, .occluded { return false }
		.validation {
			renderer.last_surface_error = 'Surface texture validation error'.to_owned()
			return false
		}
	}
	frame := adopt_resource(host.clone(), .frame, frame_info.id)
	view := texture_view(&renderer.cores[0].res.device, &frame)
	size := Size{ width: int(frame_info.width), height: int(frame_info.height) }
	renderer.cores[0].render_frame(scene, &view, size, [f64(0), 0, 0, 0]!) or {
		renderer.atlas.log('error', err.msg())
		return false
	}
	host.core.get().api().present(renderer.cores[0].res.queue.id(), frame.id())
	return true
}

// BEGIN WGPU SOURCE COMMENTS WgpuRenderer.unconfigure_surface
// Source L2072: Mark the surface as unconfigured so rendering is skipped until a new
// Source L2073: surface is provided via `WgpuRenderer.replace_surface`.
// Source L2074:
// Source L2075: This does **not** drop the renderer — the device, queue, atlas, and
// Source L2076: pipelines stay alive.  Use this when the native window is destroyed
// Source L2077: (e.g. Android `TerminateWindow`) but you intend to re-create the
// Source L2078: surface later without losing cached atlas textures.
// END WGPU SOURCE COMMENTS
pub fn (mut renderer WgpuRenderer) unconfigure_surface() {
	if renderer.state == .ready {
		renderer.surfaces.clear()
		renderer.state = .unconfigured
	}
}

// BEGIN WGPU SOURCE COMMENTS WgpuRenderer.replace_surface
// Source L2089: Replace the wgpu surface with a new one (e.g. after Android destroys
// Source L2090: and recreates the native window).  Keeps the device, queue, atlas, and
// Source L2091: all pipelines intact so cached `AtlasTextureId`s remain valid.
// Source L2092:
// Source L2093: The `instance` **must** be the same `Resource` of kind `.instance` that was used to
// Source L2094: create the adapter and device (i.e. from the `WgpuContext`).  Using a
// Source L2095: different instance will cause a "Device does not exist" panic because
// Source L2096: the wgpu device is bound to its originating instance.
// END WGPU SOURCE COMMENTS
pub fn (mut renderer WgpuRenderer) replace_surface(window u64, config SurfaceOptions, instance &Resource) ! {
	wgpu_renderer_replace_surface_impl(mut renderer, window, config, instance)!
}

// The pinned compiler omits implicit cleanup in imported method bodies.
// A free function retains the same borrows/moves and emits all ownership drops.
fn wgpu_renderer_replace_surface_impl(mut renderer WgpuRenderer, window u64, config SurfaceOptions, instance &Resource) ! {
	host := instance.host()
	window_handle := host.core.get().api().window_handle(window) or { return error('Failed to get window handle: ${err}') }
	surface := create_surface(instance, window_handle)!
	alpha := if config.transparent {
		renderer.transparent_alpha_mode
	} else {
		renderer.opaque_alpha_mode
	}
	changed := alpha != renderer.surface_config.alpha_mode
	renderer.surface_config.width = u32(max(u32(config.size.width), 1))
	renderer.surface_config.height = u32(max(u32(config.size.height), 1))
	renderer.surface_config.alpha_mode = alpha
	if mode := config.preferred_present_mode { renderer.surface_config.present_mode = mode }
	if renderer.state == .released {
		return error('Cannot replace the surface: GPU resources have been released')
	}
	renderer.surfaces.clear()
	renderer.state = .unconfigured
	if changed { renderer.cores[0].rebuild_pipelines(renderer.surface_config.format, alpha) }
	host.core.get().api().configure_surface(surface.id(), renderer.cores[0].res.device.id(), &renderer.surface_config)
	renderer.surfaces << surface
	renderer.state = .ready
}

// BEGIN WGPU SOURCE COMMENTS WgpuRenderer.destroy
// Source L2150: Release surface-bound GPU resources eagerly so the underlying native
// Source L2151: window can be destroyed before the renderer itself is dropped.
// END WGPU SOURCE COMMENTS
pub fn (mut renderer WgpuRenderer) destroy() {
	renderer.surfaces.clear()
	renderer.cores.clear()
	renderer.state = .released
}

// BEGIN WGPU SOURCE COMMENTS WgpuRenderer.device_lost
// Source L2155: Returns true if the GPU device was lost and recovery is needed.
// END WGPU SOURCE COMMENTS
pub fn (renderer &WgpuRenderer) device_lost() bool {
	return wgpu_renderer_device_lost_impl(renderer)
}

// The pinned compiler omits implicit cleanup in imported method bodies.
// A free function retains the same borrows/moves and emits all ownership drops.
fn wgpu_renderer_device_lost_impl(renderer &WgpuRenderer) bool {
	host := renderer.device_errors.host()
	return host.core.get().api().device_lost(renderer.device_errors.id())
}

// BEGIN WGPU SOURCE COMMENTS WgpuRenderer.needs_redraw
// Source L2160: Returns true if a redraw is needed because GPU state was cleared.
// Source L2161: Calling this method clears the flag.
// END WGPU SOURCE COMMENTS
pub fn (mut renderer WgpuRenderer) needs_redraw() bool {
	value := renderer.redraw
	renderer.redraw = false
	return value
}

// BEGIN WGPU SOURCE COMMENTS WgpuRenderer.recover
// Source L2166: Recovers from a lost GPU device by recreating the renderer with a new context.
// Source L2167:
// Source L2168: Call this after detecting `device_lost()` returns true.
// Source L2169:
// Source L2170: This method coordinates recovery across multiple windows:
// Source L2171: - The first window to call this will recreate the shared context
// Source L2172: - Subsequent windows will adopt the already-recovered context
// Source L2180: Check if another window already recovered the context
// Source L2202: Drop old resources to release shared device and queue Resource owners and GPU resources
// Source L2206: Wait briefly for the GPU driver to stabilize, then try to
// Source L2207: recreate the context without software renderers. If this fails
// Source L2208: the caller should request another frame and retry — the real GPU
// Source L2209: may need more time to come back (e.g. after suspend/resume).
// END WGPU SOURCE COMMENTS
pub fn (mut renderer WgpuRenderer) recover(window u64) ! {
	wgpu_renderer_recover_impl(mut renderer, window)!
}

// The pinned compiler omits implicit cleanup in imported method bodies.
// A free function retains the same borrows/moves and emits all ownership drops.
fn wgpu_renderer_recover_impl(mut renderer WgpuRenderer, window u64) ! {
	assert renderer.context.len == 1, 'recover requires gpu_context'
	shared_context := renderer.context[0].clone()
	host := shared_context.slot.host()
	mut needs_new := true
	if context := shared_context.current() {
		needs_new = host.core.get().api().device_lost(context.errors.id())
	}
	window_handle := host.core.get().api().window_handle(window) or { return error('Failed to get window handle: ${err}') }
	config := SurfaceOptions{
		size:                   renderer.viewport_size()
		transparent:            renderer.surface_config.alpha_mode != .opaque
		preferred_present_mode: renderer.surface_config.present_mode
	}
	mut surfaces := []Resource{}
	if needs_new {
		renderer.atlas.log('warn', 'GPU device lost, recreating context...')
		renderer.destroy()
		host.core.get().api().clear_context(shared_context.slot.id())
		host.core.get().api().sleep_millis(350)
		instance := adopt_resource(host.clone(), .instance, host.core.get().api().new_instance(window))
		surface := create_surface(&instance, window_handle)!
		snapshot := host.core.get().api().new_context(instance.id(), surface.id(), &config, renderer.compositor_gpu, true)!
		context := adopt_context(&host, snapshot)
		host.core.get().api().store_context(shared_context.slot.id(), context.ids())
		surfaces << surface
	} else {
		context := shared_context.current() or { return error('context should exist') }
		surfaces << create_surface(&context.instance, window_handle)!
	}
	context := shared_context.current() or { return error('context should exist') }
	renderer.destroy()
	host.core.get().api().atlas_device_lost(renderer.atlas.id(), context.ids())
	is_bgr := renderer.is_bgr
	surface := surfaces.pop()
	mut replacement := new_renderer_internal([shared_context], &context, surface, config, needs_new, renderer.compositor_gpu, renderer.atlas.clone(), false)!
	// pop() transfers each unique owner out of its temporary container. Arc
	// resources are explicitly retained until the temporary renderer is dropped.
	renderer.context = [replacement.context.pop()]
	renderer.compositor_gpu = replacement.compositor_gpu
	renderer.state = replacement.state
	renderer.surfaces = [replacement.surfaces.pop()]
	renderer.cores = [replacement.cores.pop()]
	renderer.surface_config = replacement.surface_config
	renderer.atlas = replacement.atlas.clone()
	renderer.transparent_alpha_mode = replacement.transparent_alpha_mode
	renderer.opaque_alpha_mode = replacement.opaque_alpha_mode
	renderer.max_texture_dimension = replacement.max_texture_dimension
	renderer.is_bgr = replacement.is_bgr
	renderer.failed_frame_count = replacement.failed_frame_count
	renderer.device_errors = replacement.device_errors.clone()
	renderer.observed_error_generation = replacement.observed_error_generation
	renderer.last_surface_error = none
	renderer.redraw = replacement.redraw
	renderer.browser = replacement.browser
	renderer.set_subpixel_layout(is_bgr)
	renderer.atlas.log('info', 'GPU recovery complete')
}

fn context_instance(context_slot &GpuContext, window u64) Resource {
	if context := context_slot.current() { return context.instance.clone() }
	host := context_slot.slot.host()
	return adopt_resource(host.clone(), .instance, host.core.get().api().new_instance(window))
}

fn context_for_surface(slot &GpuContext, instance &Resource, surface &Resource, config &SurfaceOptions, compositor_gpu ?u64) !(WgpuContext, bool) {
	host := slot.slot.host()
	if context := slot.current() {
		host.core.get().api().check_surface_compatible(context.ids(), surface.id())!
		return context, false
	}
	snapshot := host.core.get().api().new_context(instance.id(), surface.id(), config, compositor_gpu, false)!
	context := adopt_context(&host, snapshot)
	host.core.get().api().store_context(slot.slot.id(), context.ids())
	return context, true
}
