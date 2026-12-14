// SPDX-License-Identifier: Apache-2.0
module waylandclient

import encoding.utf8
import strconv
import strings

pub fn ime_cursor_rectangle_from(bounds Bounds) ImeCursorRectangle {
	return ImeCursorRectangle{ x: rust_f32_to_i32(bounds.origin.x), y: rust_f32_to_i32(bounds.origin.y), width: rust_f32_to_i32(bounds.width), height: rust_f32_to_i32(bounds.height) }
}

// Rust's f32 as i32 truncates finite fractions, saturates overflow, and maps NaN to zero.
fn rust_f32_to_i32(value f32) int {
	if value != value { return 0 }
	// 2^31 is the first f32 at or above i32::MAX; i32::MIN is exactly representable.
	if value >= f32(2147483648.0) { return 2147483647 }
	if value <= f32(-2147483648.0) { return -2147483648 }
	return int(value)
}

pub fn ime_sink_set_rectangle(host &Host, text_input &Native, x int, y int, width int, height int) ! {
	effect(host, Request{
		op:      .set_cursor_rectangle
		handles: [clone_native(text_input)]
		ints:    [
			i64(x),
			i64(y),
			i64(width),
			i64(height),
		]
	})!
}

pub fn ime_sink_commit(host &Host, text_input &Native) ! {
	protocol(host, text_input, .commit_ime)!
}

pub fn set_ime_cursor_rectangle(host &Host, text_input &Native, rectangle ImeCursorRectangle) ! {
	ime_sink_set_rectangle(host, text_input, rectangle.x, rectangle.y, rectangle.width, rectangle.height)!
}

pub fn update_ime_cursor_rectangle(host &Host, text_input &Native, mut cache ImeCache, bounds Bounds) ! {
	rectangle := ime_cursor_rectangle_from(bounds)
	if old := cache.value {
		if old == rectangle { return }
	}
	cache.value = rectangle
	set_ime_cursor_rectangle(host, text_input, rectangle)!
	ime_sink_commit(host, text_input)!
}

pub fn set_ime_cursor_rectangle_after_done(host &Host, text_input &Native, mut cache ImeCache, bounds Bounds, should_commit bool) ! {
	if should_commit {
		update_ime_cursor_rectangle(host, text_input, mut cache, bounds)!
	} else {
		set_ime_cursor_rectangle(host, text_input, ime_cursor_rectangle_from(bounds))!
	}
}

pub fn take_startup_activation_token_from_environment(host &Host) ![]string {
	req := Request{ op: .environment_get, texts: ['XDG_ACTIVATION_TOKEN'] }
	reply := host.call(&req)!
	effect(host, Request{ op: .environment_remove, texts: ['XDG_ACTIVATION_TOKEN'] })!
	if reply.texts.len > 0 && reply.texts[0].len > 0 { return reply.texts.clone() }
	return []string{}
}

fn parse_fd(text &string) ?int {
	if text.len == 0 { return none }
	start := if (*text)[0] == `+` || (*text)[0] == `-` { 1 } else { 0 }
	if text.len == start { return none }
	for c in (*text)[start..] { if c < `0` || c > `9` { return none } }
	n := strconv.parse_int(text, 10, 32) or { return none }
	if n < 0 { return none }
	return int(n)
}

pub fn take_wayland_socket_from_environment(host &Host) !NativeList {
	request := Request{ op: .environment_get, texts: ['WAYLAND_SOCKET'] }
	reply := host.call(&request)!
	if !reply.bool_value { return NativeList{} }
	effect(host, Request{ op: .environment_remove, texts: ['WAYLAND_SOCKET'] })!
	if reply.texts.len == 0 {
		host.log('ignoring WAYLAND_SOCKET: not a Unicode file descriptor')
		return NativeList{}
	}
	fd := parse_fd(&reply.texts[0]) or {
		host.log('ignoring WAYLAND_SOCKET=${reply.texts[0]}, which is not a file descriptor')
		return NativeList{}
	}
	flags_request := Request{ op: .fd_get_flags, ints: [i64(fd)] }
	flags_reply := host.call(&flags_request) or {
		host.log('ignoring WAYLAND_SOCKET=${fd}: ${err.msg()}')
		return NativeList{}
	}
	if flags_reply.ints.len == 0 || flags_reply.ints[0] == -1 {
		host.log('ignoring WAYLAND_SOCKET=${fd}: F_GETFD failed')
		return NativeList{}
	}
	// FD_CLOEXEC is supplied as the second integer; Unix platforms use bit 1.
	effect(host, Request{ op: .fd_set_flags, ints: [i64(fd), flags_reply.ints[0] | i64(1)] }) or {
		host.log('ignoring WAYLAND_SOCKET=${fd}: ${err.msg()}')
		return NativeList{}
	}
	return NativeList{ values: [call_handle(host, Request{ op: .inherit_socket, ints: [i64(fd)] })!] }
}

pub fn wayland_socket_path(environment &GraphicalEnvironment) !string {
	if environment.wayland_display.len == 0 || environment.wayland_display[0].len == 0 {
		return error('WAYLAND_DISPLAY is not set')
	}
	display := environment.wayland_display[0].clone()
	if display.starts_with('/') { return display }
	if environment.xdg_runtime_dir.len == 0 || environment.xdg_runtime_dir[0].len == 0 {
		return error('XDG_RUNTIME_DIR is not set')
	}
	runtime := environment.xdg_runtime_dir[0].clone()
	if runtime.ends_with('/') { return runtime + display }
	return runtime + '/' + display
}

pub fn wl_seat_version(version u32) !u32 {
	if version < 5 { return error('wl_seat below required version: ${version} < 5') }
	return if version > 9 { u32(9) } else { version }
}

pub fn wl_output_version(version u32) !u32 {
	if version < 2 { return error('wl_output below required version: ${version} < 2') }
	return if version > 4 { u32(4) } else { version }
}

pub fn in_progress_output_complete(value &InProgressOutput, id u64) Outputs {
	position := value.position or { return Outputs{} }
	if value.dimensions.len == 0 { return Outputs{} }
	dimensions := value.dimensions[0]
	return Outputs{ values: [Output{ id: id, name: value.name.clone(), scale: value.scale or { 1 }, bounds: Bounds{ origin: position, width: dimensions.x, height: dimensions.y }, subpixel: value.subpixel, refresh_interval_ns: value.refresh_interval_ns }] }
}

pub fn begin_uri_read(mut drag DragState) u64 {
	invalidate_uri_read(mut drag)
	return drag.uri_read_generation
}

pub fn invalidate_uri_read(mut drag DragState) { drag.uri_read_generation += u64(1) }

pub fn is_uri_read_current(drag &DragState, generation u64) bool {
	return drag.uri_read_generation == generation
}

pub fn file_drag_finish(host &Host, offer &Native) ! { protocol(host, offer, .finish)! }

pub fn file_drag_destroy(host &Host, offer &Native) ! { protocol(host, offer, .destroy)! }

pub fn drag_handle_leave(mut drag DragState, host &Host) !DragResult {
	invalidate_uri_read(mut drag)
	if drag.windows.len == 0 || drag.offers.len == 0 { return DragResult{} }
	window := clone_native(&drag.windows[0])
	file_drag_destroy(host, &drag.offers[0])!
	drag.offers.clear()
	drag.windows.clear()
	return DragResult{ windows: [window], input: Input{ kind: .file_exited } }
}

pub fn drag_handle_drop(mut drag DragState, host &Host) !DragResult {
	invalidate_uri_read(mut drag)
	if drag.windows.len == 0 || drag.offers.len == 0 { return DragResult{} }
	window := clone_native(&drag.windows[0])
	file_drag_finish(host, &drag.offers[0])!
	file_drag_destroy(host, &drag.offers[0])!
	drag.offers.clear()
	drag.windows.clear()
	return DragResult{ windows: [window], input: Input{ kind: .file_submit, position: drag.position } }
}

pub fn complete_uri_read(mut drag DragState, generation u64, offer Native, window Native, position Point, paths &[]string, host &Host) !DragResult {
	if !is_uri_read_current(drag, generation) {
		file_drag_destroy(host, &offer)!
		return DragResult{}
	}
	drag.offers = [clone_native(&offer)]
	drag.windows = [clone_native(&window)]
	drag.position = position
	return DragResult{ windows: [clone_native(&window)], input: Input{ kind: .file_entered, position: position, paths: paths.clone() } }
}

pub fn file_uri_list(paths &[]string, host &Host) !string {
	mut result := strings.new_builder(64)
	for path in *paths {
		request := Request{ op: .path_to_uri, texts: [path.clone()] }
		reply := host.call(&request)!
		if reply.texts.len > 0 {
			result.write_string(reply.texts[0])
			result.write_string('\r\n')
		}
	}
	return result.str()
}

fn parse_file_list(bytes &[]u8, host &Host) ![]string {
	view := utf8.view(bytes) or { return error('drag and drop pipe contains invalid UTF-8') }
	text := view.str()
	mut paths := []string{}
	// Rust str::lines strips CR only immediately before a terminating LF.
	mut start := 0
	for i, c in text.bytes() {
		if c != `\n` { continue }
		end := if i > start && text[i - 1] == `\r` { i - 1 } else { i }
		append_file_uri(text[start..end], mut paths, host)!
		start = i + 1
	}
	if start < text.len { append_file_uri(text[start..], mut paths, host)! }
	return paths
}

fn append_file_uri(line string, mut paths []string, host &Host) ! {
	request := Request{ op: .uri_to_path, texts: [line.clone()] }
	reply := host.call(&request)!
	if reply.texts.len > 0 {
		paths << reply.texts[0].clone()
	} else {
		host.log('Failed turn ${line} into a file path')
	}
}

pub fn linux_button_to_gpui(button u32) ?MouseButton {
	return match button {
		0x110 { MouseButton.left }
		0x111 { MouseButton.right }
		0x112 { MouseButton.middle }
		0x113, 0x116 { MouseButton.back }
		0x114, 0x115 { MouseButton.forward }
		else { none }
	}
}

fn update_serial(mut tracker SerialTracker, kind SerialKind, value u32, surfaces &[]Native) {
	tracker.values[int(kind)] = value
	if kind == .mouse_press || kind == .key_press {
		tracker.selection = value
		tracker.latest_surface = surfaces.clone()
	}
}

pub fn get_serial(client &Client, kind SerialKind) u32 {
	mut core := client.core.get()
	rlock core.storage {
		return core.storage.states[0].serial.values[int(kind)]
	}
}

pub fn activation_context(client &Client) !ActivationContexts {
	mut core := client.core.get()
	mut serial := ?u32(none)
	mut surfaces := []Native{}
	rlock core.storage {
		serial = core.storage.states[0].serial.selection
		surfaces = core.storage.states[0].serial.latest_surface.clone()
	}
	value := serial or { return ActivationContexts{} }
	if surfaces.len == 0 { return ActivationContexts{} }
	request := Request{ op: .native_alive, handles: surfaces.clone() }
	reply := core.host.call(&request)!
	if !reply.bool_value { return ActivationContexts{} }
	return ActivationContexts{ values: [ActivationContext{ serial: value, surfaces: surfaces.clone() }] }
}
