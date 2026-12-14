// SPDX-License-Identifier: GPL-3.0-or-later
module replplainoutput

import sync
import sync.arc

pub struct Point implements Copy {
pub:
	x f32
	y f32
}

pub struct Bounds implements Copy {
pub:
	origin Point
	width  f32
	height f32
}

pub struct TerminalBounds implements Copy {
pub:
	cell_width  f32
	line_height f32
	bounds      Bounds
}

pub struct Window implements Copy {
pub:
	line_height f32
	rem_size    f32 = 16
}

pub struct Settings implements IClone {
pub:
	font_family         string
	font_features       []string
	font_fallbacks      []string
	font_weight         int = 400
	font_size_rem       f32 = 1
	terminal_background u32
	terminal_foreground u32
	max_lines           uint
	max_columns         uint
	cursor_shape        string
	alternate_scroll    bool
	minimum_contrast    f32
}

pub struct TextStyle implements IClone {
pub:
	font_family        string
	font_features      []string
	font_fallbacks     []string
	font_weight        int
	font_size_rem      f32
	line_height_pixels f32
	normal_font_style  bool = true
	normal_white_space bool = true
	background_color   ?u32
	color              u32
}

pub fn text_style(window &Window, settings &Settings) TextStyle {
	return TextStyle{ font_family: settings.font_family.clone(), font_features: settings.font_features.clone(), font_fallbacks: settings.font_fallbacks.clone(), font_weight: settings.font_weight, font_size_rem: settings.font_size_rem, line_height_pixels: window.line_height, background_color: settings.terminal_background, color: settings.terminal_foreground }
}

pub interface TextMetrics {
mut:
	advance(style &TextStyle, font_pixels f32, ch rune) ?f32
}

fn cell_width(style &TextStyle, window &Window, mut metrics TextMetrics) f32 {
	return metrics.advance(style, style.font_size_rem * window.rem_size, `w`) or { f32(0) }
}

pub fn terminal_size(window &Window, settings &Settings, mut metrics TextMetrics) TerminalBounds {
	style := text_style(window, settings)
	width := cell_width(&style, window, mut metrics)
	return TerminalBounds{width, window.line_height, Bounds{ width: f32(settings.max_columns) * width, height: f32(settings.max_lines) * window.line_height }}
}

pub fn max_width_for_columns(columns uint, window &Window, settings &Settings, mut metrics TextMetrics) ?f32 {
	if columns == 0 { return none }
	style := text_style(window, settings)
	return cell_width(&style, window, mut metrics) * f32(columns)
}

pub struct Lease implements Drop {
	id      u64
	release fn (u64) @[required]
}

pub fn (mut lease Lease) drop() { lease.release(lease.id) }

pub struct PaintItem {
pub:
	line           int
	native         arc.Arc[Lease]
	paint_callback fn (u64, Point, &TerminalBounds) ! @[required]
}

pub fn paint_item(line int, id u64, release fn (u64), paint fn (u64, Point, &TerminalBounds) !) PaintItem {
	return PaintItem{line, arc.new(Lease{id, release}), paint}
}

pub fn (item &PaintItem) paint(origin Point, bounds &TerminalBounds) ! {
	item.paint_callback(item.native.get().id, origin, bounds)!
}

pub struct Grid {
pub:
	rects       []PaintItem
	text_runs   []PaintItem
	block_rects []PaintItem
}

pub struct TerminalApi {
pub:
	write_output fn (u64, &[]u8) !                    @[required]
	get_content  fn (u64) !string                     @[required]
	layout_grid  fn (u64, int, &TextStyle, f32) !Grid @[required]
}

pub struct Terminal implements Drop {
	native arc.Arc[Lease]
	api    TerminalApi
}

pub fn terminal(id u64, release fn (u64), api TerminalApi) Terminal {
	return Terminal{arc.new(Lease{id, release}), api}
}

pub fn (terminal &Terminal) clone() Terminal {
	return Terminal{terminal.native.clone(), terminal.api}
}

pub fn (mut terminal Terminal) drop() { terminal.native.drop() }

pub struct DisplayConfiguration implements IClone {
pub:
	cursor_shape     string
	alternate_scroll bool
	display_only     bool = true
	history          uint
	local_path_style bool = true
	bounds           TerminalBounds
}

pub type Factory = fn (&DisplayConfiguration) !Terminal

pub fn unavailable_factory(_ &DisplayConfiguration) !Terminal {
	return error('terminal emulator/display subscription adapter unavailable')
}

pub struct UnavailableMetrics {}

pub fn (mut _ UnavailableMetrics) advance(_ &TextStyle, _ f32, _ rune) ?f32 { return none }

struct MutexOwner implements Drop {
	pointer &sync.Mutex = sync.new_mutex()
}

fn (owner &MutexOwner) lock() { owner.pointer.lock() }

fn (owner &MutexOwner) unlock() { owner.pointer.unlock() }

fn (mut owner MutexOwner) drop() {
	owner.pointer.destroy()
	unsafe { free(owner.pointer) }
}

struct BufferState {
	lock MutexOwner
mut:
	text string
}

pub struct BufferHandle implements IClone {
	state arc.Arc[BufferState]
}

pub fn (buffer &BufferHandle) text() string {
	state := buffer.state.get()
	state.lock.lock()
	defer { state.lock.unlock() }
	return state.text.clone()
}

pub fn (_ &BufferHandle) read_only() bool { return true }

pub fn (_ &BufferHandle) language() string { return 'Plain Text' }

fn (buffer &BufferHandle) append(text &string) {
	mut state := unsafe { buffer.state.get() }
	state.lock.lock()
	defer { state.lock.unlock() }
	state.text += *text
}

pub struct TerminalOutput implements Drop {
	terminal Terminal
mut:
	full_buffer []BufferHandle
}

pub fn (mut output TerminalOutput) drop() {
	output.terminal.drop()
	unsafe { output.full_buffer.free() }
}

pub fn new(window &Window, settings &Settings, mut metrics TextMetrics, factory Factory) !TerminalOutput {
	bounds := terminal_size(window, settings, mut metrics)
	configuration := DisplayConfiguration{ cursor_shape: settings.cursor_shape.clone(), alternate_scroll: settings.alternate_scroll, bounds: bounds }
	return TerminalOutput{ terminal: factory(&configuration)! }
}

pub fn from_text(text &string, window &Window, settings &Settings, mut metrics TextMetrics, factory Factory) !TerminalOutput {
	mut output := new(window, settings, mut metrics, factory)!
	output.append_text(text)!
	return output
}

pub fn (mut output TerminalOutput) append_text(text &string) ! {
	bytes := text.bytes()
	output.terminal.api.write_output(output.terminal.native.get().id, &bytes)!
	if output.full_buffer.len > 0 { output.full_buffer[0].append(text) }
}

pub fn (output &TerminalOutput) full_text() !string {
	return sanitize_terminal_text(output.terminal.api.get_content(output.terminal.native.get().id)!)
}

fn rust_whitespace(ch rune) bool {
	return (ch >= 9 && ch <= 13) || ch == 32 || ch == 0x85 || ch == 0xa0 || ch == 0x1680 || (ch >= 0x2000 && ch <= 0x200a) || ch == 0x2028 || ch == 0x2029 || ch == 0x202f || ch == 0x205f || ch == 0x3000
}

pub fn sanitize_line(line &string) ?string {
	cleaned := line.replace('\x00', '').replace('\r', '')
	mut whitespace := true
	for ch in cleaned.runes() {
		if !rust_whitespace(ch) {
			whitespace = false
			break
		}
	}
	if whitespace { return none }
	mut end := cleaned.len
	for end > 0 && (cleaned[end - 1] == ` ` || cleaned[end - 1] == `\t`) { end-- }
	return cleaned[..end].clone()
}

struct TextOwner implements Drop {
mut:
	text string
}

fn (mut owner TextOwner) drop() {
	unsafe { owner.text.free() }
}

pub fn sanitize_terminal_text(text string) string {
	mut owner := TextOwner{ text: text }
	defer { owner.drop() }
	mut lines := []string{}
	for line in owner.text.split('\n') { if clean := sanitize_line(&line) { lines << clean } }
	if lines.len == 0 { return ''.to_owned() }
	return lines.join('\n') + '\n'
}

pub struct Canvas implements Drop {
	terminal Terminal
	grid     Grid
pub:
	height      f32
	cell_width  f32
	line_height f32
}

pub fn (mut canvas Canvas) drop() {
	canvas.terminal.drop()
	unsafe {
		canvas.grid.rects.free()
		canvas.grid.text_runs.free()
		canvas.grid.block_rects.free()
	}
}

pub fn (output &TerminalOutput) render(window &Window, settings &Settings, mut metrics TextMetrics) !Canvas {
	mut retained := output.terminal.clone()
	defer { retained.drop() }
	style := text_style(window, settings)
	grid := retained.api.layout_grid(retained.native.get().id, 0, &style, settings.minimum_contrast)!
	mut has_line := false
	mut last_line := 0
	for i in 0 .. grid.text_runs.len {
		line := grid.text_runs[i].line
		if !has_line || line > last_line {
			last_line = line
			has_line = true
		}
	}
	for i in 0 .. grid.block_rects.len {
		line := grid.block_rects[i].line
		if !has_line || line > last_line {
			last_line = line
			has_line = true
		}
	}
	height := f32(last_line + 1) * style.line_height_pixels
	width := cell_width(&style, window, mut metrics)
	return Canvas{ terminal: retained.clone(), grid: grid, height: height, cell_width: width, line_height: style.line_height_pixels }
}

pub fn (canvas &Canvas) paint(bounds Bounds) ! {
	terminal_bounds := TerminalBounds{canvas.cell_width, canvas.line_height, bounds}
	for i in 0 .. canvas.grid.rects.len {
		canvas.grid.rects[i].paint(bounds.origin, &terminal_bounds)!
	}
	for i in 0 .. canvas.grid.text_runs.len {
		canvas.grid.text_runs[i].paint(bounds.origin, &terminal_bounds)!
	}
	for i in 0 .. canvas.grid.block_rects.len {
		canvas.grid.block_rects[i].paint(bounds.origin, &terminal_bounds)!
	}
}

pub struct ClipboardItem {
pub:
	text string
}

pub fn (output &TerminalOutput) clipboard_content() !ClipboardItem {
	return ClipboardItem{output.full_text()!}
}

pub fn (_ &TerminalOutput) has_clipboard_content() bool { return true }

pub fn (_ &TerminalOutput) has_buffer_content() bool { return true }

pub fn (mut output TerminalOutput) buffer_content() !BufferHandle {
	if output.full_buffer.len > 0 { return output.full_buffer[0].clone() }
	buffer := BufferHandle{arc.new(BufferState{ text: output.full_text()! })}
	output.full_buffer << buffer.clone()
	return buffer
}
