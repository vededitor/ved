// vtest vflags: -ownership
// SPDX-License-Identifier: Apache-2.0
module imageloadingexample

import modules.gpui.gpuiimage
import os
import sync.arc

#include "@VMODROOT/modules/gpui/gpuiimage/fixture.h"
fn C.ig_reset()
fn C.ig_inc(int)
fn C.ig_get(int) int

fn release(id u64) { C.ig_inc(int(id)) }

struct Host {
mut:
	loads int
	polls int
	resources int
	removed int
	errors int
	pending bool
	timers []i64
	events []string
	fonts bool = true
}

fn (mut h Host) begin_load(path &string) gpuiimage.Handle {
	assert *path == image_path
	h.loads++
	return gpuiimage.handle(u64(h.loads), release)
}

fn (mut h Host) poll_image(request &gpuiimage.Handle) gpuiimage.ImageResponse {
	h.polls++
	if h.pending { return gpuiimage.pending() }
	return gpuiimage.ready(arc.new(gpuiimage.RenderImage{ frames: [
		gpuiimage.Frame{ pixels: [u8(request.id())] },
	] }))
}

fn (mut h Host) use_resource(path &string) gpuiimage.ImageResponse {
	assert *path == missing_path
	h.resources++
	return gpuiimage.failed(gpuiimage.error_other('missing'))
}

fn (mut h Host) remove_resource(path &string) {
	assert *path == missing_path
	h.removed++
}

fn (mut h Host) notify_after(delay i64) { h.timers << delay }

fn (mut h Host) log_error(message &string) {
	assert *message == 'Intentionally failed to load image'
	h.errors++
}

fn test_asset_directory_and_icon() {
	assets := Assets{}
	dir := os.dir(image_path)
	assert image_path in assets.list(&dir)!
	bytes := assets.load(&image_path)!
	assert bytes[..8] == [u8(137), 80, 78, 71, 13, 10, 26, 10]
	if _ := assets.load(&missing_path) { assert false }
}

fn test_four_loaders_delay_animation_and_fallback() {
	C.ig_reset()
	mut host := Host{}
	mut view := ImageLoadingExample{}
	first := view.render(0, mut host)
	assert first.tiles.map(it.id) == ['image-1', 'image-2', 'image-3', 'image-4']
	assert first.tiles[0].placeholder == none
	assert first.tiles[3].placeholder?.text == '?'
	assert host.loads == 3 && host.polls == 0
	assert 175 in host.timers && 5000 in host.timers
	early := view.render(175, mut host)
	assert early.tiles[0].status == .ready
	assert early.tiles[0].placeholder == none
	assert C.ig_get(1) == 1
	boundary := view.render(200, mut host)
	assert boundary.tiles[1].placeholder == none
	late := view.render(201, mut host)
	assert late.tiles[1].placeholder?.animation_id == 'loading-bg'
	animation := late.tiles[2].placeholder?.animation?.clone()
	assert !animation.oneshot
	assert animation.easing.get().apply(0.25) > 0.239
	assert animation.easing.get().apply(0.75) < 0.041
	done := view.render(5000, mut host)
	assert done.tiles[1].image?.get().frames[0].pixels == [u8(2)]
	assert done.tiles[2].status == .failed
	assert done.tiles[2].placeholder?.black_opacity == 0.5
	view.render(6000, mut host)
	assert host.errors == 1 && host.resources == 1 && host.polls == 2
	assert C.ig_get(2) == 1 && C.ig_get(3) == 1
}

fn test_retry_pending_and_cached_images() {
	C.ig_reset()
	mut host := Host{ pending: true }
	mut view := ImageLoadingExample{}
	view.render(0, mut host)
	waiting := view.render(300, mut host)
	assert waiting.tiles[0].placeholder?.animation_id == 'loading-bg'
	host.pending = false
	ready := view.render(400, mut host)
	id := 'image-1'
	view.click(&id, mut host)
	slow := 'image-2'
	view.click(&slow, mut host)
	assert C.ig_get(2) == 1
	missing := 'image-4'
	view.click(&missing, mut host)
	retried := view.render(500, mut host)
	assert retried.tiles[0].placeholder == none
	assert retried.tiles[1].placeholder == none
	assert retried.tiles[2].placeholder?.animation_id == 'loading-bg'
	assert host.removed == 1 && host.resources == 2 && host.loads == 5
	assert ready.tiles[0].image?.get().frames[0].pixels == [u8(1)]
}

fn (mut h Host) init_logger() { h.events << 'logger' }
fn (mut h Host) web_init() { h.events << 'web' }
fn (mut h Host) install_assets(_ Assets) { h.events << 'assets' }
fn (mut h Host) load_fonts() bool { h.events << 'fonts'; return h.fonts }
fn (mut h Host) open_centered_window(width int, height int, _ ImageLoadingExample) ! {
	assert width == 300 && height == 300
	h.events << 'window'
}
fn (mut h Host) activate(ignore bool) { assert !ignore; h.events << 'activate' }

fn test_startup() {
	mut desktop := Host{}
	main_example(mut desktop)!
	assert desktop.events == ['logger', 'assets', 'fonts', 'window', 'activate']
	mut web := Host{ fonts: false }
	start(mut web)!
	assert web.events == ['web', 'assets', 'fonts']
}
