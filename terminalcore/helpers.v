// SPDX-License-Identifier: GPL-3.0-or-later
module terminalcore

import math
import encoding.utf8

pub const default_scroll_history_lines = 10000
pub const max_scroll_history_lines = 100000
pub const marker_search_lines = 64
pub const selection_drag_threshold = f64(2.0)

pub struct TerminalBounds {
pub:
	cell_width  f32
	line_height f32
	bounds      Bounds
}

pub fn TerminalBounds.new(line_height f32, cell_width f32, bounds Bounds) TerminalBounds {
	return TerminalBounds{ line_height: line_height, cell_width: cell_width, bounds: bounds }
}

// The next representable float avoids losing a row to N-epsilon rounding.
fn next_up(value f32) f32 {
	if math.is_nan(f64(value)) || value == f32(math.inf(1)) { return value }
	if value == 0 { return math.f32_from_bits(u32(1)) }
	value_bits := math.f32_bits(value)
	return math.f32_from_bits(if value > 0 { value_bits + 1 } else { value_bits - 1 })
}

// Translated terminal.rs:L775:C034
// Tolerance to prevent f32 precision from losing a row:
// Translated terminal.rs:L776:C035
// `N * line_height / line_height` can be N-epsilon, which floor()
// Translated terminal.rs:L777:C036
// would round down, pushing the first line into invisible scrollback.
pub fn (b TerminalBounds) num_lines() int {
	return int(math.max(0, math.floor(f64(next_up(b.bounds.height / b.line_height)))))
}

pub fn (b TerminalBounds) num_columns() int {
	return int(math.max(0, math.floor(f64(next_up(b.bounds.width / b.cell_width)))))
}

pub fn (b TerminalBounds) height() f32 { return b.bounds.height }

pub fn (b TerminalBounds) width() f32 { return b.bounds.width }

pub fn (b TerminalBounds) cell_width_value() f32 { return b.cell_width }

pub fn (b TerminalBounds) line_height_value() f32 { return b.line_height }

pub fn TerminalBounds.default() TerminalBounds {
	return TerminalBounds.new(5, 5, Bounds{ width: 500, height: 30 })
}

pub fn normalize_terminal_bounds(b TerminalBounds) TerminalBounds {
	return TerminalBounds{ cell_width: b.cell_width, line_height: b.line_height, bounds: Bounds{ origin: b.bounds.origin, width: f32(math.max(b.cell_width, b.width())), height: f32(math.max(b.line_height, b.height())) } }
}

// Translated terminal.rs:L647:C021
// Inserts Zed-specific environment variables for terminal sessions.
// Translated terminal.rs:L648:C022
// Used by both local terminals and remote terminals (via SSH).
pub fn insert_zed_terminal_env(mut env map[string]string, version &string) {
	env['ZED_TERM'] = 'true'
	env['TERM_PROGRAM'] = 'zed'
	env['TERM'] = 'xterm-256color'
	env['COLORTERM'] = 'truecolor'
	env['TERM_PROGRAM_VERSION'] = version.clone()
}

pub struct TerminalError implements IClone {
pub:
	directory      ?string
	program        ?string
	args           []string
	title_override ?string
	source         string
}

pub fn (e &TerminalError) fmt_directory() string {
	directory := e.directory or { return '<none specified>' }
	if utf8.validate_str(directory) { return directory.clone() }
	mut result := ''
	mut index := 0
	for index < directory.len {
		r, n := utf8.decode_rune_at(directory, index)
		result += r.str()
		index += if n > 0 { n } else { 1 }
	}
	return '<non-utf8 path> ' + result
}

pub fn (e &TerminalError) fmt_shell() string {
	program := e.program or { '<system defined shell>' }
	args := e.args.join(' ')
	if title := e.title_override { return '${program} ${args} (${title})' }
	return '${program} ${args}'
}

pub fn (e &TerminalError) str() string {
	return 'Working directory: ${e.fmt_directory()} Shell command: `${e.fmt_shell()}`, IOError: ${e.source}'
}

// Translated terminal.rs:L660:C023
// Upward flowing events, for changing the title and such
// Translated terminal.rs:L677:C024
// File system path, absolute or relative, existing or not.
// Translated terminal.rs:L678:C025
// Might have line and column number(s) attached as `file.rs:1:23`
// Translated terminal.rs:L680:C026
// Current working directory of the terminal
// Translated terminal.rs:L684:C027
// A string inside terminal, potentially useful as a URI that can be opened.
// Translated terminal.rs:L687:C028
// HTTP, git, etc. string determined by the `URL_REGEX` regex.
// Translated terminal.rs:L689:C029
// File system path, absolute or relative, existing or not.
// Translated terminal.rs:L690:C030
// Might have line and column number(s) attached as `file.rs:1:23`
// Translated terminal.rs:L698:C031
// FocusNextMatch,
// Translated terminal.rs:L705:C032
// Whether keep selection when copy
// Translated terminal.rs:L707:C033
// Vi mode events
pub fn (e &BackendEvent) str() string {
	return match e.kind {
		.mouse_cursor_dirty { 'MouseCursorDirty' }
		.title { 'Title(${e.text})' }
		.reset_title { 'ResetTitle' }
		.clipboard_store { 'ClipboardStore(${e.text})' }
		.clipboard_load { 'ClipboardLoad' }
		.color_request { 'ColorRequest(${e.index})' }
		.pty_write { 'PtyWrite(${e.text})' }
		.text_area_size_request { 'TextAreaSizeRequest' }
		.cursor_blinking_change { 'CursorBlinkingChange' }
		.wakeup { 'Wakeup' }
		.bell { 'Bell' }
		.exit { 'Exit' }
		.child_exit { 'ChildExit(${e.exit_status})' }
	}
}

// Translated terminal.rs:L883:C037
// https://github.com/alacritty/alacritty/blob/cb3a79dbf6472740daca8440d5166c1d4af5029e/extra/man/alacritty.5.scd?plain=1#L207-L213
pub fn init_command_startup_marker(id u64) string { return '__zed_init_command_ready_${id}__' }

// Translated terminal.rs:L897:C038
// Split the marker across the command so its echo can't satisfy the
// Translated terminal.rs:L898:C039
// handshake; only the command's output contains the contiguous marker.
pub fn init_command_startup_marker_command(kind ShellKind, id u64) string {
	// Split the marker so an echoed command can never satisfy the handshake.
	return match kind {
		.powershell, .pwsh { "Write-Output ('__zed_init_command_ready_' + '${id}' + '__')" }
		.cmd { '<nul set /p zed_init_ready=__zed_init_command_ready_&echo ${id}__' }
		.nushell { 'print $"__zed_init_command_ready_(${id})__"' }
		else { "printf '%s%s%s\\n' __zed_init_command_ready_ ${id} __" }
	}
}

pub struct LfState {
pub mut:
	previous_byte_was_cr bool
}

// Translated terminal.rs:L3355:C218
// Converts bare LFs into CRLFs so output captured from a pipe (rather than a
// Translated terminal.rs:L3356:C219
// PTY) wraps correctly in Alacritty. A PTY's line discipline performs this
// Translated terminal.rs:L3357:C220
// `ONLCR` translation for us; piped output (e.g. `ls` run outside a PTY) only
// Translated terminal.rs:L3358:C221
// emits `\n`, which moves Alacritty's cursor down without returning it to
// Translated terminal.rs:L3359:C222
// column zero and makes the rendered output look misaligned. Alacritty has no
// Translated terminal.rs:L3360:C223
// setting for this, so we insert a `\r` before each `\n` that lacks one.
pub fn convert_lf_to_crlf(bytes &[]u8, mut state LfState) []u8 {
	mut converted := []u8{cap: bytes.len}
	for i in 0 .. bytes.len {
		b := bytes[i]
		if b == `\n` && !state.previous_byte_was_cr { converted << `\r` }
		converted << b
		state.previous_byte_was_cr = b == `\r`
	}
	return converted
}

pub fn normalize_path_command_name(input &string) ?string {
	command := rust_trim(input)
	if command.len == 0 || command.len > 64 || command.starts_with('.') || command.starts_with('-') || command.contains('/') || command.contains('\\') {
		return none
	}
	mut normalized := command.to_lower_ascii()
	for suffix in ['.exe', '.cmd', '.bat', '.ps1'] {
		if normalized.ends_with(suffix) {
			normalized = normalized[..normalized.len - suffix.len]
			break
		}
	}
	if normalized.len == 0 { return none }
	for c in normalized.bytes() {
		if !((c >= `a` && c <= `z`) || (c >= `0` && c <= `9`) || c in [`-`, `_`, `.`]) {
			return none
		}
	}
	return normalized
}

// Rust Path follows the host platform, not the target shell's style.
pub fn normalize_script_command_name(argument &string) ?string {
	mut normalized := argument.clone()
	$if windows {
		normalized = normalized.replace('\\', '/')
	}
	parts := normalized.split('/').filter(it.len > 0 && it != '.')
	if parts.len == 0 { return none }
	filename := parts[parts.len - 1]
	stem := if dot := filename.last_index('.') {
		if dot == 0 { filename.clone() } else { filename[..dot] }
	} else {
		filename.clone()
	}
	command := normalize_path_command_name(&stem) or { return none }
	if command != 'index' { return command }
	if parts.len < 3 { return none }
	package := parts[parts.len - 3]
	name := if package.ends_with('-cli') { package[..package.len - 4] } else { package.clone() }
	return normalize_path_command_name(&name)
}

pub fn foreground_process_command_from_argv(argv &[]string) ?string {
	if argv.len == 0 { return none }
	first := argv[0].clone()
	command := normalize_path_command_name(&first) or { return none }
	if command !in ['node', 'python', 'python3', 'bun', 'deno'] { return command }
	for i in 1 .. argv.len {
		argument := argv[i].clone()
		if script := normalize_script_command_name(&argument) { return script }
	}
	return command
}

pub fn content_index_for_mouse(p PixelPoint, b &TerminalBounds) int {
	col := int(math.max(0, math.round(f64(p.x / b.cell_width))))
	row := int(math.max(0, math.round(f64(p.y / b.line_height))))
	return int_min(row, int_max(0, b.num_lines() - 1)) * b.num_columns() + int_min(col, int_max(0, b.num_columns() - 1))
}

fn int_min(a int, b int) int { return if a < b { a } else { b } }

fn int_max(a int, b int) int { return if a > b { a } else { b } }

// Translated terminal.rs:L3644:C245
// Generates the RGB channels in [0, 5] for a given index into the 6x6x6 ANSI color cube.
// Translated terminal.rs:L3645:C246
// Source comment separator retained.
// Translated terminal.rs:L3646:C247
// See: [8 bit ANSI color](https://en.wikipedia.org/wiki/ANSI_escape_code#8-bit).
// Translated terminal.rs:L3647:C248
// Source comment separator retained.
// Translated terminal.rs:L3648:C249
// Wikipedia gives a formula for calculating the index for a given color:
// Translated terminal.rs:L3649:C250
// Source comment separator retained.
// Translated terminal.rs:L3650:C251
// ```text
// Translated terminal.rs:L3651:C252
// index = 16 + 36 × r + 6 × g + b (0 ≤ r, g, b ≤ 5)
// Translated terminal.rs:L3652:C253
// ```
// Translated terminal.rs:L3653:C254
// Source comment separator retained.
// Translated terminal.rs:L3654:C255
// This function does the reverse, calculating the `r`, `g`, and `b` components from a given index.
pub fn rgb_for_index(index u8) (u8, u8, u8) {
	assert index >= 16 && index <= 231
	i := index - 16
	return (i - i % 36) / 36, ((i % 36) - (i % 6)) / 6, (i % 36) % 6
}

pub fn rgba_color(r u8, g u8, b u8) Hsla {
	rf := f32(r) / 255
	gf := f32(g) / 255
	bf := f32(b) / 255
	maxv := f32(math.max(rf, math.max(gf, bf)))
	minv := f32(math.min(rf, math.min(gf, bf)))
	l := (maxv + minv) / 2
	if maxv == minv { return Hsla{ l: l, a: 1 } }
	delta := maxv - minv
	s := if l > 0.5 { delta / (2 - maxv - minv) } else { delta / (maxv + minv) }
	mut h := if maxv == rf {
		(gf - bf) / delta + if gf < bf { f32(6) } else { f32(0) }
	} else if maxv == gf {
		(bf - rf) / delta + 2
	} else {
		(rf - gf) / delta + 4
	}
	h /= 6
	return Hsla{ h: h, s: s, l: l, a: 1 }
}

// Translated terminal.rs:L3584:C234
// Converts an 8 bit ANSI color to its GPUI equivalent.
// Translated terminal.rs:L3585:C235
// Accepts `usize` for compatibility with the `alacritty::Colors` interface,
// Translated terminal.rs:L3586:C236
// Other than that use case, should only be called with values in the `[0,255]` range
// Translated terminal.rs:L3591:C237
// 0-15 are the same as the named colors above
// Translated terminal.rs:L3608:C238
// 16-231 are a 6x6x6 RGB color cube, mapped to 0-255 using steps defined by XTerm.
// Translated terminal.rs:L3609:C239
// See: https://github.com/xterm-x11/xterm-snapshots/blob/master/256colres.pl
// Translated terminal.rs:L3618:C240
// 232-255 are a 24-step grayscale ramp from (8, 8, 8) to (238, 238, 238).
// Translated terminal.rs:L3620:C241
// Align index to 0..24
// Translated terminal.rs:L3624:C242
// For compatibility with the alacritty::Colors interface
// Translated terminal.rs:L3625:C243
// See: https://github.com/alacritty/alacritty/blob/master/alacritty_terminal/src/term/color.rs
// Translated terminal.rs:L3638:C244
// 'Dim Background', non-standard color
pub fn get_color_at_index(index int, theme &Theme) Hsla {
	if index >= 0 && index < 16 { return theme.ansi[index] }
	if index >= 16 && index <= 231 {
		r, g, b := rgb_for_index(u8(index))
		return rgba_color(if r == 0 { u8(0) } else { r * 40 + 55 }, if g == 0 {
			u8(0)
		} else {
			g * 40 + 55
		}, if b == 0 { u8(0) } else { b * 40 + 55 })
	}
	if index >= 232 && index <= 255 {
		v := u8((index - 232) * 10 + 8)
		return rgba_color(v, v, v)
	}
	if index >= 259 && index <= 266 { return theme.dim[index - 259] }
	return match index {
		256 { theme.foreground }
		257 { theme.background }
		258 { theme.cursor }
		267 { theme.bright_foreground }
		268 { theme.ansi[0] }
		else { Hsla{ a: 1 } }
	}
}

fn hsla_rgb(c Hsla) Rgb {
	a := c.s * f32(math.min(c.l, 1 - c.l))
	mut channels := []u8{cap: 3}
	for n in [f32(0), 8, 4] {
		k := f32(math.mod(f64(n + c.h * 12), 12))
		v := c.l - a * f32(math.max(f32(-1), math.min(k - 3, math.min(9 - k, f32(1)))))
		channels << u8(math.max(f32(0), math.min(f32(255), v * c.a * 255)))
	}
	return Rgb{ r: channels[0], g: channels[1], b: channels[2] }
}

fn truncate_label(text &string, max_chars int) string {
	runes := text.runes()
	if runes.len <= max_chars { return text.clone() }
	return runes[..max_chars].string() + '…'
}

fn rust_whitespace(r rune) bool {
	return r in [`\t`, `\n`, `\x0b`, `\x0c`, `\r`, ` `, rune(0x85), rune(0xa0), rune(0x1680),
		rune(0x2028), rune(0x2029), rune(0x202f), rune(0x205f), rune(0x3000)] || (r >= 0x2000 && r <= 0x200a)
}

fn rust_trim(text &string) string {
	runes := text.runes()
	mut first := 0
	mut last := runes.len
	for first < last && rust_whitespace(runes[first]) { first++ }
	for last > first && rust_whitespace(runes[last - 1]) { last-- }
	return runes[first..last].string()
}
