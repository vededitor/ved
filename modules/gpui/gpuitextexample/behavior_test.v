// vtest vflags: -ownership
module gpuitextexample

import sync.arc

fn near(left f32, right f32) bool { delta := left - right; return delta > -0.0001 && delta < 0.0001 }
fn element_text(element &Element) string { text := element.text or { return '' }; return text.get().clone() }

fn update_global(mut global GlobalTextContext) {
	{
		slot := global.deref_mut()
		assert slot.get().font_size == 16
	}
	global.value = arc.new(TextContext{font_size: 28, line_height: 2, type_scale: 1.5})
}

fn test_context_defaults_shared_clone_and_exclusive_global_replacement() {
	mut app := new_app()
	assert get_global(&app).get().font_size == 16
	assert near(app.text_context().get().line_height, 1.3) && near(app.text_context().get().type_scale, 1.33)
	cloned := app.global.clone()
	assert arc.ptr_eq(cloned.deref(), app.text_context())
	update_global(mut app.global)
	assert app.text_context().get().font_size == 28
	assert cloned.deref().get().font_size == 16
	theme := default_specimen_theme()
	assert theme.bg == white() && theme.fg == black()
	assert theme.invert().bg == black() && theme.invert().fg == white()
}

fn test_specimen_scaling_inversion_clone_and_all_length_units() {
	app := new_app()
	specimen := new_specimen(7).scale(2).invert()
	copy := specimen.clone()
	assert specimen.equals(&copy)
	view := specimen.render(18, &app)
	assert view.id == 'specimen-7' && view.text_size == 32 && view.padding_pixels == 10
	assert (view.background or { panic('missing bg') }) == black()
	assert (view.foreground or { panic('missing fg') }) == white()
	assert element_text(&view) == 'The quick brown fox jumps over the lazy dog'
	assert (copy.invert().render(18, &app).background or { panic('missing bg') }) == white()
	for unit in [DefiniteUnit.pixels, .rems, .fraction] {
		overridden := Specimen{id: 'override', text: arc.new('text'),
			text_style: TextStyle{font_size: AbsoluteLength{value: 2, unit: .rems}, line_height: DefiniteLength{value: 3, unit: unit}}}
		rendered := overridden.render(10, &app)
		assert rendered.text_size == 20
		assert rendered.line_height == if unit == .rems { f32(30) } else { f32(3) }
	}
	assert AbsoluteLength{value: 13}.to_pixels(20) == 13
}

fn test_character_grid_exact_strings_rows_padding_and_ignored_fields() {
	characters := character_strings()
	assert characters.len == 149 && 'O' !in characters && 'o' !in characters
	assert characters[0] == '1' && characters.last() == '👎' && 'öẋ' in characters
	grid := CharacterGrid{scale_value: 90, inverted: true, text_style: TextStyle{font_size: AbsoluteLength{value: 500}}}.render()
	assert grid.children.len == 8
	for row in grid.children { assert row.children.len == 20 }
	assert element_text(&grid.children[0].children[0]) == '1'
	assert grid.children[0].children[0].size_pixels == 62 && grid.children[0].children[0].text_size == 24
	assert grid.children[0].children[0].line_height == 1
	assert (grid.children[0].children[0].background or { panic('missing bg') }) == black()
	for index in 9 .. 20 { assert grid.children[7].children[index].styles == ['flex_1'] }
}

fn test_example_complete_tree_specimen_id_progression_and_unicode_samples() {
	app := new_app()
	mut example := new_text_example()
	view := example.render(16, &app)
	assert view.children.len == 3 && view.children[1].id == 'text-example'
	assert view.children[2].width_pixels == 240
	samples := &view.children[1].children[0].children
	assert samples.len == 3
	assert element_text(&(*samples)[0]) == 'CJK: 中文「日本語」한글'
	assert element_text(&(*samples)[1]) == sample_lines()[1]
	assert element_text(&(*samples)[2]) == sample_lines()[2]
	specimens := &view.children[1].children[2].children
	assert specimens.len == 18 && (*specimens)[0].id == 'specimen-1' && (*specimens)[17].id == 'specimen-18'
	assert near((*specimens)[0].text_size, f32(16) / (f32(1.33) * f32(1.33)))
	assert (*specimens)[4].text_size == 16
	assert example.next_id_value == 18
	second := example.render(16, &app)
	assert second.children[1].children[2].children[0].id == 'specimen-19'
	assert example.next_id_value == 36
}

fn test_font_button_cycles_all_families_and_notifies() {
	app := new_app()
	mut example := new_text_example()
	mut context := EventContext{}
	view := example.render(16, &app)
	button_view := &view.children[0].children[0]
	assert button_view.id == '.ZedMono' && near(button_view.active_opacity, 0.8)
	for expected in ['.SystemUIFont', 'Menlo', 'Monaco', 'Courier New', '.ZedMono'] {
		invoke_click(button_view, mut example, mut context)
		assert *example.font_family.get() == expected
	}
	example.font_family = arc.new('unknown family')
	invoke_click(button_view, mut example, mut context)
	assert *example.font_family.get() == '.ZedMono' && context.notifications == 6
}

struct TestPlatform {
mut:
	events []string
	fonts_available bool = true
	font_add_fails bool
	menus []Menu
	assets []FontAsset
	globals []GlobalTextContext
	options []WindowOptions
}

fn (mut platform TestPlatform) run_application(callback ApplicationCallback) ! { platform.events << 'run'; callback(mut platform)! }
fn (mut platform TestPlatform) load_fonts() !bool { platform.events << 'load_fonts'; return platform.fonts_available }
fn (mut platform TestPlatform) set_menus(menus []Menu) ! { platform.events << 'menus'; platform.menus = menus }
fn (mut platform TestPlatform) add_fonts(assets []FontAsset) ! {
	platform.events << 'add_fonts'
	platform.assets = assets
	if platform.font_add_fails { return error('font already registered') }
}
fn (mut platform TestPlatform) init_colors() ! { platform.events << 'colors' }
fn (mut platform TestPlatform) set_global(global GlobalTextContext) ! { platform.events << 'global'; platform.globals << global }
fn (mut platform TestPlatform) open_window(options WindowOptions, example TextExample) !WindowHandle {
	platform.events << 'window'
	platform.options << options
	assert example.next_id_value == 0 && *example.font_family.get() == '.ZedMono'
	return WindowHandle{id: 42}
}
fn (mut platform TestPlatform) activate(window WindowHandle, active bool) ! { assert window.id == 42 && active; platform.events << 'activate' }
fn (mut platform TestPlatform) web_init() ! { platform.events << 'web_init' }

fn test_native_startup_exact_order_font_failure_tolerance_and_window_settings() {
	mut platform := TestPlatform{font_add_fails: true}
	native_main(mut platform) or { panic(err) }
	assert platform.events == ['run', 'load_fonts', 'menus', 'add_fonts', 'colors', 'global', 'window', 'activate']
	assert platform.menus.len == 1 && platform.menus[0].name == 'GPUI Typography'
	assert !platform.menus[0].disabled && platform.menus[0].items.len == 0
	assert platform.assets[0].path == 'assets/fonts/lilex/Lilex-Regular.ttf' && platform.assets[0].borrowed_static
	assert platform.globals[0].value.get().font_size == 16
	options := &platform.options[0]
	assert options.title == 'GPUI Typography' && options.x == 0 && options.y == 0
	assert options.width == 920 && options.height == 720 && options.windowed
	assert options.other_window_defaults && options.other_titlebar_defaults
}

fn test_web_startup_and_font_loader_early_return_and_missing_platform() {
	mut platform := TestPlatform{fonts_available: false}
	start(mut platform) or { panic(err) }
	assert platform.events == ['web_init', 'run', 'load_fonts']
	assert platform.menus.len == 0 && platform.options.len == 0
	mut missing := MissingPlatform{}
	mut failed := false
	run_example(mut missing) or { failed = true; assert err.msg().contains('not connected') }
	assert failed
}
