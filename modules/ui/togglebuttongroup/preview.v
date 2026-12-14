// SPDX-License-Identifier: GPL-3.0-or-later
module togglebuttongroup

import modules.ui.buttonlike as ui

pub interface ComponentRegistry {
mut:
	register(name &string)
}

pub fn register_toggle_button_group(mut registry ComponentRegistry) {
	name := component_name()
	registry.register(&name)
}

pub fn component_name() string { return 'ToggleButtonGroup' }

pub fn component_scope() string { return 'Input' }

pub fn component_sort_name() string { return 'ButtonG' }

pub fn component_description() string {
	return 'A grouped set of toggle buttons arranged in rows and columns, where each button represents a mutually exclusive option in a segmented control.'
}

pub struct PreviewExample implements Owned {
pub:
	title string
	group RenderedGroup
}

pub struct PreviewSection implements Owned {
pub:
	title string
pub mut:
	examples []PreviewExample
}

pub struct Preview implements Owned {
pub:
	gap_rems f32 = 1.5
pub mut:
	sections []PreviewSection
	examples []PreviewExample
}

fn preview_buttons(labels &[]string, icons bool) []ButtonConfiguration {
	mut result := []ButtonConfiguration{}
	for index in 0 .. labels.len {
		if icons {
			result << new_with_icon((*labels)[index].clone(), 'AiZed', ui.no_op_callback()).into_configuration()
		} else {
			result << new_simple((*labels)[index].clone(), ui.no_op_callback()).into_configuration()
		}
	}
	return result
}

pub fn component_preview(theme &ui.Theme) Preview {
	first := ['First', 'Second', 'Third']
	second := ['Fourth', 'Fifth', 'Sixth']
	mut result := Preview{}
	for style in [ToggleButtonGroupStyle.transparent, .outlined, .filled] {
		title := match style {
			.transparent { 'Transparent Variant' }
			.outlined { 'Outlined Variant' }
			.filled { 'Filled Variant' }
		}
		single_id := match style {
			.transparent { 'single_row_test' }
			.outlined { 'single_row_test_outline' }
			.filled { 'single_row_test_outline' }
		}
		icon_id := if style == .transparent {
			'single_row_test_icon'
		} else {
			'single_row_test_icon_outlined'
		}
		mut section := PreviewSection{ title: title }
		section.examples << PreviewExample{
			title: 'Single Row Group'
			group: single_row(single_id, preview_buttons(&first, false)).selected_index(if style == .filled {
				2
			} else {
				1
			}).style(style).render(theme)
		}
		if style == .outlined {
			icons := [
				icon_only('All', 'Menu', ui.no_op_callback()).tooltip_text('Show Threads and Commits').into_configuration(),
				icon_only('Threads', 'Thread', ui.no_op_callback()).tooltip_text('Show Only Threads').into_configuration(),
				icon_only('Commits', 'GitCommit', ui.no_op_callback()).tooltip_text('Show Only Commits').into_configuration(),
			]
			section.examples << PreviewExample{ title: 'Icon-only group', group: single_row('icon_only_outlined', icons).auto_width().size(ToggleButtonGroupSize{ kind: .custom, height: 1.5 }).selected_index(1).style(style).render(theme) }
		}
		section.examples << PreviewExample{ title: 'Single Row Group with icons', group: single_row(icon_id, preview_buttons(&first, true)).selected_index(1).style(style).render(theme) }
		section.examples << PreviewExample{ title: 'Multiple Row Group', group: two_rows('multiple_row_test', preview_buttons(&first, false), preview_buttons(&second, false)).selected_index(3).style(style).render(theme) }
		section.examples << PreviewExample{
			title: 'Multiple Row Group with Icons'
			group: two_rows(if style == .transparent {
				'multiple_row_test_icons'
			} else {
				'multiple_row_test'
			}, preview_buttons(&first, true), preview_buttons(&second, true)).selected_index(3).style(style).render(theme)
		}
		append_preview_section(mut result, section)
	}
	tips := [
		new_simple('First', ui.no_op_callback()).tooltip_text('This is a tooltip. Hello!').into_configuration(),
		new_simple('Second', ui.no_op_callback()).tooltip_text('This is a tooltip. Hey?').into_configuration(),
		new_simple('Third', ui.no_op_callback()).tooltip_text('This is a tooltip. Get out of here now!').into_configuration(),
	]
	append_preview_example(mut result, PreviewExample{ title: 'With Tooltips', group: single_row('with_tooltips', tips).selected_index(1).render(theme) })
	return result
}

fn append_preview_section(mut preview Preview, section PreviewSection) {
	preview.sections << section
}

fn append_preview_example(mut preview Preview, example PreviewExample) {
	preview.examples << example
}
