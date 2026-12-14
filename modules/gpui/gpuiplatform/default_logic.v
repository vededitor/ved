// SPDX-License-Identifier: Apache-2.0
module gpuiplatform

import math
import time

pub fn default_platform_request_windowing(request WindowingRequest) Task[Unit] {
	return failed_task[Unit]('this platform cannot switch between headless and windowed modes')
}

pub fn default_platform_screen_capture_sources() Task[[]SharedService[ScreenCaptureSource]] {
	return failed_task[[]SharedService[ScreenCaptureSource]]('gpui was compiled without the screen-capture feature')
}

pub fn default_platform_update_jump_list(menus []MenuItem, entries [][]string) Task[[][]string] {
	return ready_task([][]string{})
}

pub fn default_platform_read_from_clipboard_async(platform &Platform) Task[ClipboardReadResult] {
	if item := platform.read_from_clipboard() {
		return ready_task(ClipboardReadResult{ items: [item] })
	}
	return ready_task(ClipboardReadResult{})
}

pub fn default_platform_write_credentials_if_not_exists(url &string, username &string, password &[]u8) Task[bool] {
	return failed_task[bool]('this platform does not support atomic credential writes')
}

pub fn default_platform_window_visual_viewport_bounds(window &PlatformWindow) Bounds {
	return Bounds{ size: window.content_size() }
}

pub fn default_platform_window_inner_window_bounds(window &PlatformWindow) WindowBounds {
	return window.window_bounds()
}

pub fn default_platform_display_visible_bounds(display &PlatformDisplay) Bounds {
	return display.bounds()
}

pub const default_window_size = Size{ width: 1536, height: 1095 }

pub fn default_platform_display_default_bounds(display &PlatformDisplay) Bounds {
	bounds := display.bounds()
	clipped := Size{ width: f32(math.min(default_window_size.width, bounds.size.width)), height: f32(math.min(default_window_size.height, bounds.size.height)) }
	return Bounds{ origin: Point{ x: bounds.origin.x + bounds.size.width / 2 - clipped.width / 2, y: bounds.origin.y + bounds.size.height / 2 - clipped.height / 2 }, size: clipped }
}

pub fn default_platform_dispatcher_dispatch_on_main_thread_when_idle(dispatcher &PlatformDispatcher, runnable RunnableVariant, timeout ?Duration) {
	dispatcher.dispatch_on_main_thread(runnable, .low)
}

pub fn default_platform_dispatcher_now() Instant {
	return Instant{ nanoseconds: u64(time.sys_mono_now()) }
}

pub fn default_platform_dispatcher_increase_timer_resolution() TimerResolutionGuard {
	return activity_guard_noop()
}

pub fn default_platform_dispatcher_prevent_app_nap(reason &string) ActivityGuard {
	return activity_guard_noop()
}

// Centered geometry is supplied by App's display selection service, preserving
// the requested display/primary fallback rather than inventing a display.
pub interface DisplayBoundsContext {
	centered_bounds(display_id ?DisplayId, size Size) Bounds
}

pub fn centered_window_bounds(display_id ?DisplayId, size Size, context &DisplayBoundsContext) WindowBounds {
	return WindowBounds{ bounds: context.centered_bounds(display_id, size) }
}
