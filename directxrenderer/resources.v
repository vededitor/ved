// SPDX-License-Identifier: Apache-2.0
module directxrenderer

import sync.arc

fn new_renderer_devices(backend &arc.Arc[directxrenderer.Backend], source &DirectXDevices, disable_composition bool) !RendererDevices {
	mut dxgi := []arc.Arc[directxrenderer.NativeHandle]{}
	if !disable_composition {
		dxgi << native_handle(backend, NativeCall{ op: .cast_dxgi_device, target: source.device.get().id() }) or {
			return error('Creating DXGI device: ' + err.msg())
		}
	}
	annotation := native_optional(backend, NativeCall{ op: .cast_annotation, target: source.device_context.get().id() }) or { []arc.Arc[directxrenderer.NativeHandle]{} }
	context1 := native_optional(backend, NativeCall{ op: .cast_context1, target: source.device_context.get().id() }) or { []arc.Arc[directxrenderer.NativeHandle]{} }
	return RendererDevices{
		adapter:        source.adapter.clone()
		dxgi_factory:   source.dxgi_factory.clone()
		device:         source.device.clone()
		device_context: source.device_context.clone()
		dxgi_device:    dxgi
		annotation:     annotation
		context1:       context1
	}
}

fn create_swap_chain_for_composition(backend &arc.Arc[directxrenderer.Backend], factory &NativeHandle, device &NativeHandle, width u32, height u32) !arc.Arc[directxrenderer.NativeHandle] {
	desc := SwapChainDescriptor{ width: width, height: height, scaling: .stretch, alpha: .premultiplied }
	return native_handle(backend, NativeCall{ op: .create_swap_chain_composition, target: factory.id(), other: device.id(), swap_chain: desc })
}

fn create_swap_chain(backend &arc.Arc[directxrenderer.Backend], factory &NativeHandle, device &NativeHandle, hwnd u64, width u32, height u32) !arc.Arc[directxrenderer.NativeHandle] {
	desc := SwapChainDescriptor{ width: width, height: height, scaling: .none, alpha: .ignore }
	chain := native_handle(backend, NativeCall{ op: .create_swap_chain_window, target: factory.id(), other: device.id(), hwnd: hwnd, swap_chain: desc })!
	_ := native_call(backend, NativeCall{ op: .make_window_association, target: factory.id(), hwnd: hwnd, boolean: true })!
	return chain
}

fn create_render_target_and_its_view(backend &arc.Arc[directxrenderer.Backend], chain &NativeHandle, device &NativeHandle) !NativeViewPair {
	target := native_handle(backend, NativeCall{ op: .get_swap_chain_buffer, target: chain.id(), index: 0 })!
	view := native_optional(backend, NativeCall{ op: .create_render_target_view, target: device.id(), other: target.get().id() })!
	return NativeViewPair{ object: target, views: view }
}

fn create_depth_stencil_texture_and_view(backend &arc.Arc[directxrenderer.Backend], device &NativeHandle, width u32, height u32) !NativeViewPair {
	desc := TextureDescriptor{ width: width, height: height, bind_depth_stencil: true }
	texture := native_handle(backend, NativeCall{ op: .create_depth_texture, target: device.id(), texture: desc })!
	view := native_optional(backend, NativeCall{ op: .create_depth_view, target: device.id(), other: texture.get().id() })!
	return NativeViewPair{ object: texture, views: view }
}

fn set_viewport(backend &arc.Arc[directxrenderer.Backend], context &NativeHandle, width f32, height f32) !Viewport {
	viewport := Viewport{ width: width, height: height }
	_ := native_call(backend, NativeCall{ op: .set_viewport, target: context.id(), viewport: viewport })!
	return viewport
}

fn create_resources(backend &arc.Arc[directxrenderer.Backend], devices &RendererDevices, chain &NativeHandle, width u32, height u32) !TargetResources {
	target := create_render_target_and_its_view(backend, chain, devices.device.get())!
	defer { drop_owned(target) }
	depth := create_depth_stencil_texture_and_view(backend, devices.device.get(), width, height)!
	defer { drop_owned(depth) }
	viewport := set_viewport(backend, devices.device_context.get(), f32(width), f32(height))!
	return TargetResources{ render_target: target.object.clone(), render_target_view: retained_handles(&target.views), depth_texture: depth.object.clone(), depth_view: retained_handles(&depth.views), viewport: viewport }
}

fn set_rasterizer_state(backend &arc.Arc[directxrenderer.Backend], device &NativeHandle, context &NativeHandle) ! {
	state := native_handle(backend, NativeCall{ op: .create_rasterizer, target: device.id(), rasterizer: RasterizerDescriptor{} })!
	defer { drop_owned(state) }
	_ := native_call(backend, NativeCall{ op: .set_rasterizer, target: context.id(), other: state.get().id() })!
}

fn new_resources(backend &arc.Arc[directxrenderer.Backend], devices &RendererDevices, width u32, height u32, hwnd u64, disable_composition bool) !Resources {
	chain := if disable_composition {
		create_swap_chain(backend, devices.dxgi_factory.get(), devices.device.get(), hwnd, width, height)!
	} else {
		create_swap_chain_for_composition(backend, devices.dxgi_factory.get(), devices.device.get(), width, height)!
	}
	target := create_resources(backend, devices, chain.get(), width, height)!
	defer { drop_owned(target) }
	set_rasterizer_state(backend, devices.device.get(), devices.device_context.get())!
	return Resources{
		swap_chain:         chain
		render_target:      [target.render_target.clone()]
		render_target_view: retained_handles(&target.render_target_view)
		depth_texture:      target.depth_texture.clone()
		depth_view:         retained_handles(&target.depth_view)
		viewport:           target.viewport
	}
}

fn (mut resources Resources) recreate_resources(backend &arc.Arc[directxrenderer.Backend], devices &RendererDevices, width u32, height u32) ! {
	target := create_resources(backend, devices, resources.swap_chain.get(), width, height)!
	defer { drop_owned(target) }
	resources.render_target = [target.render_target.clone()]
	resources.render_target_view = retained_handles(&target.render_target_view)
	resources.depth_texture = target.depth_texture.clone()
	resources.depth_view = retained_handles(&target.depth_view)
	resources.viewport = target.viewport
}

fn get_comp_device(backend &arc.Arc[directxrenderer.Backend], dxgi &NativeHandle) !arc.Arc[directxrenderer.NativeHandle] {
	return native_handle(backend, NativeCall{ op: .create_composition_device, target: dxgi.id() })
}

fn new_composition(backend &arc.Arc[directxrenderer.Backend], dxgi &NativeHandle, hwnd u64) !DirectComposition {
	device := get_comp_device(backend, dxgi)!
	target := native_handle(backend, NativeCall{ op: .create_composition_target, target: device.get().id(), hwnd: hwnd, boolean: false })!
	visual := native_handle(backend, NativeCall{ op: .create_composition_visual, target: device.get().id() })!
	return DirectComposition{ device: device, target: target, visual: visual }
}

fn (composition &DirectComposition) set_swap_chain(backend &arc.Arc[directxrenderer.Backend], chain &NativeHandle) ! {
	_ := native_call(backend, NativeCall{ op: .composition_content, target: composition.visual.get().id(), other: chain.id() })!
	_ := native_call(backend, NativeCall{ op: .composition_root, target: composition.target.get().id(), other: composition.visual.get().id() })!
	_ := native_call(backend, NativeCall{ op: .composition_commit, target: composition.device.get().id() })!
}

fn new_globals(backend &arc.Arc[directxrenderer.Backend], device &NativeHandle) !GlobalElements {
	global := create_constant_buffer(backend, device, 48)!
	defer { drop_owned(global) }
	batch := create_constant_buffer(backend, device, 16)!
	defer { drop_owned(batch) }
	sampler := native_optional(backend, NativeCall{ op: .create_sampler, target: device.id(), sampler: SamplerDescriptor{} })!
	return GlobalElements{ global_params: retained_handles(&global), batch_params: retained_handles(&batch), sampler: sampler }
}

fn create_blend_state(backend &arc.Arc[directxrenderer.Backend], device &NativeHandle) !arc.Arc[directxrenderer.NativeHandle] {
	desc := BlendDescriptor{ enabled: true, source_rgb: .source_alpha, source_alpha: .one, destination_rgb: .inverse_source_alpha, destination_alpha: .inverse_source_alpha }
	return native_handle(backend, NativeCall{ op: .create_blend, target: device.id(), blend: desc })
}

fn create_opaque_blend_state(backend &arc.Arc[directxrenderer.Backend], device &NativeHandle) !arc.Arc[directxrenderer.NativeHandle] {
	desc := BlendDescriptor{ enabled: false, source_rgb: .one, source_alpha: .one, destination_rgb: .zero, destination_alpha: .zero }
	return native_handle(backend, NativeCall{ op: .create_blend, target: device.id(), blend: desc })
}

fn create_blend_state_for_subpixel_rendering(backend &arc.Arc[directxrenderer.Backend], device &NativeHandle) !arc.Arc[directxrenderer.NativeHandle] {
	desc := BlendDescriptor{ enabled: true, source_rgb: .source1_color, source_alpha: .one, destination_rgb: .inverse_source1_color, destination_alpha: .zero, write_mask: 7 }
	return native_handle(backend, NativeCall{ op: .create_blend, target: device.id(), blend: desc })
}

fn create_depth_stencil_state(backend &arc.Arc[directxrenderer.Backend], device &NativeHandle, write DepthWrite) !arc.Arc[directxrenderer.NativeHandle] {
	return native_handle(backend, NativeCall{ op: .create_depth_state, target: device.id(), depth: DepthDescriptor{ write: write } })
}
