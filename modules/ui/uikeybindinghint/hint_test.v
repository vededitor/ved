// vtest vflags: -ownership
module uikeybindinghint

import math
import modules.gpui.gpuicolor
import modules.ui.uikeybinding
import sync.arc

fn px_rems(px f32) f32 { return px / 16 }
fn key() uikeybinding.KeyBinding {
	input := 'ctrl-s'
	return uikeybinding.keybinding(&input)
}
fn context(appearance Appearance) RenderContext {
	return RenderContext{theme: Theme{appearance: appearance, text: gpuicolor.white(),
		text_accent: gpuicolor.red(), text_disabled: gpuicolor.opaque_grey(0.5, 1)},
		small_text_rems: 0.875, window_rem_size: 16, buffer_font: 'Buffer Mono', px_to_rems: px_rems}
}

fn test_consuming_builders_and_render_style() {
	window := uikeybinding.BindingWindow{}
	app := uikeybinding.App{}
	cx := context(.light)
	hint := new(key(), gpuicolor.black()).prefix('Save:'.to_owned()).suffix('file'.to_owned()).size(16)
	rendered := hint.render(&window, &app, &cx)
	assert rendered.prefix or { panic('prefix') } == 'Save:'
	assert rendered.suffix or { panic('suffix') } == 'file'
	assert rendered.text_size_px == 16
	assert rendered.keybinding_size_rems == 0.875
	assert rendered.italic && rendered.font_family == 'Buffer Mono'
	assert rendered.shadow.x == 0 && rendered.shadow.y == 1
	assert rendered.shadow.color.a == 0.04
	assert rendered.border_width_px == 1 && rendered.badge_horizontal_padding_rems == 0.125
	assert !rendered.binding.empty
	assert rendered.binding.groups.len == 1
}

fn test_dark_theme_default_size_and_clearing_size() {
	window := uikeybinding.BindingWindow{}
	app := uikeybinding.App{}
	cx := context(.dark)
	hint := with_suffix(key(), 'Paste', gpuicolor.black()).size(28).size(none)
	rendered := hint.render(&window, &app, &cx)
	assert rendered.text_size_px == 14
	assert rendered.keybinding_size_rems == 0.75
	assert rendered.shadow.color.a == 0.08
	assert math.abs(rendered.border_color.l - 0.16) < 0.00001
	assert math.abs(rendered.background_color.l - 0.05) < 0.00001
	assert rendered.prefix == none
}

fn test_preview_and_translated_documentation_examples() {
	app := uikeybinding.App{}
	preview := preview(&app, &Theme{})
	assert preview.examples.len == 6
	assert preview.examples[0].group == 'Basic'
	assert preview.examples[5].label == 'Large'
	window := uikeybinding.BindingWindow{}
	cx := context(.light)
	// V equivalent of the source's prefix/size documentation example.
	example := with_prefix('Save:', key(), gpuicolor.black()).size(14)
	result := example.render(&window, &app, &cx)
	assert result.prefix or { panic('prefix') } == 'Save:'
	assert result.text_size_px == 14
	missing := MissingPainter{}
	missing.paint(&result) or { assert err.msg().contains('not connected'); return }
	assert false
}

fn rendered_hint_owner_scope(visible bool) arc.Weak[uikeybinding.KeystrokeList] {
	binding := key()
	weak := match binding.source {
		uikeybinding.StrokeSource { binding.source.items.downgrade() }
		else { panic('fixture must contain owned keystrokes') }
	}
	window := uikeybinding.BindingWindow{}
	app := uikeybinding.App{visible: visible}
	cx := context(.light)
	hint := new(binding, gpuicolor.black()).prefix('Save:')
	result := hint.render(&window, &app, &cx)
	assert result.binding.empty == !visible
	return weak
}
fn test_consumed_hint_releases_original_shared_keybinding() {
	weak := rendered_hint_owner_scope(true)
	assert weak.upgrade() == none
	hidden_weak := rendered_hint_owner_scope(false)
	assert hidden_weak.upgrade() == none
}

fn test_borrowed_renderer_preserves_sibling_render_decisions() {
	window := uikeybinding.BindingWindow{}
	linux_app := uikeybinding.App{platform: .linux}
	mac_app := uikeybinding.App{platform: .mac}
	// Label style chooses its own default color and has no vertical padding.
	label := key().style(.label).size(0.75)
	label_result := render_binding(&label, &window, &linux_app)
	assert label_result.vertical_padding == 0
	assert label_result.debug_selector == 'KEY_BINDING-s'
	assert label_result.groups[0][0].kind == .label
	assert label_result.groups[0][0].color == .default_color
	assert label_result.groups[0][0].text == 'Ctrl-S'
	assert label_result.groups[0][0].size == 0.75
	drop_owned(label)
	// Disabled overrides an explicit color; rendering uses the current App
	// platform even if the binding's accessibility platform is different.
	mac := key().platform_style(.windows).disabled(true).color(.custom).size(0.5)
	mac_result := render_binding(&mac, &window, &mac_app)
	assert mac_result.vertical_padding == 0.125
	assert mac_result.groups[0].len == 2
	assert mac_result.groups[0][0].kind == .icon
	assert mac_result.groups[0][0].icon or { panic('control icon') } == .control
	assert mac_result.groups[0][0].color == .disabled
	assert mac_result.groups[0][1].text == 'S'
	drop_owned(mac)
	// Vim mode keeps multi-stroke grouping and labels on the Mac platform.
	input := 'ctrl-k ctrl-s'
	vim := uikeybinding.keybinding(&input).vim_mode(true)
	vim_result := render_binding(&vim, &window, &mac_app)
	assert vim_result.debug_selector == 'KEY_BINDING-k s'
	assert vim_result.groups.len == 2
	assert vim_result.groups[0][0].kind == .key
	assert vim_result.groups[0][0].text == 'ctrl-k'
	assert vim_result.groups[1][0].text == 'ctrl-s'
	assert vim_result.groups[0][0].color == .muted
	drop_owned(vim)
	// Action lookup still resolves through the sibling's window precedence.
	action := 'menu::Confirm'
	action_binding := uikeybinding.for_action(&action, &linux_app)
	missing := render_binding(&action_binding, &window, &linux_app)
	assert missing.empty
	resolved_window := uikeybinding.BindingWindow{bindings: [uikeybinding.Binding{
		action: action.clone(), keystrokes: [uikeybinding.Keystroke{key: 'return'}]
	}]}
	resolved := render_binding(&action_binding, &resolved_window, &linux_app)
	assert !resolved.empty
	assert resolved.debug_selector == 'KEY_BINDING-return'
	drop_owned(action_binding)
}
