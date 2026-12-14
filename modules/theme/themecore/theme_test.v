// vtest vflags: -ownership
module themecore

import sync.arc

struct TestServices {
mut:
	asset_count int
	font_calls int
	fallback bool
}
fn (mut services TestServices) set_registry(assets AssetSource) !ThemeRegistry {
	services.asset_count = assets.files.len
	first := arc.new(Theme{id: 'first', name: 'First', styles: new_theme_styles()})
	if services.fallback {
		return ThemeRegistry{themes: [first], default_icon: arc.new(IconTheme{name: 'icons'})}
	}
	return ThemeRegistry{themes: [first, arc.new(Theme{id: 'dark', name: default_dark_theme, styles: new_theme_styles()})], default_icon: arc.new(IconTheme{name: 'icons'})}
}
fn (mut services TestServices) init_font_family_cache() { services.font_calls++ }

fn test_init_prefers_default_and_transfers_assets() {
	mut services := TestServices{}
	mut app := new_app(.vibrant_light)
	init(all_themes(AssetSource{files: {'theme.json': '{}'.bytes()}}), mut app, mut services) or { panic(err) }
	assert services.asset_count == 1 && services.font_calls == 1
	assert global_system_appearance(&app).appearance == .light
	assert app.theme().get().name == default_dark_theme
	assert global_icon_theme(&app).get().name == 'icons'
	update_theme(mut app, arc.new(Theme{name: 'Replacement', styles: new_theme_styles()}))
	assert app.theme().get().name == 'Replacement'
	update_icon_theme(mut app, arc.new(IconTheme{name: 'Changed icons'}))
	assert global_icon_theme(&app).get().name == 'Changed icons'
}

fn test_base_and_registry_fallback() {
	mut services := TestServices{fallback: true}
	mut app := new_app(.dark)
	init(just_base(), mut app, mut services) or { panic(err) }
	assert services.asset_count == 0
	assert app.theme().get().name == 'First'
	assert !global_system_appearance(&app).appearance.is_light()
	assert appearance_from_window(.vibrant_dark) == .dark
	assert appearance_from_window(.light) == .light
	assert default_system_appearance().appearance == .dark
}

fn test_corner_rounding_and_darkening_are_exact() {
	decorations := Decorations{top_left: 1, top_right: 2, bottom_left: 3, bottom_right: 4}
	for mask in 0 .. 16 {
		tiling := Tiling{top: mask & 1 != 0, left: mask & 2 != 0, bottom: mask & 4 != 0, right: mask & 8 != 0}
		actual := decorations.rounded_client_corners(tiling)
		assert actual.top_left == if !tiling.top && !tiling.left { f32(10) } else { f32(1) }
		assert actual.top_right == if !tiling.top && !tiling.right { f32(10) } else { f32(2) }
		assert actual.bottom_left == if !tiling.bottom && !tiling.left { f32(10) } else { f32(3) }
		assert actual.bottom_right == if !tiling.bottom && !tiling.right { f32(10) } else { f32(4) }
	}
	light := Theme{appearance: .light, styles: new_theme_styles()}
	dark := Theme{appearance: .dark, styles: new_theme_styles()}
	assert light.darken(Hsla{l: 0.5}, 0.2, 0.1).l == f32(0.3)
	assert dark.darken(Hsla{l: 0.5}, 0.2, 0.1).l == f32(0.4)
	assert dark.darken(Hsla{l: 0.05}, 0.2, 0.1).l == 0
	assert dark.darken(Hsla{l: 0.9}, -0.2, -0.2).l > 1
	assert light.appearance() == .light
	assert dark.window_background_appearance() == .opaque
}

struct TestDecoder { mut: seen []u8 fail bool }
fn (mut decoder TestDecoder) from_slice(bytes &[]u8) !IconThemeFamilyContent {
	decoder.seen = bytes.clone()
	if decoder.fail { return error('schema decoder rejected input') }
	return IconThemeFamilyContent{name: 'Icons', author: 'Author'}
}
fn test_icon_decoder_receives_borrowed_bytes_and_propagates_errors() {
	bytes := '{ /* lenient */ "name": "Icons", }'.bytes()
	mut decoder := TestDecoder{}
	family := deserialize_icon_theme(&bytes, mut decoder) or { panic(err) }
	assert family.name == 'Icons' && decoder.seen == bytes
	decoder.fail = true
	if _ := deserialize_icon_theme(&bytes, mut decoder) { assert false }
}

fn test_theme_destructor_releases_original_shared_syntax_owner() {
	mut syntax := arc.new(SyntaxTheme{values: {'keyword': 'blue'}})
	mut theme := Theme{
		id: 'owned-id'.to_owned()
		name: 'owned-name'.to_owned()
		styles: ThemeStyles{
			syntax: syntax.clone()
			colors: ThemeColors{values: {'text': Hsla{l: 0.5}}}
			accents: AccentColors{values: [Hsla{l: 0.7}]}
		}
	}
	assert syntax.strong_count() == 2
	theme.drop()
	assert syntax.strong_count() == 1
	theme.drop()
	assert syntax.get().values['keyword'] == 'blue'
	syntax.drop()
}
