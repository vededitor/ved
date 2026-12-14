module uichoicecard

import sync.arc

$if !ownership ? { $compile_error('uichoicecard requires V -ownership') }

pub enum ChoiceCardKind { radio checkbox }
pub enum Role { radio_button check_box }
pub enum ToggleState { selected unselected }

// The native theme boundary lowers GPUI Hsla values to RGBA. These two
// operations follow gpui/color.rs::Rgba, which Hsla::blend itself invokes.
pub struct Color implements Copy {
pub:
	r f32
	g f32
	b f32
	a f32 = 1
}
pub fn (color Color) opacity(factor f32) Color {
	return Color{r: color.r, g: color.g, b: color.b, a: color.a * f32_clamp(factor)}
}
fn f32_clamp(value f32) f32 { return if value < 0 { f32(0) } else if value > 1 { f32(1) } else { value } }
pub fn (color Color) blend(other Color) Color {
	if other.a >= 1 { return other }
	if other.a <= 0 { return color }
	return Color{r: color.r * (1 - other.a) + other.r * other.a,
		g: color.g * (1 - other.a) + other.g * other.a,
		b: color.b * (1 - other.a) + other.b * other.a, a: color.a}
}
pub struct Theme implements Copy {
pub:
	border Color
	border_focused Color
	editor_background Color
	element_background Color
	editor_foreground Color
	accent Color
	error_color Color
}
pub struct Metrics implements Copy {
pub:
	checkbox_container_size f32
	spacing_3 f32
}
pub struct Rect implements Copy {
pub:
	x f32
	y f32
	width f32
	height f32
}
pub struct Quad implements Copy {
pub:
	bounds Rect
	corner_radius f32
	background Color
	border_width f32
	border_color Color
	border_solid bool = true
}
pub interface Canvas {
mut:
	pixel_snap_bounds(Rect) Rect
	scale_factor() f32
	paint_quad(Quad) !
}
pub struct MissingCanvas {}
pub fn (mut _ MissingCanvas) pixel_snap_bounds(bounds Rect) Rect { return bounds }
pub fn (mut _ MissingCanvas) scale_factor() f32 { return 1 }
pub fn (mut _ MissingCanvas) paint_quad(_ Quad) ! { return error('GPUI canvas adapter is not connected') }

pub struct ClickEvent implements Copy { pub: count int }
// External native integrations supply their window/app handles through these
// boundary values and invoke the owned callback retained by CardView.
pub struct Window { pub mut: native_id u64 }
pub struct App { pub mut: native_id u64 }
pub struct ClickCapture implements Drop {
pub:
	text string
	native_id u64
	release fn (u64) = no_release
}
fn no_release(_ u64) {}
pub fn (mut capture ClickCapture) drop() { capture.release(capture.native_id) }
pub type ClickFn = fn (&ClickCapture, &ClickEvent, mut Window, mut App) !
pub struct ClickHandler {
	capture arc.Arc[ClickCapture]
	callback ClickFn
}
pub fn click_handler(capture ClickCapture, callback ClickFn) ClickHandler {
	return ClickHandler{capture: arc.new(capture), callback: callback}
}
pub fn (handler &ClickHandler) clone() ClickHandler { return ClickHandler{capture: handler.capture.clone(), callback: handler.callback} }
pub fn (handler &'a ClickHandler) borrow['a]() &'a ClickCapture { return handler.capture.get() }
pub fn (handler &ClickHandler) downgrade() arc.Weak[ClickCapture] { return handler.capture.downgrade() }
pub fn (handler &ClickHandler) call(event &ClickEvent, mut window Window, mut app App) ! {
	handler.callback(handler.capture.get(), event, mut window, mut app)!
}

pub struct Indicator implements Copy {
pub:
	kind ChoiceCardKind
	selected bool
	slot_size f32
	circle_size f32
	border_color Color
	background Color
	accent Color
}
pub struct ChildId {
pub:
	parent string
	child string
}
pub struct CardView implements Owned {
pub:
	id string
	kind ChoiceCardKind
	role Role
	label string
	description ?string
	selected bool
	tab_index ?int
	cursor_pointer bool
	styles []string
	label_styles []string
	description_styles []string
	text_container_styles []string
	min_height_rems f32
	border_color Color
	focused_border_color Color
	background Color
	hover_background Color
	indicator Indicator
	checkbox_id ?ChildId
	checkbox_state ToggleState
	on_click ?ClickHandler
}
pub fn (view &CardView) dispatch(event &ClickEvent, mut window Window, mut app App) !bool {
	if handler := view.on_click { handler.call(event, mut window, mut app)!; return true }
	return false
}
pub interface Renderer { render(CardView) ! }
pub struct MissingRenderer {}
pub fn (_ MissingRenderer) render(_ CardView) ! { return error('GPUI choice-card renderer adapter is not connected') }
