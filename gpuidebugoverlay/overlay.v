// SPDX-License-Identifier: Apache-2.0
module gpuidebugoverlay

pub enum DebugFrameOverlayMode { hidden minimal full }
pub fn (mode DebugFrameOverlayMode) next() DebugFrameOverlayMode {
	return match mode { .hidden { .minimal } .minimal { .full } .full { .hidden } }
}
pub const max_samples = 1000
const glyph_width = 5
const char_advance = f32(6)
const line_advance = f32(9)
const panel_padding = f32(2)
const panel_margin = f32(4)
const cell_size = f32(2)

pub struct Duration implements Copy {
pub:
	seconds u64
	nanoseconds u32
}
pub fn duration_from_millis(ms u64) Duration { return Duration{seconds: ms / 1000, nanoseconds: u32(ms % 1000) * 1000000} }
pub fn duration_from_micros(us u64) Duration { return Duration{seconds: us / 1000000, nanoseconds: u32(us % 1000000) * 1000} }
fn compare_duration(a &Duration, b &Duration) int {
	if a.seconds != b.seconds { return if a.seconds < b.seconds { -1 } else { 1 } }
	return if a.nanoseconds < b.nanoseconds { -1 } else if a.nanoseconds > b.nanoseconds { 1 } else { 0 }
}
pub struct DebugFrameOverlay implements Owned {
mut:
	current_mode DebugFrameOverlayMode
	draw_durations []Duration
	total_frame_count u64
}
pub fn new_overlay() DebugFrameOverlay { return DebugFrameOverlay{} }
pub fn (overlay &DebugFrameOverlay) mode() DebugFrameOverlayMode { return overlay.current_mode }
pub fn (mut overlay DebugFrameOverlay) set_mode(mode DebugFrameOverlayMode) { overlay.current_mode = mode }
pub fn (mut overlay DebugFrameOverlay) reset_stats() { overlay.draw_durations.clear() }
pub fn (overlay &DebugFrameOverlay) is_enabled() bool { return overlay.current_mode != .hidden }
pub fn (overlay &DebugFrameOverlay) frame_count() u64 { return overlay.total_frame_count }
pub fn (overlay &DebugFrameOverlay) sample_count() int { return overlay.draw_durations.len }
pub fn (mut overlay DebugFrameOverlay) record_frame(duration Duration) {
	overlay.total_frame_count++
	if overlay.draw_durations.len >= max_samples { overlay.draw_durations.delete(0) }
	overlay.draw_durations << duration
}
pub fn (overlay &DebugFrameOverlay) paint(mut scene Scene, viewport_size Size, scale_factor f32) {
	if !overlay.is_enabled() { return }
	lines := overlay.lines()
	mut max_line_chars := 0
	for line in lines { if line.len > max_line_chars { max_line_chars = line.len } }
	cell := if cell_size * scale_factor > 1.0 { cell_size * scale_factor } else { f32(1) }
	panel_width := cell * (f32(max_line_chars) * char_advance + 2.0 * panel_padding)
	panel_height := cell * (f32(lines.len) * line_advance + 2.0 * panel_padding)
	viewport := Size{width: viewport_size.width * scale_factor, height: viewport_size.height * scale_factor}
	panel_left := viewport.width - panel_width - cell * panel_margin
	panel_top := cell * panel_margin
	mask := ContentMask{bounds: scaled_bounds(0, 0, viewport.width, viewport.height)}
	scene.insert_primitive(solid_quad(scaled_bounds(panel_left, panel_top, panel_width, panel_height), &mask, panel_color()))
	foreground := text_color()
	for line_index, line in lines {
		line_top := panel_top + cell * (panel_padding + f32(line_index) * line_advance)
		for char_index, character in line.runes() {
			rows := glyph(character) or { continue }
			glyph_left := panel_left + cell * (panel_padding + f32(char_index) * char_advance)
			for row_index, row in rows {
				row_top := line_top + cell * f32(row_index)
				mut column := 0
				for column < glyph_width {
					if row & (u8(1) << (glyph_width - 1 - column)) == 0 { column++; continue }
					run_start := column
					for column < glyph_width && row & (u8(1) << (glyph_width - 1 - column)) != 0 { column++ }
					scene.insert_primitive(solid_quad(scaled_bounds(glyph_left + cell * f32(run_start), row_top, cell * f32(column - run_start), cell), &mask, foreground))
				}
			}
		}
	}
}
pub fn (overlay &DebugFrameOverlay) lines() []string {
	current := if overlay.draw_durations.len > 0 { ?Duration(overlay.draw_durations.last()) } else { none }
	match overlay.current_mode {
		.hidden { return []string{} }
		.minimal { return [format_ms(current)] }
		.full {
			mut sorted := overlay.draw_durations.clone()
			sorted.sort_with_compare(compare_duration)
			count := if overlay.total_frame_count > 99999 { 'LOTS' } else { overlay.total_frame_count.str() }
			padding := ' '.repeat(5 - count.len)
			maximum := if sorted.len > 0 { ?Duration(sorted.last()) } else { none }
			return ['CUR ${format_ms(current)}', '1%  ${format_ms(percentile(&sorted, 99))}', '10% ${format_ms(percentile(&sorted, 90))}', 'MAX ${format_ms(maximum)}', 'FRAMES ${padding}${count}']
		}
	}
}
fn percentile(sorted &[]Duration, numerator int) ?Duration {
	if sorted.len == 0 { return none }
	return (*sorted)[(sorted.len - 1) * numerator / 100]
}
pub fn format_ms(duration ?Duration) string {
	if value := duration {
		ms := (f32(value.seconds) + f32(value.nanoseconds) / f32(1000000000)) * f32(1000)
		return '${ms:5.1f} MS'
	}
	return '   -- MS'
}
