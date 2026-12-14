// SPDX-License-Identifier: Apache-2.0
// Translation of crates/gpui/examples/image_loading.rs.
module imageloadingexample

import modules.gpui.gpuianimation
import modules.gpui.gpuiimage
import os
import sync.arc

pub const image_path = @VMODROOT + '/modules/gpui/imageloadingexample/image/app-icon.png'
pub const missing_path = "this/file/really/shouldn't/exist/or/won't/be/an/image/I/hope"

pub struct Assets {}

pub fn (_ Assets) load(path &string) ![]u8 {
	return os.read_bytes(path.clone())
}

pub fn (_ Assets) list(path &string) ![]string {
	entries := os.ls(path.clone())!
	mut paths := []string{cap: entries.len}
	for entry in entries {
		paths << os.join_path(path.clone(), entry.clone())
	}
	return paths
}

pub struct LoadImageParameters implements Copy {
pub:
	timeout_ms i64
	fail bool
}

// The request handle owns the background load. The host wakes this view on
// completion as well as at the requested deadlines, using a monotonic clock.
pub interface ImageHost {
mut:
	begin_load(path &string) gpuiimage.Handle
	poll_image(request &gpuiimage.Handle) gpuiimage.ImageResponse
	use_resource(path &string) gpuiimage.ImageResponse
	remove_resource(path &string)
	notify_after(delay_ms i64)
	log_error(message &string)
}

struct Request implements Owned {
	started_ms i64
mut:
	pending []gpuiimage.Handle
	result gpuiimage.ImageResponse
}

pub struct LoadImageWithParameters {}

fn (_ LoadImageWithParameters) load(parameters LoadImageParameters, now_ms i64, mut host ImageHost) Request {
	host.notify_after(parameters.timeout_ms)
	return Request{ started_ms: now_ms, pending: [host.begin_load(&image_path)] }
}

fn (mut request Request) poll(parameters LoadImageParameters, now_ms i64, mut host ImageHost) {
	if request.result.status != .pending || now_ms - request.started_ms < parameters.timeout_ms {
		return
	}
	if parameters.fail {
		message := 'Intentionally failed to load image'
		host.log_error(&message)
		request.result = gpuiimage.failed(gpuiimage.error_other('Failed to load image'))
	} else {
		request.result = host.poll_image(&request.pending[0])
	}
	if request.result.status != .pending { request.pending.clear() }
}

pub struct ImageLoadingExample implements Owned {
mut:
	requests map[string]Request
}

pub struct Placeholder {
pub:
	full_size bool = true
	flex_none bool = true
	padding_rem f32 = 0.125
	rounded_xs bool = true
	animation_id string
	animation ?gpuianimation.Animation
	text string
	centered bool
	small_text bool
	black_opacity f32
	border_px int
}

pub fn loading_element() Placeholder {
	animation := gpuianimation.new_animation(gpuianimation.duration_ns(3_000_000_000))
		.repeat().with_easing(gpuianimation.pulsating_between(0.04, 0.24))
	return Placeholder{ animation_id: 'loading-bg', animation: animation }
}

pub fn fallback_element() Placeholder {
	return Placeholder{ text: '?', centered: true, small_text: true, black_opacity: 0.5, border_px: 1 }
}

pub struct Tile implements Owned {
pub:
	id string
	size_rem f32 = 3
	border_px int = 1
	border_rgb u32 = 0xff0000
	status gpuiimage.LoadStatus
	image ?arc.Arc[gpuiimage.RenderImage]
	placeholder ?Placeholder
}

pub struct Panel implements Owned {
pub:
	size_px int = 300
	background_rgb u32 = 0xffffff
	centered_row bool = true
	tiles []Tile
}

fn (mut view ImageLoadingExample) tile(id string, parameters ?LoadImageParameters, now_ms i64, mut host ImageHost) Tile {
	if id !in view.requests {
		host.notify_after(gpuiimage.loading_delay_ms + 1)
		if params := parameters {
			view.requests[id] = LoadImageWithParameters{}.load(params, now_ms, mut host)
		} else {
			view.requests[id] = Request{ started_ms: now_ms }
		}
	}
	return view.requests[id].render_tile(id, parameters, now_ms, mut host)
}

fn (mut request Request) render_tile(id string, parameters ?LoadImageParameters, now_ms i64, mut host ImageHost) Tile {
	if params := parameters {
		request.poll(params, now_ms, mut host)
	} else if request.result.status == .pending {
		request.result = host.use_resource(&missing_path)
	}
	status := request.result.status
	match status {
		.ready {
			return Tile{ id: id, status: status, image: request.result.images[0].clone() }
		}
		.failed {
			return Tile{ id: id, status: status, placeholder: fallback_element() }
		}
		.pending {
			// Match the strict delay boundary in gpuiimage.Img.request_layout.
			if now_ms - request.started_ms > gpuiimage.loading_delay_ms {
				return Tile{ id: id, status: status, placeholder: loading_element() }
			}
			return Tile{ id: id, status: status }
		}
	}
}

pub fn (mut view ImageLoadingExample) render(now_ms i64, mut host ImageHost) Panel {
	fast := if gpuiimage.loading_delay_ms > 25 { gpuiimage.loading_delay_ms - 25 } else { i64(0) }
	return Panel{ tiles: [
		// Load within the 'loading delay', should not show loading fallback
		view.tile('image-1', LoadImageParameters{ timeout_ms: fast }, now_ms, mut host),
		// Load after a long delay
		view.tile('image-2', LoadImageParameters{ timeout_ms: 5000 }, now_ms, mut host),
		// Fail to load image after a long delay
		// Fail to load after a long delay
		view.tile('image-3', LoadImageParameters{ timeout_ms: 5000, fail: true }, now_ms, mut host),
		// Ensure that the normal image loader doesn't spam logs
		view.tile('image-4', none, now_ms, mut host),
	] }
}

pub fn (mut view ImageLoadingExample) click(id &string, mut host ImageHost) {
	if *id == 'image-4' { host.remove_resource(&missing_path) }
	view.requests.delete(*id)
}

pub interface ExampleHost {
mut:
	init_logger()
	web_init()
	install_assets(assets Assets)
	load_fonts() bool
	open_centered_window(width int, height int, view ImageLoadingExample) !
	activate(ignore_other_apps bool)
}

pub fn run_example(mut host ExampleHost) ! {
	host.install_assets(Assets{})
	if !host.load_fonts() { return }
	host.open_centered_window(300, 300, ImageLoadingExample{})!
	host.activate(false)
}

pub fn main_example(mut host ExampleHost) ! {
	host.init_logger()
	run_example(mut host)!
}

pub fn start(mut host ExampleHost) ! {
	host.web_init()
	run_example(mut host)!
}
