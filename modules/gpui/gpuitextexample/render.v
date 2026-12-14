// SPDX-License-Identifier: GPL-3.0-or-later
module gpuitextexample

import sync.arc

pub struct Specimen implements IClone {
pub:
	id string
	scale_value f32 = 1
	text_style ?TextStyle
	text arc.Arc[string]
	inverted bool
}

pub fn new_specimen(id u64) Specimen {
	return Specimen{id: 'specimen-${id}', text: arc.new('The quick brown fox jumps over the lazy dog')}
}

pub fn (value &Specimen) clone() Specimen {
	return Specimen{id: value.id.clone(), scale_value: value.scale_value,
		text_style: value.text_style, text: value.text.clone(), inverted: value.inverted}
}

pub fn (value &Specimen) equals(other &Specimen) bool {
	return value.id == other.id && value.scale_value == other.scale_value && value.text_style == other.text_style && *value.text.get() == *other.text.get() && value.inverted == other.inverted
}

pub fn (value Specimen) invert() Specimen {
	return Specimen{id: value.id, scale_value: value.scale_value,
		text_style: value.text_style, text: value.text, inverted: !value.inverted}
}

pub fn (value Specimen) scale(scale f32) Specimen {
	return Specimen{id: value.id, scale_value: scale,
		text_style: value.text_style, text: value.text, inverted: value.inverted}
}

pub fn (value Specimen) render(rem_size f32, app &App) Element {
	global := app.text_context().get()
	mut font_size := global.font_size
	mut line_height := global.line_height
	if override := value.text_style {
		font_size = override.font_size.to_pixels(rem_size)
		line_height = match override.line_height.unit {
			.rems { override.line_height.value * rem_size }
			.pixels, .fraction { override.line_height.value }
		}
	}
	theme := if value.inverted { default_specimen_theme().invert() } else { default_specimen_theme() }
	// The source always wraps the resulting number in relative(), even when an
	// absolute override produced that number. Retain that observable behavior.
	return Element{id: value.id, background: theme.bg, foreground: theme.fg,
		text_size: font_size * value.scale_value, line_height: line_height,
		padding_pixels: 10, text: value.text}
}

pub struct CharacterGrid implements Owned {
pub:
	scale_value f32 = 1
	inverted bool
	text_style ?TextStyle
}

pub fn new_character_grid() CharacterGrid { return CharacterGrid{} }
pub fn (value &CharacterGrid) clone() CharacterGrid { return CharacterGrid{scale_value: value.scale_value, inverted: value.inverted, text_style: value.text_style} }
pub fn (value CharacterGrid) scale(scale f32) CharacterGrid { return CharacterGrid{scale_value: scale, inverted: value.inverted, text_style: value.text_style} }

pub fn (value CharacterGrid) render() Element {
	theme := if value.inverted { default_specimen_theme().invert() } else { default_specimen_theme() }
	characters := character_strings()
	columns := 20
	rows := (characters.len + columns - 1) / columns
	mut grid_rows := []Element{cap: rows}
	for row_index in 0 .. rows {
		start_index := row_index * columns
		end := if start_index + columns < characters.len { start_index + columns } else { characters.len }
		mut cells := []Element{cap: columns}
		for index in start_index .. end {
			cells << Element{styles: ['text_center'], size_pixels: 62,
				background: theme.bg, foreground: theme.fg, text_size: 24,
				line_height: 1, text: arc.new(characters[index].clone())}
		}
		for _ in 0 .. columns - (end - start_index) { cells << Element{styles: ['flex_1']} }
		grid_rows << Element{styles: ['w_full', 'flex', 'flex_row'], children: cells}
	}
	// scale and text_style are deliberately unused by the original grid render.
	return Element{styles: ['p_4', 'gap_2', 'flex', 'flex_col'], children: grid_rows}
}

pub struct TextExample {
pub mut:
	next_id_value u64
	font_family arc.Arc[string]
}

pub fn new_text_example() TextExample { return TextExample{font_family: arc.new('.ZedMono')} }
pub fn (mut value TextExample) next_id() u64 { value.next_id_value++; return value.next_id_value }

pub fn button(text &string, on_click ClickHandler) Element {
	return Element{id: text.clone(), text: arc.new(text.clone()),
		styles: ['flex_none', 'px_3', 'py_1'], background: black(), foreground: white(),
		active_opacity: 0.8, on_click: on_click}
}

pub fn font_families() []string { return ['.ZedMono', '.SystemUIFont', 'Menlo', 'Monaco', 'Courier New'] }

pub fn cycle_font_family(mut value TextExample, mut context EventContext) {
	families := font_families()
	mut next := 0
	for index, family in families {
		if family == *value.font_family.get() { next = (index + 1) % families.len; break }
	}
	value.font_family = arc.new(families[next].clone())
	context.notifications++
}

pub fn (mut value TextExample) render(rem_size f32, app &App) Element {
	context := app.text_context().get()
	scale := context.type_scale
	step_up_1 := f32(1) * scale
	step_up_2 := step_up_1 * scale
	step_up_3 := step_up_2 * scale
	step_up_4 := step_up_3 * scale
	step_up_5 := step_up_4 * scale
	step_up_6 := step_up_5 * scale
	steps := [f32(1) / (scale * scale), f32(1) / scale, f32(1), step_up_1,
		step_up_2, step_up_3, step_up_4, step_up_5, step_up_6]
	mut specimens := []Element{cap: 18}
	for step in steps {
		specimens << new_specimen(value.next_id()).scale(step).render(rem_size, app)
		specimens << new_specimen(value.next_id()).scale(step).invert().render(rem_size, app)
	}
	mut samples := []Element{cap: 3}
	for text in sample_lines() { samples << Element{text: arc.new(text)} }
	return Element{font_family: value.font_family.clone(), styles: ['size_full'], children: [
		Element{background: white(), border_color: black(), styles: ['border_b_1', 'p_3', 'flex'],
			children: [button(value.font_family.get(), cycle_font_family)]},
		Element{id: 'text-example', styles: ['overflow_y_scroll', 'overflow_x_hidden', 'size_full'], background: white(), children: [
			Element{styles: ['flex', 'flex_col', 'p_3'], text_size: context.font_size,
				line_height: context.line_height, children: samples},
			Element{children: [new_character_grid().scale(1).render()]},
			Element{children: specimens},
		]},
		Element{styles: ['h_full'], width_pixels: 240, background: app.colors.container},
	]}
}
