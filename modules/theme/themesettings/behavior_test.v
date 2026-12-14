// SPDX-License-Identifier: GPL-3.0-or-later
// vtest vflags: -ownership
module themesettings

import modules.theme.icontheme
import math
import sync.arc
import modules.settings.themecontent
import modules.theme.themeschema

struct FixturePalette {}

fn (_ FixturePalette) palette(appearance themeschema.Appearance) !Palette {
	background := themeschema.Hsla{ l: if appearance == .light { f32(0.9) } else { f32(0.1) }, a: 1 }
	return Palette{
		status:  StatusColors{ error: sample_color('#0f0'), warning: sample_color('#00f') }
		colors:  ThemeColors{ background: background, text: sample_color('#fff') }
		players: PlayerColors{
			colors: [
				PlayerColor{ cursor: sample_color('#f00'), background: sample_color('#0f0'), selection: sample_color('#00f') },
				PlayerColor{ cursor: sample_color('#fff') },
			]
		}
		accents: [sample_color('#123'), sample_color('#456')]
	}
}

fn sample_color(text string) themeschema.Hsla {
	return themeschema.try_parse_color(&text) or { panic(err) }
}

fn sample_style(text string) ThemeStyleContent {
	return theme_style_content_from_json(&text) or { panic(err) }
}

fn sample_theme(name string, appearance themeschema.Appearance, text string) Theme {
	content := ThemeContent{ name: name, appearance: appearance, style: sample_style(text) }
	provider := PaletteProvider(FixturePalette{})
	return refine_theme(&content, &provider) or { panic(err) }
}

struct RecordingDiagnostics {
mut:
	errors   []string
	warnings []string
}

fn (mut log RecordingDiagnostics) error(text string) { log.errors << text }

fn (mut log RecordingDiagnostics) warn(text string) { log.warnings << text }

struct FixtureAssets {
	paths    []string
	contents map[string]string
	failures []string
}

fn (assets &FixtureAssets) list(prefix &string) ![]string {
	assert *prefix == 'themes/'
	return assets.paths.clone()
}

fn (assets &FixtureAssets) load(path &string) !AssetBytes {
	if *path in assets.failures { return error('asset failed: ${path}') }
	if text := assets.contents[*path] { return AssetBytes{ contents: text.bytes() } }
	return AssetBytes{}
}

struct RecordingRuntime {
mut:
	events []string
	themes []arc.Arc[Theme]
	icons  []arc.Arc[icontheme.IconTheme]
}

fn (mut runtime RecordingRuntime) initialize_themes(mode LoadThemes, mut _ ThemeRegistry) ! {
	runtime.events << 'init:${mode}'
}

fn (mut runtime RecordingRuntime) install_provider(_ ThemeSettingsProviderImpl) {
	runtime.events << 'provider'
}

fn (mut runtime RecordingRuntime) observe_settings_store_detached() ! {
	runtime.events << 'observe:detached'
}

fn (mut runtime RecordingRuntime) update_theme(theme arc.Arc[Theme]) {
	runtime.events << 'theme:${theme.get().name}'
	for mut old in runtime.themes { old.drop() }
	runtime.themes = [theme]
}

fn (mut runtime RecordingRuntime) update_icon_theme(theme arc.Arc[icontheme.IconTheme]) {
	runtime.events << 'icon:${*theme.get().name.get()}'
	for mut old in runtime.icons { old.drop() }
	runtime.icons = [theme]
}

fn (mut runtime RecordingRuntime) reset_font_size(kind FontKind) {
	runtime.events << 'reset:${kind}'
}

fn (mut runtime RecordingRuntime) set_buffer_font_size(size f32) {
	runtime.events << 'buffer:${size}'
}

fn (mut runtime RecordingRuntime) refresh_windows() { runtime.events << 'refresh' }

fn sample_app() App {
	return App{
		settings:          ThemeSettings{
			ui_font:     Font{ family: 'UI family'.to_owned() }
			buffer_font: Font{ family: 'Buffer family'.to_owned() }
			theme:       themecontent.theme_static(themecontent.theme_name('One Dark'.to_owned()))
			icon_theme:  themecontent.icon_theme_static(themecontent.icon_theme_name('Zed (Default)'.to_owned()))
		}
		system_appearance: .dark
		registry:          ThemeRegistry{
			themes:      [arc.new(sample_theme('One Dark'.to_owned(), .dark, '{}')),
				arc.new(sample_theme('One Light'.to_owned(), .light, '{}'))]
			icon_themes: [icontheme.default_icon_theme()]
			palettes:    FixturePalette{}
			assets:      FixtureAssets{}
		}
		runtime:           RecordingRuntime{}
		diagnostics:       RecordingDiagnostics{}
	}
}

fn recorded(cx &App) []string {
	if cx.runtime is RecordingRuntime { return cx.runtime.events.clone() }
	panic('wrong fixture runtime')
}

fn errors(cx &App) []string {
	if cx.diagnostics is RecordingDiagnostics { return cx.diagnostics.errors.clone() }
	panic('wrong fixture diagnostics')
}

fn test_player_and_accent_overrides_keep_invalid_existing_values_and_append_defaults() {
	mut players := PlayerColors{ colors: [PlayerColor{ cursor: sample_color('#fff'), background: sample_color('#123'), selection: sample_color('#456') }] }
	style := sample_style('{"players":[{"cursor":"#f00","background":"invalid"},{"selection":"#0f0"},{}],"accents":[null,"invalid","#00f","#fff"]}')
	merge_player_colors(mut players, &style.players)
	assert players.colors.len == 3
	assert players.colors[0].cursor == sample_color('#f00')
	assert players.colors[0].background == sample_color('#123')
	assert players.colors[0].selection == sample_color('#456')
	assert players.colors[1].cursor == themeschema.Hsla{}
	assert players.colors[1].selection == sample_color('#0f0')
	assert players.colors[2] == PlayerColor{}
	assert style.players[0].cursor or { panic('missing cursor') } == '#f00'
	mut accents := AccentColors{ colors: arc.new([sample_color('#123')]) }
	mut old := accents.colors.downgrade()
	merge_accent_colors(mut accents, &style.accents)
	assert old.upgrade() == none
	assert *accents.colors.get() == [sample_color('#00f'), sample_color('#fff')]
	invalid := sample_style('{"accents":[null,"invalid"]}')
	retained := accents.colors.clone()
	merge_accent_colors(mut accents, &invalid.accents)
	assert arc.ptr_eq(&retained, &accents.colors)
	empty := sample_style('{}')
	merge_player_colors(mut players, &empty.players)
	merge_accent_colors(mut accents, &empty.accents)
	assert players.colors.len == 3
	assert arc.ptr_eq(&retained, &accents.colors)
	old.drop()
}

fn test_refinement_combines_palettes_status_defaults_players_colors_syntax_and_window() {
	for appearance in [themeschema.Appearance.light, .dark] {
		content := ThemeContent{ name: 'custom'.to_owned(), appearance: appearance, style: sample_style('{"error":"#f008","error.border":"bad","created":"#0f0","background":"bad","players":[{"selection":"#123"}],"accents":["#f00",null,"bad"],"syntax":{"z":{"color":"bad","background_color":"#fff","font_style":"italic","font_weight":700},"a":{"color":"#0f0"}},"background.appearance":"blurred"}') }
		provider := PaletteProvider(FixturePalette{})
		theme := refine_theme(&content, &provider) or { panic(err) }
		assert theme.appearance == appearance && theme.name == 'custom' && theme.id.len == 36
		assert theme.styles.colors.background.l == if appearance == .light {
			f32(0.9)
		} else {
			f32(0.1)
		}
		assert theme.styles.status.error == sample_color('#f008')
		assert math.abs(theme.styles.status.error_background.a - sample_color('#f008').a * 0.25) < 0.00001
		assert theme.styles.colors.element_selection_background == themeschema.Hsla{ ...sample_color('#123'), a: 0.25 }
		assert theme.styles.colors.version_control_added == sample_color('#0f0')
		assert *theme.styles.accents.colors.get() == [sample_color('#f00')]
		assert theme.styles.window_background_appearance == .blurred
		assert theme.styles.syntax.get().highlights[0].token == 'z'
		assert theme.styles.syntax.get().highlights[0].style.color == none
		assert theme.styles.syntax.get().highlights[0].style.font_style or { panic('missing') } == .italic
		assert theme.styles.syntax.get().highlights[0].style.font_weight or { panic('missing') } == f32(700)
		assert theme.styles.syntax.get().highlights[0].style.background_color or { panic('missing') } == sample_color('#fff')
		assert content.style.syntax.len == 2
	}
}

fn test_user_deserialization_lenient_input_deprecation_and_strict_rejections() {
	mut log := RecordingDiagnostics{}
	bytes := '{/* author */"name":"Family","author":"A","themes":[{"name":"T","appearance":"dark","style":{"scrollbar_thumb.background":"#f00",},},],}'.bytes()
	family := deserialize_user_theme(&bytes, mut log) or { panic(err) }
	assert family.name == 'Family' && family.themes.len == 1
	assert log.warnings.len == 1 && log.warnings[0].contains('Theme "T"')
	for text in ['{"name":"A","name":"B","author":"A","themes":[]}', '{"name":"A","author":"A"}',
		'{"name":"A","author":"A","themes":[{"name":"T","appearance":"sepia","style":{}}]}',
		'{name:"A",author:"A",themes:[]}', '{"name":"A","author":"A","themes":[],"unknown":NaN}',
		'/* never closed'] {
		data := text.bytes()
		if _ := deserialize_user_theme(&data, mut log) {
			assert false
		}
	}
	positional := '["Array family","Author",[["Array theme","light",{}]]]'.bytes()
	value := deserialize_user_theme(&positional, mut log) or { panic(err) }
	assert value.themes[0].name == 'Array theme'
	invalid := [u8(0xff)]
	if _ := deserialize_user_theme(&invalid, mut log) {
		assert false
	}
}

fn test_bundled_and_user_loading_filter_errors_and_share_registry_themes() {
	mut registry := ThemeRegistry{
		palettes: FixturePalette{}
		assets:   FixtureAssets{
			paths:    ['themes/readme.txt', 'themes/missing.json', 'themes/io.json', 'themes/bad.json',
				'themes/lenient.json', 'themes/good.json']
			failures: ['themes/io.json']
			contents: {
				'themes/readme.txt':   'not JSON'
				'themes/bad.json':     'invalid'
				'themes/lenient.json': '{"name":"F","author":"A","themes":[],}'
				'themes/good.json':    '{"name":"F","author":"A","themes":[{"name":"T","appearance":"dark","style":{}}]}'
			}
		}
	}
	mut log := RecordingDiagnostics{}
	load_bundled_themes(mut registry, mut log)
	assert registry.themes.len == 1 && registry.families.len == 1
	assert log.errors.len == 3
	assert log.errors[1].contains('failed to parse theme at path "themes/bad.json"')
	name := 'T'
	first := registry.get(&name) or { panic(err) }
	second := registry.get(&name) or { panic(err) }
	assert arc.ptr_eq(&first, &second)
	assert arc.ptr_eq(&first, &registry.families[0].themes[0])
	bytes := '{"name":"New","author":"Author","themes":[{"name":"T","appearance":"light","style":{}}]}'.bytes()
	load_user_theme(mut registry, &bytes, mut log) or { panic(err) }
	replacement := registry.get(&name) or { panic(err) }
	assert !arc.ptr_eq(&first, &replacement)
	assert replacement.get().appearance == .light && first.get().appearance == .dark
	assert registry.themes.len == 1 && registry.families.len == 2
}

fn test_configured_fallbacks_logging_and_overrides_preserve_or_replace_arc_identity() {
	mut cx := sample_app()
	direct := configured_theme(mut cx)
	assert arc.ptr_eq(&direct, &cx.registry.themes[0])
	cx.settings.theme = themecontent.theme_static(themecontent.theme_name('missing'.to_owned()))
	cx.system_appearance = .light
	fallback := configured_theme(mut cx)
	assert fallback.get().name == 'One Light' && errors(&cx).len == 0
	cx.registry.extensions_loaded = true
	cx.registry.themes[1].drop()
	cx.registry.themes.delete(1)
	dark := configured_theme(mut cx)
	assert dark.get().name == 'One Dark' && errors(&cx).len == 1
	cx.settings.icon_theme = themecontent.icon_theme_static(themecontent.icon_theme_name('missing icons'.to_owned()))
	icon := configured_icon_theme(mut cx)
	assert *icon.get().name.get() == 'Zed (Default)' && errors(&cx).len == 2
	cx.settings.experimental_theme_overrides = [sample_style('{"text":"#f00","syntax":{"keyword":{"color":"#f00","font_style":"italic"}}}')]
	cx.settings.theme_overrides['One Dark'] = sample_style('{"text":"#0f0","syntax":{"keyword":{"background_color":"#fff"}}}')
	modified := configured_theme(mut cx)
	assert !arc.ptr_eq(&modified, &direct)
	assert modified.get().styles.colors.text == sample_color('#0f0')
	assert direct.get().styles.colors.text == sample_color('#fff')
	assert modified.get().styles.syntax.get().highlights[0].style.color or { panic('missing') } == sample_color('#f00')
	assert modified.get().styles.syntax.get().highlights[0].style.background_color or { panic('missing') } == sample_color('#fff')
}

fn test_init_and_observer_reset_all_six_fonts_and_only_changed_themes() {
	mut cx := sample_app()
	init(.default_only, mut cx) or { panic(err) }
	assert recorded(&cx) == ['init:default_only', 'provider', 'theme:One Dark', 'icon:Zed (Default)',
		'observe:detached']
	cx.settings_changed()
	assert recorded(&cx).len == 5
	cx.adjustments = FontAdjustments{ buffer: 20, ui: 21, agent_ui: 22, agent_buffer: 23, git_commit_buffer: 24, markdown_preview: 25 }
	cx.settings.sizes = FontSizes{ buffer: 15, ui: 16, agent_ui: 17, agent_buffer: 18, git_commit_buffer: 19, markdown_preview: 20 }
	cx.settings_changed()
	assert recorded(&cx)[5..] == ['reset:buffer', 'refresh', 'reset:ui', 'refresh', 'reset:agent_ui',
		'refresh', 'reset:agent_buffer', 'refresh', 'reset:git_commit_buffer', 'refresh',
		'reset:markdown_preview', 'refresh']
	assert cx.adjustments == FontAdjustments{}
	before := recorded(&cx).len
	cx.settings_changed()
	assert recorded(&cx).len == before
	cx.settings.experimental_theme_overrides = [sample_style('{"text":"#f00"}')]
	cx.settings_changed()
	assert recorded(&cx)[before..] == ['theme:One Dark', 'refresh']
	stable := recorded(&cx).len
	cx.settings.experimental_theme_overrides = [sample_style('{"text":"#f00"}')]
	cx.settings_changed()
	assert recorded(&cx).len == stable
	cx.settings.theme_overrides['One Dark'] = sample_style('{"text":"#0f0"}')
	cx.settings_changed()
	assert cx.current_theme[0].get().styles.colors.text == sample_color('#0f0')
	cx.settings.icon_theme = themecontent.icon_theme_static(themecontent.icon_theme_name('missing'.to_owned()))
	last := recorded(&cx).len
	cx.settings_changed()
	assert recorded(&cx)[last..] == ['icon:Zed (Default)', 'refresh']
}

fn test_dynamic_appearance_selection_and_all_theme_loading() {
	mut cx := sample_app()
	cx.settings.theme = themecontent.theme_dynamic(.system, themecontent.theme_name('One Light'.to_owned()), themecontent.theme_name('One Dark'.to_owned()))
	cx.registry.assets = FixtureAssets{
		paths:    ['themes/new.json']
		contents: {
			'themes/new.json': '{"name":"Extra","author":"A","themes":[{"name":"Extra","appearance":"dark","style":{}}]}'
		}
	}
	init(.all, mut cx) or { panic(err) }
	assert cx.registry.themes.len == 3 && cx.current_theme[0].get().name == 'One Dark'
	cx.system_appearance = .light
	cx.settings_changed()
	assert cx.current_theme[0].get().name == 'One Light'
	cx.settings.theme = themecontent.theme_dynamic(.dark, themecontent.theme_name('One Light'.to_owned()), themecontent.theme_name('One Dark'.to_owned()))
	cx.settings_changed()
	assert cx.current_theme[0].get().name == 'One Dark'
}

fn test_each_font_setting_independently_resets_and_optional_absence_counts_as_change() {
	mut cx := sample_app()
	init(.default_only, mut cx) or { panic(err) }
	for kind in [FontKind.buffer, .ui, .agent_ui, .agent_buffer, .git_commit_buffer, .markdown_preview] {
		before := recorded(&cx).len
		match kind {
			.buffer { cx.settings.sizes.buffer = 17 }
			.ui { cx.settings.sizes.ui = 18 }
			.agent_ui { cx.settings.sizes.agent_ui = 19 }
			.agent_buffer { cx.settings.sizes.agent_buffer = 20 }
			.git_commit_buffer { cx.settings.sizes.git_commit_buffer = 21 }
			.markdown_preview { cx.settings.sizes.markdown_preview = 22 }
		}
		cx.settings_changed()
		assert recorded(&cx)[before..] == ['reset:${kind}']
	}
	before := recorded(&cx).len
	cx.settings.sizes.agent_ui = none
	cx.settings_changed()
	assert recorded(&cx)[before..] == ['reset:agent_ui']
}

fn test_provider_borrows_actual_fonts_and_scroll_changes_are_temporary_and_clamped() {
	mut cx := sample_app()
	assert ui_font(&cx).family == 'UI family'
	assert buffer_font(&cx).family == 'Buffer family'
	assert ui_font(&cx) == &cx.settings.ui_font
	assert buffer_font(&cx) == &cx.settings.buffer_font
	assert ui_density(&cx) == .default_
	cx.adjustments.ui = 120
	assert ui_font_size(&cx) == 100
	adjust_buffer_font_size_for_scroll(ScrollDelta{ kind: .pixels, x: 900, y: 0 }, mut cx)
	assert recorded(&cx).len == 0
	adjust_buffer_font_size_for_scroll(ScrollDelta{ kind: .lines, y: 0.01 }, mut cx)
	assert buffer_font_size(&cx) == 15 && cx.settings.sizes.buffer == 14
	adjust_buffer_font_size_for_scroll(ScrollDelta{ kind: .pixels, y: -400 }, mut cx)
	assert buffer_font_size(&cx) == 14
	cx.adjustments.buffer = 100
	increase_buffer_font_size(mut cx)
	assert buffer_font_size(&cx) == 100
	cx.adjustments.buffer = 6
	decrease_buffer_font_size(mut cx)
	assert buffer_font_size(&cx) == 6 && cx.settings.sizes.buffer == 14
}

fn test_theme_clone_shares_native_style_owners_and_final_drop_expires_weak() {
	mut original := sample_theme('Shared'.to_owned(), .dark, '{}')
	mut weak := original.styles.syntax.downgrade()
	mut copy := original.clone()
	assert arc.ptr_eq(&original.styles.syntax, &copy.styles.syntax)
	assert arc.ptr_eq(&original.styles.accents.colors, &copy.styles.accents.colors)
	original.drop()
	assert copy.styles.syntax.strong_count() == 1
	copy.drop()
	assert weak.upgrade() == none
	weak.drop()
}

fn test_color_only_override_keeps_syntax_and_accent_allocations_shared() {
	mut original := arc.new(sample_theme('Shared'.to_owned(), .dark, '{"syntax":{"z":{"color":"#fff"},"a":{"color":"#f00"}}}'))
	settings := ThemeSettings{ experimental_theme_overrides: [sample_style('{"text":"#0f0"}')] }
	mut changed := settings.apply_theme_overrides(original.clone())
	assert !arc.ptr_eq(&original, &changed)
	assert arc.ptr_eq(&original.get().styles.syntax, &changed.get().styles.syntax)
	assert arc.ptr_eq(&original.get().styles.accents.colors, &changed.get().styles.accents.colors)
	assert changed.get().styles.syntax.get().highlights[0].token == 'z'
	assert changed.get().styles.syntax.get().highlights[1].token == 'a'
	assert original.get().styles.colors.text == sample_color('#fff')
	assert changed.get().styles.colors.text == sample_color('#0f0')
	changed.drop()
	assert original.get().styles.syntax.strong_count() == 1
	original.drop()
}
