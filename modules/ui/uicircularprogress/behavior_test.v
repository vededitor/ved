// vtest vflags: -ownership
module uicircularprogress

import modules.gpui.gpuicolor
import math
import modules.gpui.pathbuilder

fn test_preview_and_defaults() {
	group := preview(Theme{})
	assert scope() == 'Status'
	assert description().contains('clockwise')
	assert group.title == 'Examples' && group.examples.len == 5
	for i, item in group.examples {
		assert item.label == '${25 * i}%'
		assert item.canvas.fraction == f32(i) / 4
		assert item.canvas.size == 48 && item.canvas.radius == 20
		assert item.canvas.stroke_width == 4
	}
}

fn test_builders_and_clamping() {
	bg := gpuicolor.hsla(0.25, 1, 0.5, 0.2)
	fg := gpuicolor.hsla(0.5, 1, 0.5, 1)
	canvas := new(0, 1, 16, Theme{}).value(2).max_value(4).radius(5).size(32).stroke_width(1.2).bg_color(bg).progress_color(fg).render()
	assert canvas.size == 32 && canvas.radius == 5
	assert canvas.fraction == 0.5 && canvas.stroke_width == f32(1.2)
	assert canvas.background == bg && canvas.foreground == fg
	assert new(-1, 10, 24, Theme{}).render().fraction == 0
	assert new(11, 10, 24, Theme{}).render().fraction == 1
	assert new(1, 0, 24, Theme{}).render().fraction == 1
}

fn test_clockwise_arc_and_large_arc_boundary() {
	bounds := Bounds{10, 20, 60, 40}
	for i, expected in [pathbuilder.Point{60, 40}, pathbuilder.Point{40, 60}, pathbuilder.Point{20, 40}] {
		canvas := new(f32(i + 1), 4, 48, Theme{}).render()
		builder := canvas.stroke(bounds, canvas.fraction)
		assert builder.style().stroke.line_width == 4
		raw := builder.raw_path()
		assert raw.command_count() == 2
		assert raw.command(0).kind == .move_to && raw.command(0).to == pathbuilder.Point{40, 20}
		arc := raw.command(1)
		assert arc.kind == .arc_to && arc.sweep && arc.large_arc == (i == 2)
		assert arc.radii == pathbuilder.Point{20, 20}
		assert math.abs(arc.to.x - expected.x) < 0.00001
		assert math.abs(arc.to.y - expected.y) < 0.00001
	}
}

fn test_closed_ring_threshold() {
	canvas := new(999, 1000, 48, Theme{}).render()
	bounds := Bounds{0, 0, 48, 48}
	partial := canvas.stroke(bounds, 0.9989)
	assert partial.raw_path().command_count() == 2
	for progress in [canvas.fraction, f32(1)] {
		builder := canvas.stroke(bounds, progress)
		raw := builder.raw_path()
		assert raw.command_count() == 4
		assert raw.command(0).to == pathbuilder.Point{44, 24}
		assert raw.command(1).to == pathbuilder.Point{4, 24}
		assert raw.command(2).to == raw.command(0).to
		for i in [1, 2] {
			assert raw.command(i).sweep && !raw.command(i).large_arc
		}
		assert raw.command(3).kind == .close
	}
}

// Geometry is checked above, independently of the native tessellator.
struct Geometry {
	pathbuilder.MissingGeometry
}

fn (_ Geometry) normalize(_ &pathbuilder.RawPath) []pathbuilder.Event { return [] }
fn (_ Geometry) skia_finish(_ []pathbuilder.Segment) ?pathbuilder.SkiaPath { return none }

struct Recorder {
mut:
	colors []gpuicolor.Hsla
}

fn (mut recorder Recorder) paint_path(path pathbuilder.Path, color gpuicolor.Hsla) {
	recorder.colors << color
	drop_owned(path)
}

fn test_paint_order_and_empty_progress() {
	theme := Theme{gpuicolor.hsla(0, 0, 0, 0.1), gpuicolor.hsla(0, 1, 0.5, 1)}
	geometry := Geometry{}
	for i, value in [0, 0, -1, 25, 100] {
		mut window := Recorder{}
		canvas := new(f32(value), if i == 0 { f32(0) } else { f32(100) }, 48, theme).render()
		canvas.paint(Bounds{0, 0, 48, 48}, &geometry, mut window)
		assert window.colors[0] == theme.border_variant
		if value > 0 {
			assert window.colors.len == 2 && window.colors[1] == theme.info
		} else {
			assert window.colors.len == 1
		}
	}
}
