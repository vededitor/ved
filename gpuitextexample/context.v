// SPDX-License-Identifier: GPL-3.0-or-later
module gpuitextexample

import sync.arc

$if !ownership ? { $compile_error('gpuitextexample requires V -ownership') }

pub struct TextContext implements Copy {
pub:
	font_size f32 = 16
	line_height f32 = 1.3
	type_scale f32 = 1.33
}

pub fn default_text_context() TextContext { return TextContext{} }
pub struct GlobalTextContext implements IClone { pub mut: value arc.Arc[TextContext] }
pub fn (global &GlobalTextContext) clone() GlobalTextContext { return GlobalTextContext{value: global.value.clone()} }
pub fn (global &'a GlobalTextContext) deref['a]() &'a arc.Arc[TextContext] { return &global.value }
pub fn (mut global GlobalTextContext) deref_mut() &arc.Arc[TextContext] { return &global.value }

pub struct Hsla implements Copy { pub: h f32 s f32 l f32 a f32 = 1 }
pub fn white() Hsla { return Hsla{l: 1} }
pub fn black() Hsla { return Hsla{} }
pub struct DefaultColors implements Copy { pub: container Hsla }
pub struct App { pub mut: global GlobalTextContext colors DefaultColors }
pub fn new_app() App { return App{global: GlobalTextContext{value: arc.new(default_text_context())}} }
pub fn get_global['a](app &'a App) &'a arc.Arc[TextContext] { return &app.global.value }
pub fn (app &'a App) text_context['a]() &'a arc.Arc[TextContext] { return &app.global.value }

pub struct SpecimenTheme implements Copy { pub: bg Hsla fg Hsla }
pub fn default_specimen_theme() SpecimenTheme { return SpecimenTheme{bg: white(), fg: black()} }
pub fn (theme &SpecimenTheme) invert() SpecimenTheme { return SpecimenTheme{bg: theme.fg, fg: theme.bg} }

pub enum AbsoluteUnit { pixels rems }
pub enum DefiniteUnit { pixels rems fraction }
pub struct AbsoluteLength implements Copy { pub: value f32 unit AbsoluteUnit }
pub fn (length AbsoluteLength) to_pixels(rem_size f32) f32 { return if length.unit == .rems { length.value * rem_size } else { length.value } }
pub struct DefiniteLength implements Copy { pub: value f32 unit DefiniteUnit }
pub struct TextStyle implements Copy { pub: font_size AbsoluteLength line_height DefiniteLength }

pub type ClickHandler = fn (mut TextExample, mut EventContext)
pub struct EventContext { pub mut: notifications int }

pub struct Element {
pub:
	kind string = 'div'
	id string
	text ?arc.Arc[string]
	font_family ?arc.Arc[string]
	styles []string
	background ?Hsla
	foreground ?Hsla
	border_color ?Hsla
	text_size f32
	line_height f32
	padding_pixels f32
	size_pixels f32
	width_pixels f32
	active_opacity f32 = 1
	on_click ?ClickHandler
	children []Element
}

pub interface Renderer { render(Element) ! }
pub struct MissingRenderer {}
pub fn (_ MissingRenderer) render(_ Element) ! { return error('GPUI typography layout and renderer adapter is not connected') }

pub fn invoke_click(element &Element, mut example TextExample, mut context EventContext) {
	if callback := element.on_click { callback(mut example, mut context) }
}
