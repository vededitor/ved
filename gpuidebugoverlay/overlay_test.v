module gpuidebugoverlay

fn test_percentiles_and_decimal_alignment() {
	mut overlay := new_overlay()
	overlay.set_mode(.full)
	for ms in 1 .. 101 { overlay.record_frame(duration_from_millis(u64(ms))) }
	assert overlay.lines() == ['CUR 100.0 MS', '1%   99.0 MS', '10%  90.0 MS', 'MAX 100.0 MS', 'FRAMES   100']
}
fn test_reset_retains_count_and_restarts_samples() {
	mut overlay := new_overlay()
	overlay.set_mode(.full)
	for _ in 0 .. 10 { overlay.record_frame(duration_from_millis(10)) }
	overlay.reset_stats()
	assert overlay.lines()[0] == 'CUR    -- MS'
	assert overlay.lines()[3] == 'MAX    -- MS'
	assert overlay.lines()[4] == 'FRAMES    10'
	overlay.record_frame(duration_from_millis(20))
	assert overlay.lines()[0] == 'CUR  20.0 MS'
	assert overlay.frame_count() == 11
}
fn test_modes_record_hidden_frames_and_cycle() {
	mut overlay := new_overlay()
	assert overlay.mode() == .hidden
	assert !overlay.is_enabled()
	assert overlay.mode().next() == .minimal
	overlay.record_frame(duration_from_millis(10))
	assert overlay.lines().len == 0
	overlay.set_mode(overlay.mode().next())
	assert overlay.lines() == [' 10.0 MS']
	overlay.set_mode(overlay.mode().next())
	assert overlay.lines()[4] == 'FRAMES     1'
	overlay.set_mode(overlay.mode().next())
	assert overlay.mode() == .hidden
}
fn test_frame_count_saturates_display_and_samples_are_bounded() {
	mut overlay := new_overlay()
	overlay.set_mode(.full)
	for ms in 0 .. 1100 { overlay.record_frame(duration_from_millis(u64(ms))) }
	assert overlay.sample_count() == 1000
	assert overlay.draw_durations[0] == duration_from_millis(100)
	overlay.total_frame_count = 99999
	assert overlay.lines()[4] == 'FRAMES 99999'
	overlay.total_frame_count = 100000
	assert overlay.lines()[4] == 'FRAMES  LOTS'
}
fn test_all_readout_characters_have_glyphs() {
	mut overlay := new_overlay()
	overlay.set_mode(.full)
	mut lines := overlay.lines()
	for duration in [Duration{}, duration_from_micros(1), duration_from_micros(8333), duration_from_millis(123), duration_from_millis(2000)] {
		overlay.record_frame(duration)
		lines << overlay.lines()
	}
	overlay.total_frame_count = 100000
	lines << overlay.lines()
	for line in lines { for ch in line.runes() { assert ch == ` ` || glyph(ch) != none } }
	assert glyph(`?`) == none
	assert format_ms(none) == '   -- MS'
}
fn test_paint_uses_viewport_mask_and_merges_lit_runs() {
	mut overlay := new_overlay()
	mut scene := Scene{}
	overlay.paint(mut scene, Size{width: 800, height: 600}, 1)
	assert scene.quads.len == 0
	overlay.set_mode(.minimal)
	overlay.paint(mut scene, Size{width: 800, height: 600}, 0.25)
	assert scene.quads.len > 1
	assert scene.quads[0].bounds == Bounds{left: 144, top: 4, width: 52, height: 13}
	assert scene.quads[0].content_mask.bounds == Bounds{width: 200, height: 150}
	assert scene.quads[0].background == panel_color()
	mut merged := false
	for i in 1 .. scene.quads.len {
		quad := &scene.quads[i]
		assert quad.bounds.height == 1
		assert quad.background == text_color()
		assert quad.border_color.a == 0
		if quad.bounds.width > 1 { merged = true }
	}
	assert merged
}
