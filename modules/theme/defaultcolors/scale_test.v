// SPDX-License-Identifier: GPL-3.0-or-later
// vtest vflags: -ownership
module defaultcolors

import sync.arc
import modules.theme.themecore

fn ramp(alpha f32) ColorScale {
	mut colors := []Hsla{}
	for i in 0 .. 12 {
		colors << Hsla{l: f32(i) / 11, a: alpha}
	}
	return from_iter(colors)
}

fn test_one_based_steps_and_variants() {
	set := new_color_scale_set('Custom'.clone(), ramp(1), ramp(0.25), ramp(0.9), ramp(0.5))
	assert *set.name() == 'Custom'
	scale := set.light()
	named := [scale.step_1(), scale.step_2(), scale.step_3(), scale.step_4(), scale.step_5(),
		scale.step_6(), scale.step_7(), scale.step_8(), scale.step_9(), scale.step_10(),
		scale.step_11(), scale.step_12()]
	for i, step in all_steps {
		assert int(step) == i + 1
		assert scale.at(step) == named[i]
		assert named[i] == Hsla{l: f32(i) / 11, a: 1}
		assert set.light_alpha().at(step).a == f32(0.25)
		assert set.dark().at(step).a == f32(0.9)
		assert set.dark_alpha().at(step).a == f32(0.5)
	}
}

fn test_owned_iteration_in_palette_order() {
	names := 'Gray Mauve Slate Sage Olive Sand Gold Bronze Brown Yellow Amber Orange Tomato Red Ruby Crimson Pink Plum Purple Violet Iris Indigo Blue Cyan Teal Jade Green Grass Lime Mint Sky Black White'.fields()
	sets := default_color_scales().into_iter()
	assert sets.len == names.len
	for i in 0 .. sets.len {
		assert *sets[i].name() == names[i]
		for step in all_steps {
			assert sets[i].dark().at(step) == sets[i].dark().step(int(step))
		}
	}
}

struct Services {}

fn (mut _ Services) set_registry(_ themecore.AssetSource) !themecore.ThemeRegistry {
	return themecore.ThemeRegistry{
		themes: [arc.new(themecore.Theme{appearance: .dark, styles: themecore.new_theme_styles()})]
		default_icon: arc.new(themecore.IconTheme{})
	}
}

fn (mut _ Services) init_font_family_cache() {}

fn test_active_theme_overrides_window_appearance() {
	mut services := Services{}
	mut app := themecore.new_app(.light)
	themecore.init(themecore.just_base(), mut app, mut services)!
	set := blue()
	assert set.light().step_1() != set.dark().step_1()
	for step in all_steps {
		assert set.step(&app, step) == set.dark().at(step)
	}
	themecore.update_theme(mut app, arc.new(themecore.Theme{
		appearance: .light
		styles: themecore.new_theme_styles()
	}))
	for step in all_steps {
		assert set.step(&app, step) == set.light().at(step)
	}
}
