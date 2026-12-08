// vtest vflags: -ownership
module themecolors

import math
import sync.arc

fn near_color(actual Hsla, expected u32) bool {
	a := actual.to_rgba()
	e := rgba(expected).to_rgba()
	return math.abs(a.r - e.r) <= f32(1.0 / 255.0)
		&& math.abs(a.g - e.g) <= f32(1.0 / 255.0)
		&& math.abs(a.b - e.b) <= f32(1.0 / 255.0)
		&& math.abs(a.a - e.a) <= f32(1.0 / 255.0)
}

fn test_panel_overlay_uses_all_upstream_alpha_cases() {
	cases := [
		[u32(0x58585a00), 0xdcdcddff, 0xdcdcddff]!,
		[u32(0x00000080), 0xdcdcddff, 0x6d6d6eff]!,
		[u32(0xebebecff), 0x24252900, 0xebebecff]!,
		[u32(0xebebec00), 0x24252900, 0xff0000ff]!,
		[u32(0xebebec00), 0x24252980, 0xff0000ff]!,
		[u32(0x24252980), 0x24252980, 0xff0000ff]!,
	]
	for value in cases {
		colors := ThemeColors{
			panel_background:         rgba(value[0])
			background:               rgba(value[1])
			panel_overlay_background: rgba(0xff0000ff)
		}
		assert near_color(colors.panel_background_for_overlay(), value[2])
	}
}

fn test_code_lens_fallback_and_explicit_override() {
	mut colors := ThemeColors{ text_muted: rgba(0x112233ff) }
	assert colors.color(.editor_code_lens_foreground) == colors.text_muted
	colors.editor_code_lens_foreground = rgba(0x334455ff)
	assert colors.color(.editor_code_lens_foreground) == rgba(0x334455ff)
}

fn test_refinement_preserves_other_fields_and_clone_is_independent() {
	mut original := ThemeColors{
		background:                  rgba(0x112233ff)
		text:                        rgba(0x00ff00ff)
		editor_code_lens_foreground: rgba(0x445566ff)
	}
	copy := original.clone()
	override := ThemeColorsRefinement{
		text:                        rgba(0xff00ffff)
		vim_helix_select_foreground: rgba(0xabcdef12)
	}
	original.refine(&override)
	assert original.text == rgba(0xff00ffff)
	assert original.background == copy.background
	assert copy.text == rgba(0x00ff00ff)
	assert original.editor_code_lens_foreground == copy.editor_code_lens_foreground
	assert original.vim_helix_select_foreground == rgba(0xabcdef12)
}

fn test_iteration_has_the_exact_source_enum_order_and_end_state() {
	colors := ThemeColors{ border: rgba(0xff0000ff), version_control_ignored: rgba(0x00ff00ff) }
	values := colors.to_vec()
	assert values.len == 112
	assert values[0].field == .border
	assert values[0].color == colors.border
	assert values[111].field == .version_control_ignored
	assert values[111].color == colors.version_control_ignored
	mut iterator := colors.iter()
	for expected in values {
		actual := iterator.next() or { panic('early exhaustion') }
		assert actual == expected
	}
	assert iterator.next() == none
	assert iterator.next() == none
}

fn test_all_theme_color_names_own_storage_and_app_clones_share_owner() {
	app := new_app(new_theme_styles(ThemeColors{ text: rgba(0x123456ff) }))
	copy := app.clone()
	assert app.strong_count() == 2
	values := all_theme_colors(&copy)
	assert values.len == 112
	assert values[0].name == 'border'
	assert values[111].name == 'version_control_ignored'
	mut found := false
	for item in values {
		if item.name == 'text' {
			assert item.color == rgba(0x123456ff)
			found = true
		}
	}
	assert found
}

fn test_refinement_json_hex_null_unknown_and_type_errors() {
	text := '{"background":"#ff00ff","text":"#f008","editor_code_lens_foreground":null,"future_property":123}'
	decoded := decode_refinement(&text) or { panic(err) }
	assert decoded.background? == rgba(0xff00ffff)
	assert decoded.text? == rgba(0xff000088)
	assert decoded.editor_code_lens_foreground == none
	bad_type := '{"text":12}'
	if _ := decode_refinement(&bad_type) {
		assert false
	}
	bad_color := '{"text":"invalid"}'
	if _ := decode_refinement(&bad_color) {
		assert false
	}
	bad_shape := '[]'
	if _ := decode_refinement(&bad_shape) {
		assert false
	}
}

fn test_styles_clone_retains_shared_syntax_and_copies_player_storage() {
	styles := ThemeStyles{
		colors:  ThemeColors{ text: rgba(0xff0000ff) }
		accents: AccentColors{ colors: arc.new([rgba(0x00ff00ff)]) }
		player:  PlayerColors{ colors: [PlayerColor{ cursor: rgba(0x0000ffff) }] }
		syntax:  arc.new(SyntaxTheme{ highlights: [SyntaxEntry{ name: 'comment'.to_owned() }] })
	}
	copy := styles.clone()
	assert styles.equal(&copy)
	assert styles.syntax.strong_count() == 2
	assert arc.ptr_eq(&styles.syntax, &copy.syntax)
	assert arc.ptr_eq(&styles.accents.colors, &copy.accents.colors)
	assert copy.player.colors[0].cursor == rgba(0x0000ffff)
}

fn test_style_refinement_merges_nested_colors_and_retains_shared_overrides() {
	mut styles := new_theme_styles(ThemeColors{ text: rgba(0x00ff00ff), background: rgba(0x000000ff) })
	refinement := ThemeStylesRefinement{
		window_background_appearance: .blurred
		colors:                       ThemeColorsRefinement{ text: rgba(0xff0000ff) }
		status:                       StatusColorsRefinement{ error: rgba(0xabcdef12) }
		syntax:                       arc.new(SyntaxTheme{ highlights: [SyntaxEntry{ name: 'string'.to_owned() }] })
	}
	styles.refine(&refinement)
	assert styles.window_background_appearance == .blurred
	assert styles.colors.text == rgba(0xff0000ff)
	assert styles.colors.background == rgba(0x000000ff)
	assert styles.status.error == rgba(0xabcdef12)
	assert styles.syntax.get().highlights[0].name == 'string'
	assert styles.syntax.strong_count() == 2
}
