// vtest vflags: -ownership
module gpuistylemacros

fn parse_text(text string) !StyleableMacroInput { return parse(&text) }

fn find_method(methods &[]Method, name string) Method {
	for method in methods { if method.name == name { return method.clone() } }
	panic('missing ${name}')
}

fn test_parse_visibility_and_errors() {
	assert (parse_text('{visibility: pub}') or { panic(err) }).method_visibility == .public
	assert (parse_text('{visibility: pub(crate)}') or { panic(err) }).method_visibility == .crate_visible
	assert (parse_text('{visibility: pub(super)}') or { panic(err) }).method_visibility == .super_visible
	assert (parse_text('{visibility: pub(in crate::widget)}') or { panic(err) }).restriction == 'crate::widget'
	assert (parse_text('') or { panic(err) }).method_visibility == .inherited
	if _ := parse_text('{visibility pub}') { assert false }
	if _ := parse_text('{visibility: public}') { assert false }
	if _ := parse_text('{visibility: pub} trailing') { assert false }
}

fn test_box_generation_includes_every_ramp_and_respects_auto() {
	prefixes := box_prefixes()
	suffixes := box_style_suffixes()
	methods := generate_box_style_methods(prefixes.clone(), suffixes.clone(), .public)
	assert prefixes.len == 12
	assert suffixes.len == 46
	assert methods.len == 12 + 12 * (2 * suffixes.len - 1) - 3
	assert find_method(&methods, 'w_auto').length.kind == .auto
	for method in methods {
		assert method.visibility == .public
		assert method.name != 'gap_auto'
		assert !method.name.contains('neg_auto')
	}
	negative := find_method(&methods, 'w_neg_1_6')
	assert negative.length.kind == .relative
	assert negative.length.value == -(1.0 / 6.0)
	assert find_method(&methods, 'w_5_6').length.value == 5.0 / 6.0
}

fn test_margin_padding_position_and_corner_assignment() {
	margin := margin_style_methods('{visibility: pub}') or { panic(err) }
	padding := padding_style_methods('') or { panic(err) }
	position := position_style_methods('') or { panic(err) }
	base := style_helpers('{visibility: pub}') or { panic(err) }
	mut style := Style{}
	find_method(&margin, 'm_auto').apply(mut style, SetterValue{}) or { panic(err) }
	assert style.lengths.len == 4
	assert style.lengths['margin.top'].kind == .auto
	find_method(&padding, 'px_2').apply(mut style, SetterValue{}) or { panic(err) }
	assert style.lengths['padding.left'].value == 0.5
	assert style.lengths['padding.right'].value == 0.5
	find_method(&position, 'absolute').apply(mut style, SetterValue{}) or { panic(err) }
	assert (style.absolute or { panic('missing absolute') }) == true
	find_method(&position, 'inset_neg_4').apply(mut style, SetterValue{}) or { panic(err) }
	assert style.lengths['inset.bottom'].value == -1.0
	find_method(&base, 'rounded_tl_full').apply(mut style, SetterValue{}) or { panic(err) }
	assert style.lengths['corner_radii.top_left'].value == 9999
	// style_helpers intentionally ignores requested method visibility, as Rust does.
	assert find_method(&base, 'w_1').visibility == .inherited
}

fn test_custom_lengths_and_borders() {
	padding := padding_style_methods('') or { panic(err) }
	mut style := Style{}
	custom := find_method(&padding, 'p')
	custom.apply(mut style, SetterValue{ length: Length{ kind: .relative, value: 0.25 } }) or { panic(err) }
	assert style.lengths['padding.bottom'].value == 0.25
	if _ := custom.apply(mut style, SetterValue{ length: Length{ kind: .auto } }) { assert false }
	border := border_style_methods('') or { panic(err) }
	assert border.len == 1 + 7 * 18
	find_method(&border, 'border_x_24').apply(mut style, SetterValue{}) or { panic(err) }
	assert style.lengths['border_widths.left'].value == 24
	if _ := find_method(&border, 'border').apply(mut style, SetterValue{ length: Length{ kind: .relative } }) { assert false }
	find_method(&border, 'border_color').apply(mut style, SetterValue{ color: Hsla{ a: 0.4 } }) or { panic(err) }
	assert (style.border_color or { panic('missing color') }).a == 0.4
}

fn test_visibility_overflow_and_all_cursors() {
	visibility := visibility_style_methods('') or { panic(err) }
	overflow := overflow_style_methods('') or { panic(err) }
	cursors := cursor_style_methods('') or { panic(err) }
	mut style := Style{}
	find_method(&visibility, 'invisible').apply(mut style, SetterValue{}) or { panic(err) }
	assert (style.visibility or { panic('missing visibility') }) == false
	find_method(&overflow, 'overflow_x_hidden').apply(mut style, SetterValue{}) or { panic(err) }
	assert (style.overflow_x or { panic('missing overflow_x') }) == true
	assert style.overflow_y == none
	find_method(&overflow, 'overflow_hidden').apply(mut style, SetterValue{}) or { panic(err) }
	assert (style.overflow_y or { panic('missing overflow_y') }) == true
	assert cursors.len == 24
	find_method(&cursors, 'cursor_no_drop').apply(mut style, SetterValue{}) or { panic(err) }
	assert (style.cursor or { panic('missing cursor') }) == CursorStyle.operation_not_allowed
	find_method(&cursors, 'cursor_vertical_text').apply(mut style, SetterValue{}) or { panic(err) }
	assert (style.cursor or { panic('missing cursor') }) == CursorStyle.i_beam_cursor_for_vertical_layout
	find_method(&cursors, 'cursor').apply(mut style, SetterValue{ cursor: .resize_left }) or { panic(err) }
	assert (style.cursor or { panic('missing cursor') }) == CursorStyle.resize_left
}

fn test_shadow_presets_and_owned_vectors() {
	methods := box_shadow_style_methods('') or { panic(err) }
	assert methods.len == 9
	mut style := Style{}
	find_method(&methods, 'shadow_2xs').apply(mut style, SetterValue{}) or { panic(err) }
	assert style.box_shadow[0] == BoxShadow{ y: 1, color: Hsla{ a: 0.05 } }
	find_method(&methods, 'shadow_xl').apply(mut style, SetterValue{}) or { panic(err) }
	assert style.box_shadow.len == 2
	assert style.box_shadow[0].blur_radius == 25
	assert style.box_shadow[1].spread_radius == -6
	find_method(&methods, 'shadow_2xl').apply(mut style, SetterValue{}) or { panic(err) }
	assert style.box_shadow[0].color.a == 0.25
	find_method(&methods, 'shadow').apply(mut style, SetterValue{ shadows: [BoxShadow{ x: 7 }] }) or { panic(err) }
	assert style.box_shadow[0].x == 7
	find_method(&methods, 'shadow_none').apply(mut style, SetterValue{}) or { panic(err) }
	assert style.box_shadow_set
	assert style.box_shadow.len == 0
}

fn test_generated_v_builders_preserve_consuming_receiver_and_docs() {
	methods := border_style_methods('{visibility: pub}') or { panic(err) }
	method := find_method(&methods, 'border_x_4')
	receiver := 'Widget'
	text := method.v_source(&receiver)
	assert text.contains('pub fn (self Widget) border_x_4() Widget')
	assert text.contains('mut owner := self')
	assert text.contains('return owner')
	assert text.contains('border_widths.left') && text.contains('border_widths.right')
	assert text.contains('// 4px')
	fields := method.field_names()
	assert fields.len == 2
	assert method.name == 'border_x_4'
}
