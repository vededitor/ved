module gpuistylemacros

pub fn visibility_style_methods(input string) ![]Method {
	parsed := parse(&input)!
	visibility := parsed.method_visibility
	mut methods := []Method{}
	methods << Method{ name: 'visible', visibility: visibility, kind: .visible, doc_string: 'Sets the visibility of the element to `visible`.\n[Docs](https://tailwindcss.com/docs/visibility)' }
	methods << Method{ name: 'invisible', visibility: visibility, kind: .invisible, doc_string: 'Sets the visibility of the element to `hidden`.\n[Docs](https://tailwindcss.com/docs/visibility)' }
	return methods
}

pub fn position_style_methods(input string) ![]Method {
	parsed := parse(&input)!
	visibility := parsed.method_visibility
	mut methods := []Method{}
	methods << Method{ name: 'relative', visibility: visibility, kind: .relative, doc_string: 'Sets the position of the element to `relative`.\n[Docs](https://tailwindcss.com/docs/position)' }
	methods << Method{ name: 'absolute', visibility: visibility, kind: .absolute, doc_string: 'Sets the position of the element to `absolute`.\n[Docs](https://tailwindcss.com/docs/position)' }
	methods << generate_box_style_methods(position_box_style_prefixes(), box_style_suffixes(), visibility)
	return methods
}

pub fn overflow_style_methods(input string) ![]Method {
	parsed := parse(&input)!
	visibility := parsed.method_visibility
	mut methods := []Method{}
	methods << Method{ name: 'overflow_hidden', visibility: visibility, kind: .overflow_hidden, doc_string: 'Sets the behavior of content that overflows the container to be hidden.\n[Docs](https://tailwindcss.com/docs/overflow#hiding-content-that-overflows)' }
	methods << Method{ name: 'overflow_x_hidden', visibility: visibility, kind: .overflow_x_hidden, doc_string: 'Sets the behavior of content that overflows the container on the X axis to be hidden.\n[Docs](https://tailwindcss.com/docs/overflow#hiding-content-that-overflows)' }
	methods << Method{ name: 'overflow_y_hidden', visibility: visibility, kind: .overflow_y_hidden, doc_string: 'Sets the behavior of content that overflows the container on the Y axis to be hidden.\n[Docs](https://tailwindcss.com/docs/overflow#hiding-content-that-overflows)' }
	return methods
}

pub fn cursor_style_methods(input string) ![]Method {
	parsed := parse(&input)!
	visibility := parsed.method_visibility
	mut methods := []Method{}
	methods << Method{ name: 'cursor', visibility: visibility, kind: .cursor, doc_string: 'Set the cursor style when hovering over this element' }
	methods << Method{ name: 'cursor_default', visibility: visibility, kind: .cursor_preset, cursor: .arrow, doc_string: 'Sets the cursor style when hovering an element to `default`.\n[Docs](https://tailwindcss.com/docs/cursor)' }
	methods << Method{ name: 'cursor_pointer', visibility: visibility, kind: .cursor_preset, cursor: .pointing_hand, doc_string: 'Sets the cursor style when hovering an element to `pointer`.\n[Docs](https://tailwindcss.com/docs/cursor)' }
	methods << Method{ name: 'cursor_text', visibility: visibility, kind: .cursor_preset, cursor: .i_beam, doc_string: 'Sets cursor style when hovering over an element to `text`.\n[Docs](https://tailwindcss.com/docs/cursor)' }
	methods << Method{ name: 'cursor_move', visibility: visibility, kind: .cursor_preset, cursor: .closed_hand, doc_string: 'Sets cursor style when hovering over an element to `move`.\n[Docs](https://tailwindcss.com/docs/cursor)' }
	methods << Method{ name: 'cursor_not_allowed', visibility: visibility, kind: .cursor_preset, cursor: .operation_not_allowed, doc_string: 'Sets cursor style when hovering over an element to `not-allowed`.\n[Docs](https://tailwindcss.com/docs/cursor)' }
	methods << Method{ name: 'cursor_context_menu', visibility: visibility, kind: .cursor_preset, cursor: .contextual_menu, doc_string: 'Sets cursor style when hovering over an element to `context-menu`.\n[Docs](https://tailwindcss.com/docs/cursor)' }
	methods << Method{ name: 'cursor_crosshair', visibility: visibility, kind: .cursor_preset, cursor: .crosshair, doc_string: 'Sets cursor style when hovering over an element to `crosshair`.\n[Docs](https://tailwindcss.com/docs/cursor)' }
	methods << Method{ name: 'cursor_vertical_text', visibility: visibility, kind: .cursor_preset, cursor: .i_beam_cursor_for_vertical_layout, doc_string: 'Sets cursor style when hovering over an element to `vertical-text`.\n[Docs](https://tailwindcss.com/docs/cursor)' }
	methods << Method{ name: 'cursor_alias', visibility: visibility, kind: .cursor_preset, cursor: .drag_link, doc_string: 'Sets cursor style when hovering over an element to `alias`.\n[Docs](https://tailwindcss.com/docs/cursor)' }
	methods << Method{ name: 'cursor_copy', visibility: visibility, kind: .cursor_preset, cursor: .drag_copy, doc_string: 'Sets cursor style when hovering over an element to `copy`.\n[Docs](https://tailwindcss.com/docs/cursor)' }
	methods << Method{ name: 'cursor_no_drop', visibility: visibility, kind: .cursor_preset, cursor: .operation_not_allowed, doc_string: 'Sets cursor style when hovering over an element to `no-drop`.\n[Docs](https://tailwindcss.com/docs/cursor)' }
	methods << Method{ name: 'cursor_grab', visibility: visibility, kind: .cursor_preset, cursor: .open_hand, doc_string: 'Sets cursor style when hovering over an element to `grab`.\n[Docs](https://tailwindcss.com/docs/cursor)' }
	methods << Method{ name: 'cursor_grabbing', visibility: visibility, kind: .cursor_preset, cursor: .closed_hand, doc_string: 'Sets cursor style when hovering over an element to `grabbing`.\n[Docs](https://tailwindcss.com/docs/cursor)' }
	methods << Method{ name: 'cursor_ew_resize', visibility: visibility, kind: .cursor_preset, cursor: .resize_left_right, doc_string: 'Sets cursor style when hovering over an element to `ew-resize`.\n[Docs](https://tailwindcss.com/docs/cursor)' }
	methods << Method{ name: 'cursor_ns_resize', visibility: visibility, kind: .cursor_preset, cursor: .resize_up_down, doc_string: 'Sets cursor style when hovering over an element to `ns-resize`.\n[Docs](https://tailwindcss.com/docs/cursor)' }
	methods << Method{ name: 'cursor_nesw_resize', visibility: visibility, kind: .cursor_preset, cursor: .resize_up_right_down_left, doc_string: 'Sets cursor style when hovering over an element to `nesw-resize`.\n[Docs](https://tailwindcss.com/docs/cursor)' }
	methods << Method{ name: 'cursor_nwse_resize', visibility: visibility, kind: .cursor_preset, cursor: .resize_up_left_down_right, doc_string: 'Sets cursor style when hovering over an element to `nwse-resize`.\n[Docs](https://tailwindcss.com/docs/cursor)' }
	methods << Method{ name: 'cursor_col_resize', visibility: visibility, kind: .cursor_preset, cursor: .resize_column, doc_string: 'Sets cursor style when hovering over an element to `col-resize`.\n[Docs](https://tailwindcss.com/docs/cursor)' }
	methods << Method{ name: 'cursor_row_resize', visibility: visibility, kind: .cursor_preset, cursor: .resize_row, doc_string: 'Sets cursor style when hovering over an element to `row-resize`.\n[Docs](https://tailwindcss.com/docs/cursor)' }
	methods << Method{ name: 'cursor_n_resize', visibility: visibility, kind: .cursor_preset, cursor: .resize_up, doc_string: 'Sets cursor style when hovering over an element to `n-resize`.\n[Docs](https://tailwindcss.com/docs/cursor)' }
	methods << Method{ name: 'cursor_e_resize', visibility: visibility, kind: .cursor_preset, cursor: .resize_right, doc_string: 'Sets cursor style when hovering over an element to `e-resize`.\n[Docs](https://tailwindcss.com/docs/cursor)' }
	methods << Method{ name: 'cursor_s_resize', visibility: visibility, kind: .cursor_preset, cursor: .resize_down, doc_string: 'Sets cursor style when hovering over an element to `s-resize`.\n[Docs](https://tailwindcss.com/docs/cursor)' }
	methods << Method{ name: 'cursor_w_resize', visibility: visibility, kind: .cursor_preset, cursor: .resize_left, doc_string: 'Sets cursor style when hovering over an element to `w-resize`.\n[Docs](https://tailwindcss.com/docs/cursor)' }
	return methods
}

pub fn box_shadow_style_methods(input string) ![]Method {
	parsed := parse(&input)!
	visibility := parsed.method_visibility
	mut methods := []Method{}
	methods << Method{ name: 'shadow', visibility: visibility, kind: .shadow, doc_string: 'Sets the box shadow of the element.\n[Docs](https://tailwindcss.com/docs/box-shadow)' }
	methods << Method{ name: 'shadow_none', visibility: visibility, kind: .shadow_preset, doc_string: 'Clears the box shadow of the element.\n[Docs](https://tailwindcss.com/docs/box-shadow)' }
	methods << Method{ name: 'shadow_2xs', visibility: visibility, kind: .shadow_preset, shadows: [BoxShadow{ x: 0.0, y: 1.0, color: Hsla{ h: 0.0, s: 0.0, l: 0.0, a: 0.05 }, blur_radius: 0.0, spread_radius: 0.0 }], doc_string: 'Sets the box shadow of the element.\n[Docs](https://tailwindcss.com/docs/box-shadow)' }
	methods << Method{ name: 'shadow_xs', visibility: visibility, kind: .shadow_preset, shadows: [BoxShadow{ x: 0.0, y: 1.0, color: Hsla{ h: 0.0, s: 0.0, l: 0.0, a: 0.05 }, blur_radius: 2.0, spread_radius: 0.0 }], doc_string: 'Sets the box shadow of the element.\n[Docs](https://tailwindcss.com/docs/box-shadow)' }
	methods << Method{ name: 'shadow_sm', visibility: visibility, kind: .shadow_preset, shadows: [
		BoxShadow{ x: 0.0, y: 1.0, color: Hsla{ h: 0.0, s: 0.0, l: 0.0, a: 0.1 }, blur_radius: 3.0, spread_radius: 0.0 },
		BoxShadow{ x: 0.0, y: 1.0, color: Hsla{ h: 0.0, s: 0.0, l: 0.0, a: 0.1 }, blur_radius: 2.0, spread_radius: -1.0 },
	], doc_string: 'Sets the box shadow of the element.\n[Docs](https://tailwindcss.com/docs/box-shadow)' }
	methods << Method{ name: 'shadow_md', visibility: visibility, kind: .shadow_preset, shadows: [
		BoxShadow{ x: 0.0, y: 4.0, color: Hsla{ h: 0.0, s: 0.0, l: 0.0, a: 0.1 }, blur_radius: 6.0, spread_radius: -1.0 },
		BoxShadow{ x: 0.0, y: 2.0, color: Hsla{ h: 0.0, s: 0.0, l: 0.0, a: 0.1 }, blur_radius: 4.0, spread_radius: -2.0 },
	], doc_string: 'Sets the box shadow of the element.\n[Docs](https://tailwindcss.com/docs/box-shadow)' }
	methods << Method{ name: 'shadow_lg', visibility: visibility, kind: .shadow_preset, shadows: [
		BoxShadow{ x: 0.0, y: 10.0, color: Hsla{ h: 0.0, s: 0.0, l: 0.0, a: 0.1 }, blur_radius: 15.0, spread_radius: -3.0 },
		BoxShadow{ x: 0.0, y: 4.0, color: Hsla{ h: 0.0, s: 0.0, l: 0.0, a: 0.1 }, blur_radius: 6.0, spread_radius: -4.0 },
	], doc_string: 'Sets the box shadow of the element.\n[Docs](https://tailwindcss.com/docs/box-shadow)' }
	methods << Method{ name: 'shadow_xl', visibility: visibility, kind: .shadow_preset, shadows: [
		BoxShadow{ x: 0.0, y: 20.0, color: Hsla{ h: 0.0, s: 0.0, l: 0.0, a: 0.1 }, blur_radius: 25.0, spread_radius: -5.0 },
		BoxShadow{ x: 0.0, y: 8.0, color: Hsla{ h: 0.0, s: 0.0, l: 0.0, a: 0.1 }, blur_radius: 10.0, spread_radius: -6.0 },
	], doc_string: 'Sets the box shadow of the element.\n[Docs](https://tailwindcss.com/docs/box-shadow)' }
	methods << Method{ name: 'shadow_2xl', visibility: visibility, kind: .shadow_preset, shadows: [BoxShadow{ x: 0.0, y: 25.0, color: Hsla{ h: 0.0, s: 0.0, l: 0.0, a: 0.25 }, blur_radius: 50.0, spread_radius: -12.0 }], doc_string: 'Sets the box shadow of the element.\n[Docs](https://tailwindcss.com/docs/box-shadow)' }
	return methods
}
