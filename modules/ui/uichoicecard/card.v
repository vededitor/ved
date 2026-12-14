module uichoicecard

import math

/// A full-width, clickable card representing a single choice, with a leading radio or checkbox
/// indicator, a label, and an optional description.
///
/// The card owns its focus, click handling, and accessibility semantics. Place related cards in
/// a container with the `RadioGroup` (for radio cards) or `Group` role so assistive technology
/// announces them together.
pub struct ChoiceCard implements Owned {
mut:
	id string
	kind ChoiceCardKind
	label string
	description_value ?string
	is_selected bool
	invalid_value bool
	click_value ?ClickHandler
}

/// A card for one of several mutually exclusive choices, with a radio indicator.
/// Place sibling cards in a `Role::RadioGroup` container.
pub fn radio(id string, label string, is_selected bool) ChoiceCard { return new_card(id, .radio, label, is_selected) }

/// A card for an independently toggled choice, with a checkbox indicator.
/// Place sibling cards in a `Role::Group` container.
pub fn checkbox(id string, label string, is_selected bool) ChoiceCard { return new_card(id, .checkbox, label, is_selected) }

fn new_card(id string, kind ChoiceCardKind, label string, is_selected bool) ChoiceCard {
	return ChoiceCard{id: id, kind: kind, label: label, is_selected: is_selected}
}

/// Secondary text shown below the label and announced by assistive technology.
pub fn (card ChoiceCard) description(description string) ChoiceCard {
	mut result := card
	result.description_value = description
	return result
}

/// Draws the card border, and the radio indicator if any, in the error color.
pub fn (card ChoiceCard) invalid(invalid bool) ChoiceCard {
	mut result := card
	result.invalid_value = invalid
	return result
}

/// The card is only focusable and shows a pointer cursor once a click handler is set.
pub fn (card ChoiceCard) on_click(handler ClickHandler) ChoiceCard {
	mut result := card
	result.click_value = handler
	return result
}

fn render_radio_indicator(selected bool, border Color, background Color, accent Color, metrics Metrics) Indicator {
	// Sharing the checkbox slot size keeps radio and checkbox labels aligned.
	return Indicator{kind: .radio, selected: selected, border_color: border,
		background: background, accent: accent, slot_size: metrics.checkbox_container_size,
		circle_size: metrics.spacing_3}
}

// The returned owned indicator carries the values captured by the Rust canvas
// closure. The native renderer supplies its laid-out bounds and canvas/window.
pub fn (indicator Indicator) paint(bounds Rect, mut canvas Canvas) ! {
	if indicator.kind != .radio { return error('Checkbox indicators use the Checkbox renderer') }
	snapped := canvas.pixel_snap_bounds(bounds)
	radius := f32(math.min(snapped.width, snapped.height)) / 2
	canvas.paint_quad(Quad{bounds: snapped, corner_radius: radius,
		background: indicator.background, border_width: 1, border_color: indicator.border_color})!
	if indicator.selected {
		// Equal whole-device-pixel insets keep both circles concentric
		// when their independently rounded diameters would have different parity.
		scale := canvas.scale_factor()
		inset := f32(math.round(radius * scale / 2)) / scale
		dot := Rect{x: snapped.x + inset, y: snapped.y + inset,
			width: snapped.width - 2 * inset, height: snapped.height - 2 * inset}
		canvas.paint_quad(Quad{bounds: dot, corner_radius: f32(math.min(dot.width, dot.height)) / 2,
			background: indicator.accent, border_color: Color{a: 0}})!
	}
}

pub fn (card ChoiceCard) render(theme Theme, metrics Metrics) CardView {
	return render_card(&card, theme, metrics)
}

fn render_card(card &ChoiceCard, theme Theme, metrics Metrics) CardView {
	border := if card.invalid_value { theme.error_color } else { theme.border.opacity(0.8) }
	background := if card.is_selected { theme.editor_background.blend(theme.accent.opacity(0.08)) } else { theme.editor_background }
	hover := if card.is_selected { theme.editor_background.blend(theme.accent.opacity(0.1)) } else { theme.element_background.blend(theme.editor_foreground.opacity(0.025)) }
	indicator := if card.kind == .radio {
		render_radio_indicator(card.is_selected, border, theme.editor_background, theme.accent, metrics)
	} else { Indicator{kind: .checkbox, selected: card.is_selected, slot_size: metrics.checkbox_container_size} }
	mut description := ?string(none)
	if text := card.description_value { description = text.clone() }
	mut handler := ?ClickHandler(none)
	if callback := card.click_value { handler = callback.clone() }
	mut tab_index := ?int(none)
	if card.click_value != none { tab_index = 0 }
	mut checkbox_id := ?ChildId(none)
	if card.kind == .checkbox { checkbox_id = ChildId{parent: card.id.clone(), child: 'checkbox'} }
	return CardView{id: card.id.clone(), kind: card.kind,
		role: if card.kind == .radio { Role.radio_button } else { Role.check_box },
		label: card.label.clone(), description: description, selected: card.is_selected,
		tab_index: tab_index, cursor_pointer: card.click_value != none,
		styles: ['h_flex', 'w_full', 'items_start', 'gap_1p5', 'rounded_sm', 'border_1', 'px_2', 'py_1'],
		label_styles: ['size_small'], description_styles: ['size_small', 'color_muted'],
		text_container_styles: ['v_flex', 'min_w_0', 'flex_1', 'gap_0p5'],
		min_height_rems: 28 / f32(16), border_color: border.opacity(0.5),
		focused_border_color: theme.border_focused, background: background, hover_background: hover,
		indicator: indicator, checkbox_id: checkbox_id,
		checkbox_state: if card.is_selected { ToggleState.selected } else { ToggleState.unselected }, on_click: handler}
}

pub fn scope() string { return 'Input' }
pub fn description() string { return 'A clickable card for a single choice, with a radio or checkbox indicator, a label, and an optional description.' }
