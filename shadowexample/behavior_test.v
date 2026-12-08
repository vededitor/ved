// SPDX-License-Identifier: Apache-2.0
module shadowexample

fn test_shape_helpers_and_source_label_radius_difference() {
	assert base().style.rounded_full
	assert base().style.width_rems == 4 && base().style.height_rems == 4
	assert square().style.radius_pixels == 0 && !square().style.rounded_full
	assert rounded_small().style.radius_pixels == 4
	assert rounded_medium().style.radius_pixels == 8
	// The source label says Rounded 16; its helper sets twelve pixels.
	assert rounded_large().style.radius_pixels == 12
	assert base().style.border_color.a == f32(0.1)
}

fn test_full_render_order_layout_and_fifty_examples() {
	view := Shadow{}
	tree := view.render()
	assert tree.id == 'shadow-example' && tree.style.overflow_y_scroll
	assert tree.style.width_full && tree.style.height_full && tree.style.text_xs
	assert tree.children.len == 1 && tree.children[0].children.len == 12
	expected := [5, 8, 5, 5, 3, 3, 4, 4, 4, 3, 5, 1]
	mut count := 0
	for i in 0 .. expected.len {
		row_node := &tree.children[0].children[i]
		assert row_node.children.len == expected[i]
		assert row_node.style.flex && row_node.style.border_bottom == 1
		count += row_node.children.len
	}
	assert count == 50
	assert tree.children[0].children[0].children[3].children[1].children[0].text == 'Rounded 16'
	assert tree.children[0].children[11].children[0].children[1].children[0].text == 'Drop + Inset'
	cell := &tree.children[0].children[0].children[0]
	assert cell.style.width_relative == f32(1) / f32(6)
	assert cell.children[0].style.padding_y_rems == 3
	assert cell.children[1].style.padding_rems == f32(0.25)
}

fn test_presets_use_existing_gpui_style_definitions() {
	assert preset_shadows('shadow_2xs')[0].blur_radius == 0
	assert preset_shadows('shadow_xs')[0].blur_radius == 2
	assert preset_shadows('shadow_sm').len == 2
	assert preset_shadows('shadow_md')[1].spread_radius == -2
	assert preset_shadows('shadow_lg')[0].blur_radius == 15
	assert preset_shadows('shadow_xl')[0].y == 20
	assert preset_shadows('shadow_2xl')[0].color.a == f32(0.25)
}

fn test_blur_spread_direction_multiple_and_inset_data() {
	view := Shadow{}
	tree := view.render()
	rows := &tree.children[0].children
	assert (*rows)[2].children[0].children[0].children[0].shadows[0].blur_radius == 0
	assert (*rows)[2].children[4].children[0].children[0].shadows[0].blur_radius == 16
	assert (*rows)[3].children[4].children[0].children[0].shadows[0].spread_radius == 16
	assert (*rows)[6].children[0].children[0].children[0].shadows[0].x == -8
	assert (*rows)[6].children[2].children[0].children[0].shadows[0].y == -8
	multiple := &(*rows)[9].children[0].children[0].children[0].shadows
	assert multiple.len == 4
	assert (*multiple)[1].x == 12 && (*multiple)[1].color.h == f32(60.0 / 360.0)
	assert (*multiple)[3].x == -12 && (*multiple)[3].spread_radius == 2
	for i in 0 .. 5 {
		assert (*rows)[10].children[i].children[0].children[0].shadows[0].inset
	}
	combined := &(*rows)[11].children[0].children[0].children[0].shadows
	assert combined.len == 2 && !(*combined)[0].inset && (*combined)[1].inset
}

fn test_owned_builder_preserves_nested_children() {
	node := Div{ id: 'test'.clone(), children: [Div{ text: 'retained'.clone() }] }
	updated := node.with_shadows([BoxShadow{ x: 8 }])
	assert updated.id == 'test' && updated.children[0].text == 'retained'
	assert updated.shadows[0].x == 8
}

fn no_op() ! {}

fn yes_fonts() bool { return true }

fn no_fonts() bool { return false }

fn check_window(options WindowOptions, root Div) ! {
	assert options.width == 1000 && options.height == 800
	assert options.centered && options.windowed
	assert root.id == 'shadow-example' && root.children[0].children.len == 12
}

fn check_activate(value bool) ! {
	assert value
}

fn fail_window(_ WindowOptions, root Div) ! {
	drop_owned(root)
	return error('window failed')
}

fn must_not_activate(_ bool) ! {
	assert false
}

fn must_not_window(_ WindowOptions, root Div) ! {
	drop_owned(root)
	assert false
}

fn test_native_and_web_entrypoint_adapters_and_failures() {
	host := AppHost{ begin_application: no_op, load_fonts: yes_fonts, open_window: check_window, activate: check_activate, web_init: no_op }
	assert main_entry(&host)!
	assert start(&host)!
	no_font_host := AppHost{ begin_application: no_op, load_fonts: no_fonts, open_window: must_not_window, activate: must_not_activate }
	assert !run_example(&no_font_host)!
	failing := AppHost{ begin_application: no_op, load_fonts: yes_fonts, open_window: fail_window, activate: must_not_activate }
	if _ := run_example(&failing) {
		assert false
	} else {
		assert err.msg() == 'window failed'
	}
	if _ := run_example(&AppHost{}) {
		assert false
	} else {
		assert err.msg().contains('missing')
	}
}
