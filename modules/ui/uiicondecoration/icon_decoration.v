// Zed crates/ui/src/components/icon/icon_decoration.rs @ 1ee5d079e0c70319134f3579db345be210b808bb.
module uiicondecoration

import modules.gpui.gpuicolor
import sync.arc
import ui

const icon_decoration_size = 11.0

// An icon silhouette used to knockout the background of an element for an icon
// to sit on top of it, emulating a stroke/border.
pub enum KnockoutIconName {
	x_fg
	x_bg
	dot_fg
	dot_bg
	triangle_fg
	triangle_bg
}

// Returns the path to this icon.
pub fn (name KnockoutIconName) path() arc.Arc[string] {
	return arc.new('icons/knockouts/${name}.svg')
}

pub enum IconDecorationKind {
	x
	dot
	triangle
}

fn (kind IconDecorationKind) fg() KnockoutIconName {
	return match kind {
		.x { .x_fg }
		.dot { .dot_fg }
		.triangle { .triangle_fg }
	}
}

fn (kind IconDecorationKind) bg() KnockoutIconName {
	return match kind {
		.x { .x_bg }
		.dot { .dot_bg }
		.triangle { .triangle_bg }
	}
}

pub struct Point {
pub:
	x f64
	y f64
}

// The decoration for an icon.
//
// For example, this can show an indicator, an "x", or a diagonal strikethrough
// to indicate something is disabled.
pub struct IconDecoration {
mut:
	kind IconDecorationKind
	color gpuicolor.Hsla
	knockout_color gpuicolor.Hsla
	knockout_hover_color gpuicolor.Hsla
	size f64 = icon_decoration_size
	position Point
	group_name ?string
}

// Creates a new IconDecoration.
pub fn new(kind IconDecorationKind, knockout_color gpuicolor.Hsla, theme_icon_color gpuicolor.Hsla) IconDecoration {
	return IconDecoration{kind: kind, color: theme_icon_color, knockout_color: knockout_color,
		knockout_hover_color: knockout_color}
}

// Sets the kind of decoration.
pub fn (mut decoration IconDecoration) kind(kind IconDecorationKind) { decoration.kind = kind }
// Sets the color of the decoration.
pub fn (mut decoration IconDecoration) color(color gpuicolor.Hsla) { decoration.color = color }

// Sets the color of the decoration's knockout
//
// Match this to the background of the element the icon will be rendered
// on.
pub fn (mut decoration IconDecoration) knockout_color(color gpuicolor.Hsla) { decoration.knockout_color = color }

// Sets the color of the decoration that is used on hover.
pub fn (mut decoration IconDecoration) knockout_hover_color(color gpuicolor.Hsla) { decoration.knockout_hover_color = color }

// Sets the position of the decoration.
pub fn (mut decoration IconDecoration) position(position Point) { decoration.position = position }
// Sets the size of the decoration.
pub fn (mut decoration IconDecoration) size(size f64) { decoration.size = size }
// Sets the name of the group the decoration belongs to
pub fn (mut decoration IconDecoration) group_name(name ?string) { decoration.group_name = name }

// Missing SVG asset tinting/hover sibling; it produces native V UI elements.
pub interface IconDecorationHost {
	svg(path &string, frame ui.Rect, color gpuicolor.Hsla) ui.Element
	group_hovered(name &string) bool
}

pub fn (decoration &IconDecoration) render(parent ui.Rect, hovered bool, host &IconDecorationHost) ui.Element {
	size := decoration.size
	fg_path := decoration.kind.fg().path()
	bg_path := decoration.kind.bg().path()
	mut active := hovered
	if group := decoration.group_name { active = host.group_hovered(&group) }
	bg_color := if active { decoration.knockout_hover_color } else { decoration.knockout_color }
	frame := ui.rect(0, 0, size, size)
	background := host.svg(bg_path.get(), frame, bg_color)
	foreground := host.svg(fg_path.get(), frame, decoration.color)
	return ui.view('', ui.rect(parent.width - decoration.position.x - size,
		parent.height - decoration.position.y - size, size, size),
		ui.BoxStyle{transparent: true}, [background, foreground])
}
