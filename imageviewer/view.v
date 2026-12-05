// SPDX-License-Identifier: GPL-3.0-or-later
module imageviewer

import math

pub fn (image &DisplayedImage) drop_atlas_entry(mut host Host) {
	host.drop_window_image(&image.render_image) or { host.log_error(err.msg()) }
}

pub fn (mut image DisplayedImage) release(mut host Host) {
	image.drop_atlas_entry(mut host)
	host.remove_asset(&image.source_image)
	image.source_image.release()
	image.render_image.release()
}

pub fn (view &ImageView) is_dragging() bool { return view.last_mouse_position != none }

pub fn (mut view ImageView) update_displayed_image(image &Entity, mut renders []Entity, mut host Host) {
	if view.pending_image.len > 0 {
		mut pending := view.pending_image.pop()
		if pending.id() != image.id() {
			host.remove_asset(&pending)
			pending.release()
		} else if renders.len == 0 {
			view.pending_image << pending
		} else {
			pending.release()
		}
	}
	if renders.len == 0 {
		if view.pending_image.len == 0 { view.pending_image << image.clone() }
		return
	}
	mut render_image := renders.pop()
	if view.displayed_image.len > 0 && view.displayed_image[0].render_image.id() == render_image.id() {
		render_image.release()
		return
	}
	if view.displayed_image.len > 0 {
		mut previous := view.displayed_image.pop()
		if previous.source_image.id() == image.id() {
			previous.drop_atlas_entry(mut host)
			previous.source_image.release()
			previous.render_image.release()
		} else {
			previous.release(mut host)
		}
	}
	view.displayed_image << DisplayedImage{ source_image: image.clone(), render_image: render_image }
}

pub fn new_image_view(identity &Entity, image_item Entity, project Entity, mut host Host) ImageView {
	// Start loading the image to render in the background to prevent the view
	// from flickering in most cases.
	mut snapshot := host.image_snapshot(&image_item)
	defer { snapshot.drop() }
	pending := snapshot.image.clone()
	mut started := host.get_render_image(&pending)
	_ = started.len
	started = []Entity{}
	host.subscribe_image(&image_item, ImageEventHandler{ target: identity.downgrade() })
	host.subscribe_git(&project, GitEventHandler{ target: identity.downgrade() })
	host.on_release(ReleaseHandler{ image_item: image_item.clone() })
	return ImageView{ identity: identity.downgrade(), image_item: image_item, project: project, focus: host.focus_handle(), image_size: snapshot.metadata, pending_image: [pending] }
}

pub fn (mut view ImageView) on_image_event(event ImageEvent, mut host Host) {
	match event {
		.metadata_updated, .file_handle_changed, .reloaded {
			mut snapshot := host.image_snapshot(&view.image_item)
			defer { snapshot.drop() }
			view.image_size = snapshot.metadata
			host.title_changed(&view.identity)
			host.notify(&view.identity)
		}
		.reload_needed {}
	}
}

pub fn (mut view ImageView) zoom_in(mut host Host) {
	view.set_zoom(view.zoom_level * zoom_step, none, mut host)
}

pub fn (mut view ImageView) zoom_out(mut host Host) {
	view.set_zoom(view.zoom_level / zoom_step, none, mut host)
}

pub fn (mut view ImageView) reset_zoom(mut host Host) {
	view.zoom_level = 1
	view.pan_offset = Point{}
	host.notify(&view.identity)
}

pub fn (mut view ImageView) fit_to_view(mut host Host) {
	if bounds := view.container_bounds {
		if dimensions := view.image_size {
			view.zoom_level = compute_fit_to_view_zoom(bounds, dimensions)
			view.pan_offset = Point{}
			host.notify(&view.identity)
		}
	}
}

pub fn compute_fit_to_view_zoom(bounds Bounds, dimensions ImageSize) f32 {
	return rust_min(rust_min(bounds.size.width / f32(dimensions.width), bounds.size.height / f32(dimensions.height)), 1)
}

pub fn (mut view ImageView) zoom_to_actual_size(mut host Host) {
	view.zoom_level = 1
	view.pan_offset = Point{}
	host.notify(&view.identity)
}

pub fn (mut view ImageView) reveal_in_file_manager(mut host Host) {
	mut snapshot := host.image_snapshot(&view.image_item)
	defer { snapshot.drop() }
	if snapshot.absolute_path.len > 0 {
		host.reveal_path(&view.project, &snapshot.absolute_path[0])
	}
}

fn clamp_zoom(zoom f32) f32 {
	return if zoom < min_zoom {
		min_zoom
	} else if zoom > max_zoom {
		max_zoom
	} else {
		zoom
	}
}

pub fn (mut view ImageView) set_zoom(zoom f32, center ?Point, mut host Host) {
	old := view.zoom_level
	view.zoom_level = clamp_zoom(zoom)
	if point := center {
		if bounds := view.container_bounds {
			relative := Point{ x: point.x - bounds.origin.x - bounds.size.width / 2, y: point.y - bounds.origin.y - bounds.size.height / 2 }
			offset := relative.minus(view.pan_offset)
			ratio := view.zoom_level / old
			view.pan_offset = view.pan_offset.plus(offset.times(1 - ratio))
		}
	}
	host.notify(&view.identity)
}

pub fn (mut view ImageView) handle_scroll_wheel(event ScrollEvent, mut host Host) {
	if event.control || event.platform {
		delta := event.delta.y * if event.lines { scroll_line_multiplier } else { f32(1) }
		amount := f32(math.abs(f64(delta))) * 0.01
		factor := if delta > 0 { 1 + amount } else { 1 / (1 + amount) }
		view.set_zoom(view.zoom_level * factor, event.position, mut host)
	} else {
		view.pan_offset = view.pan_offset.plus(event.delta.times(if event.lines {
			scroll_line_multiplier
		} else {
			f32(1)
		}))
		host.notify(&view.identity)
	}
}

pub fn (mut view ImageView) handle_mouse_down(event MouseEvent, mut host Host) {
	if event.button == .left || event.button == .middle {
		view.last_mouse_position = event.position
		host.notify(&view.identity)
	}
}

pub fn (mut view ImageView) handle_mouse_up(_ MouseEvent, mut host Host) {
	view.last_mouse_position = none
	host.notify(&view.identity)
}

pub fn (mut view ImageView) handle_mouse_move(event MouseEvent, mut host Host) {
	if view.is_dragging() {
		if last := view.last_mouse_position {
			view.pan_offset = view.pan_offset.plus(event.position.minus(last))
		}
		view.last_mouse_position = event.position
		host.notify(&view.identity)
	}
}

pub fn (mut view ImageView) handle_pinch(event PinchEvent, mut host Host) {
	view.set_zoom(view.zoom_level * (1 + event.delta), event.position, mut host)
}

pub fn (mutation ViewMutation) apply(mut view ImageView, mut host Host) {
	match mutation.action {
		.zoom_in { view.zoom_in(mut host) }
		.zoom_out { view.zoom_out(mut host) }
		.reset_zoom { view.reset_zoom(mut host) }
		.fit_to_view { view.fit_to_view(mut host) }
		.zoom_to_actual_size { view.zoom_to_actual_size(mut host) }
		.reveal_in_file_manager { view.reveal_in_file_manager(mut host) }
		.scroll { view.handle_scroll_wheel(mutation.scroll, mut host) }
		.pinch { view.handle_pinch(mutation.pinch, mut host) }
		.mouse_down_left, .mouse_down_middle { view.handle_mouse_down(mutation.mouse, mut host) }
		.mouse_up_left, .mouse_up_middle, .release_drag {
			view.handle_mouse_up(mutation.mouse, mut host)
		}
		.mouse_move { view.handle_mouse_move(mutation.mouse, mut host) }
		.set_zoom { view.set_zoom(mutation.zoom, none, mut host) }
	}
}

pub fn (binding &ViewBinding) handle(event ViewMutation, mut host Host) {
	if binding.mutation.action == .release_drag && !event.mouse.bubble { return }
	if binding.event == .mouse_down_right && event.mouse.button != .right { return }
	if binding.event in [.mouse_down_left, .mouse_up_left] && event.mouse.button != .left { return }
	if binding.event in [.mouse_down_middle, .mouse_up_middle] && event.mouse.button != .middle {
		return
	}
	mut target := binding.target.upgrade() or { return }
	defer { target.release() }
	host.mutate_view(&target, ViewMutation{ ...event, action: binding.mutation.action, zoom: if binding.mutation.action == .set_zoom {
		binding.mutation.zoom
	} else {
		event.zoom
	} })
}

pub fn (handler &ImageEventHandler) handle(mut view ImageView, event ImageEvent, mut host Host) {
	mut target := handler.target.upgrade() or { return }
	defer { target.release() }
	mut identity := view.identity.upgrade() or { return }
	defer { identity.release() }
	if target.id() == identity.id() { view.on_image_event(event, mut host) }
}

pub fn (handler &GitEventHandler) handle(event GitEvent, mut host Host) {
	mut target := handler.target.upgrade() or { return }
	defer { target.release() }
	if event == .diff_base_changed { host.title_changed(&handler.target) }
}

pub fn (handler &ReleaseHandler) run(mut host Host) {
	mut snapshot := host.image_snapshot(&handler.image_item)
	defer { snapshot.drop() }
	mut renders := host.get_render_image(&snapshot.image)
	if renders.len > 0 {
		mut render := renders.pop()
		host.drop_app_image(&render)
		render.release()
	}
	host.remove_asset(&snapshot.image)
}

fn rust_min(a f32, b f32) f32 {
	if math.is_nan(f64(a)) { return b }
	if math.is_nan(f64(b)) { return a }
	return if a < b { a } else { b }
}
