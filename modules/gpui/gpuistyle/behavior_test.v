module gpuistyle

import math
import sync.arc
import modules.gpui.gpuiscene
import modules.gpui.gpuitaffy

fn test_object_fit_all_modes() {
	b := Bounds{10, 20, 100, 100}
	assert ObjectFit.fill.get_bounds(b, Size{200, 100}) == b
	assert ObjectFit.contain.get_bounds(b, Size{200, 100}) == Bounds{10, 45, 100, 50}
	assert ObjectFit.cover.get_bounds(b, Size{200, 100}) == Bounds{-40, 20, 200, 100}
	assert ObjectFit.scale_down.get_bounds(b, Size{20, 10}) == Bounds{50, 65, 20, 10}
	assert ObjectFit.scale_down.get_bounds(b, Size{200, 100}) == Bounds{10, 45, 100, 50}
	assert ObjectFit.none.get_bounds(b, Size{200, 100}) == Bounds{10, 20, 200, 100}
}

fn test_box_shadow_consuming_builders() {
	shadow := new_box_shadow(1, 2, Hsla{ a: 1 }).with_blur_radius(3).with_spread_radius(4).with_inset()
	assert shadow.offset == Point{1, 2}
	assert shadow.blur_radius == 3 && shadow.spread_radius == 4 && shadow.inset
}

fn test_text_style_highlight_and_shared_font() {
	base := default_text_style()
	font := base.font()
	assert arc.ptr_eq(&font.family.storage, &base.font_family.storage)
	assert base.line_height_in_pixels(16) == 26
	highlight := HighlightStyle{ color: Hsla{ h: 0, s: 1, l: 0.5, a: 1 }, font_weight: 700, font_style: .italic, fade_out: 0.25, background_color: Hsla{ a: 0.1 }, underline: UnderlineStyle{ thickness: 2 }, strikethrough: StrikethroughStyle{ thickness: 1 } }
	styled := base.highlight(highlight)
	assert styled.font_weight == 700 && styled.font_style == .italic
	assert styled.color.a == 0.75
	assert (styled.underline or { panic('underline') }).thickness == 2
	run := styled.to_run(12)
	assert run.len == 12 && run.font.weight == 700
	copy := styled.clone()
	assert arc.ptr_eq(&copy.font_family.storage, &styled.font_family.storage)
	assert highlight_from_text_style_ref(&copy).font_weight == ?int(700)
}

fn test_highlight_blending_and_fade_clamp() {
	a := HighlightStyle{ font_weight: 400, fade_out: 0.5, color: Hsla{ a: 1 } }
	b := HighlightStyle{ font_weight: 700, fade_out: 1, color: Hsla{ h: 0, s: 1, l: 0.5, a: 1 } }
	c := a.highlight(b)
	assert c.font_weight == ?int(700)
	assert c.fade_out == ?f32(1)
	assert (c.color or { panic('color') }).l == 0.5
	assert HighlightStyle{}.highlight(HighlightStyle{ fade_out: 0.2 }).fade_out == ?f32(0.2)
}

fn test_combine_highlights_splits_gaps_and_overlap() {
	mut iterator := combine_highlights([
		HighlightRange{IndexRange{1, 4}, HighlightStyle{ font_weight: 700 }},
		HighlightRange{IndexRange{8, 8}, HighlightStyle{ font_style: .italic }},
	], [HighlightRange{IndexRange{3, 6}, HighlightStyle{ font_style: .italic }}])
	a := iterator.next() or { panic('a') }
	b := iterator.next() or { panic('b') }
	c := iterator.next() or { panic('c') }
	assert a.range == IndexRange{1, 3} && a.style.font_weight == ?int(700)
	assert b.range == IndexRange{3, 4} && b.style.font_weight == ?int(700) && b.style.font_style == ?FontStyle(.italic)
	assert c.range == IndexRange{4, 6} && c.style.font_weight == none
	assert iterator.next() == none
}

fn test_overflow_masks_match_axis_specific_border_rule() {
	mut style := default_style()
	b := Bounds{10, 20, 100, 200}
	assert style.overflow_mask(b, 16) == none
	style.border_color = Hsla{ a: 1 }
	style.border_widths = LengthEdges{pixels(1), pixels(2), pixels(3), pixels(4)}
	style.overflow = OverflowAxes{.hidden, .hidden}
	assert (style.overflow_mask(b, 16) or { panic('mask') }).bounds == gpuiscene.Bounds{14, 21, 94, 196}
	style.overflow = OverflowAxes{.visible, .hidden}
	assert (style.overflow_mask(b, 16) or { panic('mask') }).bounds == gpuiscene.Bounds{14, 20, 94, 200}
	style.overflow = OverflowAxes{.hidden, .visible}
	assert (style.overflow_mask(b, 16) or { panic('mask') }).bounds == gpuiscene.Bounds{10, 21, 100, 196}
	assert style.is_border_visible()
}

struct Recorder {
mut:
	events []string
	debug  bool
	quads  []PaintQuad
}

fn (_ &Recorder) rem_size() f32 { return 16 }

fn (host &Recorder) has_debug_below() bool { return host.debug }

fn (mut host Recorder) set_debug_below(value bool) {
	host.debug = value
	host.events << if value { 'debug-on' } else { 'debug-off' }
}

fn (mut host Recorder) paint_outline(_ Bounds) { host.events << 'outline' }

fn (mut host Recorder) paint_drop_shadows(_ Bounds, _ gpuiscene.Corners, _ &[]BoxShadow) {
	host.events << 'drop'
}

fn (mut host Recorder) paint_inset_shadows(_ Bounds, _ gpuiscene.Corners, _ &[]BoxShadow) {
	host.events << 'inset'
}

fn (mut host Recorder) paint_quad(quad PaintQuad) {
	host.events << 'quad'
	host.quads << quad
}

struct ContinuePaint {}

fn (_ &ContinuePaint) run(mut host PaintHost) { host.paint_outline(Bounds{}) }

fn test_style_paints_shadow_background_content_border_in_order() {
	style := Style{ background: fill_from_hsla(Hsla{ a: 1 }), border_color: Hsla{ a: 1 }, border_widths: LengthEdges{ top: pixels(1) } }
	mut host := Recorder{}
	style.paint(Bounds{0, 0, 100, 50}, mut host, ContinuePaint{})
	assert host.events == ['drop', 'quad', 'inset', 'outline', 'quad']
	assert host.quads[0].border_color.a == 0
	assert host.quads[1].background.solid.a == 0
	assert host.quads[1].border_widths.top == 1
	assert style.has_opaque_background()
}

fn test_debug_scope_and_text_refinement_borrow() {
	mut style := Style{ debug_below: true }
	assert style.text_style() == none
	style.text.font_weight = 700
	text := style.text_style() or {panic('text')}
	assert text.font_weight == ?int(700)
	mut host := Recorder{}
	style.paint(Bounds{}, mut host, ContinuePaint{})
	$if !prod {
		assert host.events == ['debug-on', 'outline', 'drop', 'inset', 'outline', 'debug-off']
	}
	assert !host.debug
}

fn test_grid_location_mut_initializes_once() {
	mut refinement := StyleRefinement{}
	mut location := refinement.grid_location_mut()
	location.row = gpuitaffy.GridLine{ start: gpuitaffy.GridPlacement{ kind: .line, value: 3 } }
	assert refinement.grid_location_mut().row.start.value == 3
	assert refinement.style().grid_location.len == 1
}

struct HashWords {
mut:
	words []u64
}

fn (mut sink HashWords) write_u32(value u32) { sink.words << u64(value) }

fn (mut sink HashWords) write_u64(value u64) { sink.words << value }

fn test_hash_preserves_fade_ieee_bits() {
	mut sink := HashWords{}
	HighlightStyle{ fade_out: 0.25 }.hash(mut sink)
	assert sink.words.last() == u64(math.f32_bits(0.25))
	mut absent := HashWords{}
	HighlightStyle{}.hash(mut absent)
	assert absent.words.last() == 0
}

fn test_color_and_layout_conversions() {
	red := rgba_to_hsla(Rgba{1, 0, 0, 1})
	assert red == Hsla{0, 1, 0.5, 1}
	rgb := hsla_to_rgba(red)
	assert math.abs(rgb.r-1)<0.00001 && math.abs(rgb.g)<0.00001 && math.abs(rgb.b)<0.00001 && rgb.a==1
	assert fill_from_rgba(Rgba{1, 0, 0, 1}).background.solid == red
	assert to_taffy_align_items(.baseline) == .baseline
	assert to_taffy_align_content(.space_around) == .space_around
	assert to_taffy_display(.block) == .block
	assert to_taffy_flex_wrap(.wrap_reverse) == .wrap_reverse
	assert to_taffy_flex_direction(.column_reverse) == .column_reverse
	assert to_taffy_overflow(.clip) == .clip
	assert to_taffy_position(.absolute) == .absolute
	assert default_style().display == .block
}
