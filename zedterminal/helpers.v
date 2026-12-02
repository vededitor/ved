// SPDX-License-Identifier: GPL-3.0-or-later
module zedterminal

import math
import encoding.utf8

pub fn is_default_background_color(color Color) bool { return color.kind == .named && color.index == named_background }
pub fn is_app_chosen_exact_color(color Color) bool { return color.kind == .spec || (color.kind == .indexed && color.index >= 16 && color.index <= 255) }

fn next_up_f32(value f32) f32 {
	if math.is_nan(value) || value == f32(math.inf(1)) { return value }
	if value == 0 { return math.f32_from_bits(1) }
	bits := math.f32_bits(value)
	return math.f32_from_bits(if value > 0 { bits + 1 } else { bits - 1 })
}
fn dimension_count(size f32, cell f32) int {
	raw := math.floor(f64(next_up_f32(size / cell)))
	if math.is_nan(raw) || raw < 0 { return 0 }
	if raw >= 2147483647 { return 2147483647 }
	return int(raw)
}
pub fn (b TerminalBounds) num_lines() int { return dimension_count(b.bounds.height, b.line_height) }
pub fn (b TerminalBounds) num_columns() int { return dimension_count(b.bounds.width, b.cell_width) }
pub fn (b TerminalBounds) height() f32 { return b.bounds.height }
pub fn (b TerminalBounds) width() f32 { return b.bounds.width }
pub fn (b TerminalBounds) get_cell_width() f32 { return b.cell_width }
pub fn (b TerminalBounds) get_line_height() f32 { return b.line_height }
pub fn default_bounds() TerminalBounds { return TerminalBounds{} }
pub fn normalize_terminal_bounds(bounds TerminalBounds) TerminalBounds {
	return TerminalBounds{cell_width: bounds.cell_width, line_height: bounds.line_height, bounds: Bounds{origin: bounds.bounds.origin, width: f32_max(bounds.cell_width, bounds.width()), height: f32_max(bounds.line_height, bounds.height())}}
}
fn f32_max(a f32, b f32) f32 { return if a > b { a } else { b } }
fn min_int(a int, b int) int { return if a < b { a } else { b } }
fn max_int(a int, b int) int { return if a > b { a } else { b } }
fn clamp_int(x int, lo int, hi int) int { return max_int(lo, min_int(x, hi)) }

pub fn insert_zed_terminal_env(mut env map[string]string, version &string) {
	env['ZED_TERM'] = 'true'
	env['TERM_PROGRAM'] = 'zed'
	env['TERM'] = 'xterm-256color'
	env['COLORTERM'] = 'truecolor'
	env['TERM_PROGRAM_VERSION'] = version.clone()
}
pub fn (e &TerminalError) fmt_directory() string {
	if path := e.directory {
		if utf8.validate_str(path) { return path.clone() }
		return '<non-utf8 path> ' + lossy_utf8(&path)
	}
	return '<none specified>'
}
fn lossy_utf8(text &string) string {
	mut output := []u8{cap: text.len}
	mut i := 0
	for i < text.len {
		first := text[i]
		if first < 128 { output << first; i++; continue }
		count := if first >= 194 && first <= 223 { 2 } else if first >= 224 && first <= 239 { 3 } else if first >= 240 && first <= 244 { 4 } else { 0 }
		if count == 0 { output << [u8(239), 191, 189]; i++; continue }
		mut consumed := 1
		for consumed < count && i+consumed < text.len {
			next := text[i+consumed]
			if next < 128 || next > 191 { break }
			if consumed == 1 && ((first == 224 && next < 160) || (first == 237 && next >= 160) || (first == 240 && next < 144) || (first == 244 && next >= 144)) { break }
			consumed++
		}
		if consumed == count {
			for j in 0 .. count { output << text[i+j] }
		} else { output << [u8(239), 191, 189] }
		i += consumed
	}
	return output.bytestr()
}
pub fn (e &TerminalError) fmt_shell() string {
	program := copy_option_string(e.program) or { '<system defined shell>' }
	args := e.args.join(' ')
	if title := e.title_override { return program + ' ' + args + ' (' + title + ')' }
	return program + ' ' + args
}
pub fn (e &TerminalError) message() string {
	return 'Working directory: ' + e.fmt_directory() + ' Shell command: `' + e.fmt_shell() + '`, IOError: ' + e.source
}

pub fn init_command_startup_marker(marker_id u64) string { return '__zed_init_command_ready_' + marker_id.str() + '__' }
pub fn init_command_startup_marker_command(kind ShellKind, marker_id u64) string {
	// Split the marker so echoed command text cannot satisfy the handshake.
	id := marker_id.str()
	match kind {
		.powershell, .pwsh { return "Write-Output ('__zed_init_command_ready_' + '" + id + "' + '__')" }
		.cmd { return '<nul set /p zed_init_ready=__zed_init_command_ready_&echo ' + id + '__' }
		.nushell { return 'print $"__zed_init_command_ready_(' + id + ')__"' }
		else { return "printf '%s%s%s\\n' __zed_init_command_ready_ " + id + ' __' }
	}
}

pub fn convert_lf_to_crlf(bytes &[]u8, mut previous_byte_was_cr bool) []u8 {
	mut converted := []u8{cap: bytes.len}
	for byte in bytes {
		if byte == 10 && !previous_byte_was_cr { converted << u8(13) }
		converted << byte
		previous_byte_was_cr = byte == 13
	}
	return converted
}
pub fn normalize_path_command_name(command &string) ?string {
	trimmed := command.trim_space()
	if trimmed.len == 0 || trimmed.len > 64 || trimmed.starts_with('.') || trimmed.starts_with('-') || trimmed.contains('/') || trimmed.contains('\\') { return none }
	mut name := trimmed.to_lower_ascii()
	for suffix in ['.exe', '.cmd', '.bat', '.ps1'] {
		if name.ends_with(suffix) { name = name[..name.len-suffix.len].clone(); break }
	}
	if name.len == 0 { return none }
	for ch in name.bytes() {
		if !((ch >= 97 && ch <= 122) || (ch >= 48 && ch <= 57) || ch == 45 || ch == 95 || ch == 46) { return none }
	}
	return name
}
pub fn normalize_script_command_name(argument &string) ?string {
	mut path := argument.clone()
	$if windows { path = path.replace('\\', '/') }
	parts := path.trim_right('/').split('/')
	if parts.len == 0 { return none }
	name := parts[parts.len-1]
	mut stem := name.clone()
	if dot := name.last_index('.') {
		if dot > 0 { stem = name[..dot].clone() }
	}
	file_stem := normalize_path_command_name(&stem) or { return none }
	if file_stem != 'index' { return file_stem }
	if parts.len < 3 { return none }
	package := parts[parts.len-3].trim_string_right('-cli')
	return normalize_path_command_name(&package)
}
pub fn foreground_process_command_from_argv(argv &[]string) ?string {
	if argv.len == 0 { return none }
	command := normalize_path_command_name(&argv[0]) or { return none }
	if command !in ['node', 'python', 'python3', 'bun', 'deno'] { return command }
	for i in 1 .. argv.len {
		if script := normalize_script_command_name(&argv[i]) { return script }
	}
	return command
}
pub fn content_index_for_mouse(pos PixelPoint, bounds TerminalBounds) int {
	col := max_int(0, int(math.round(f64(pos.x / bounds.cell_width))))
	row := max_int(0, int(math.round(f64(pos.y / bounds.line_height))))
	return min_int(row, max_int(0, bounds.num_lines()-1)) * bounds.num_columns() + min_int(col, max_int(0, bounds.num_columns()-1))
}
pub fn rgb_for_index(index u8) Rgb {
	assert index >= 16 && index <= 231
	i := int(index) - 16
	return Rgb{r: u8(i/36), g: u8((i%36)/6), b: u8(i%6)}
}
pub fn rgba_color(red u8, green u8, blue u8) Hsla {
	r := f32(red) / 255
	g := f32(green) / 255
	b := f32(blue) / 255
	maximum := f32_max(r, f32_max(g, b))
	minimum := -f32_max(-r, f32_max(-g, -b))
	l := (maximum + minimum) / 2
	delta := maximum - minimum
	if delta == 0 { return Hsla{l: l} }
	s := delta / (1 - f32(math.abs(f64(2*l-1))))
	mut h := f32(0)
	if maximum == r { h = (g-b) / delta; if g < b { h += 6 } }
	else if maximum == g { h = (b-r)/delta + 2 }
	else { h = (r-g)/delta + 4 }
	return Hsla{h: h/6, s: s, l: l}
}
pub fn get_color_at_index(index int, host &Host) Hsla {
	if index >= 0 && index <= 15 { return host.theme[index] }
	if index >= 16 && index <= 231 {
		channels := rgb_for_index(u8(index))
		r := if channels.r == 0 { u8(0) } else { channels.r*40 + 55 }
		g := if channels.g == 0 { u8(0) } else { channels.g*40 + 55 }
		b := if channels.b == 0 { u8(0) } else { channels.b*40 + 55 }
		return rgba_color(r, g, b)
	}
	if index >= 232 && index <= 255 { value := u8((index-232)*10+8); return rgba_color(value, value, value) }
	if index >= 256 && index <= 267 { return host.theme[index] }
	if index == 268 { return host.theme[0] }
	return Hsla{}
}
fn hsla_rgb(c Hsla) Rgb {
	chroma := (1 - math.abs(f64(2*c.l - 1))) * f64(c.s)
	h := f64(c.h)*6
	x := chroma * (1 - math.abs(math.fmod(h, 2)-1))
	m := f64(c.l)-chroma/2
	mut r := f64(0); mut g := f64(0); mut b := f64(0)
	if h < 1 { r = chroma; g = x }
	else if h < 2 { r = x; g = chroma }
	else if h < 3 { g = chroma; b = x }
	else if h < 4 { g = x; b = chroma }
	else if h < 5 { r = x; b = chroma }
	else { r = chroma; b = x }
	return Rgb{r: u8(clamp_int(int((r+m)*255), 0, 255)), g: u8(clamp_int(int((g+m)*255), 0, 255)), b: u8(clamp_int(int((b+m)*255), 0, 255))}
}
fn truncate_and_trailoff(text &string, count int) string {
	chars := text.runes()
	if chars.len <= count { return text.clone() }
	return chars[..count].string() + '…'
}
pub fn task_summary(task &TaskState, status ?ExitStatus) (bool, string, string) {
	label := task.spawned_task.full_label.replace('\r\n', '\r').replace('\n', '\r')
	command := task.spawned_task.command_label.replace('\r\n', '\r').replace('\n', '\r')
	mut suffix := 'finished'
	mut success := false
	if exit := status {
		if code := exit.code {
			if code == 0 { success = true; suffix = 'finished successfully' }
			else { suffix = 'finished with exit code: ' + code.str() }
		} else if signal := exit.signal { suffix = 'terminated by signal: ' + signal.str() }
	}
	return success, '⏵ Task `' + label + '` ' + suffix, '⏵ Command: ' + command
}
pub fn (mut task TaskState) register_terminal_exit() { if task.status == .running { task.status = .unknown } }
pub fn (mut task TaskState) register_task_exit(error_code int) { task.status = .completed; task.success = error_code == 0 }
pub fn (e &BackendEvent) debug_text(host &Host) !string {
	return match e.kind {
		.mouse_cursor_dirty { 'MouseCursorDirty' }
		.title { 'Title(' + e.text + ')' }
		.reset_title { 'ResetTitle' }
		.clipboard_store { 'ClipboardStore(' + e.text + ')' }
		.clipboard_load { 'ClipboardLoad' }
		.color_request { 'ColorRequest(' + e.index.str() + ')' }
		.pty_write { 'PtyWrite(' + e.text + ')' }
		.text_area_size_request { 'TextAreaSizeRequest' }
		.cursor_blinking_change { 'CursorBlinkingChange' }
		.wakeup { 'Wakeup' }
		.bell { 'Bell' }
		.exit { 'Exit' }
		.child_exit {
			// ExitStatus's platform-specific Display is a standard process API.
			status := e.exit_status or { return error('ChildExit requires an exit status') }
			reply := host.call(NativeCall{kind: .format_exit_status, status: status})!
			formatted := reply.text or { return error('exit-status formatter returned no text') }
			'ChildExit(' + formatted + ')'
		}
	}
}
