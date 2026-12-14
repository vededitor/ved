// vtest vflags: -ownership
// SPDX-License-Identifier: GPL-3.0-or-later
module sandboxtooltip

import modules.ui.uicallout as ui

fn text_of(element &ui.Element) string {
	if element.text != none { return element.text.get().clone() }
	return ''
}

fn test_row_styles_and_file_icon_fallback() {
	icons := {'project': 'theme/project.svg'}
	group := new_group('Access').row(message('None')).rows([path('project'), path('/tmp'), domain('*.example.org')])
	view := group.render(&icons)
	assert view.children.len == 5 && view.attributes['gap'] == '1.5'
	assert text_of(&view.children[0]) == 'Access' && view.children[0].color == 'muted'
	assert text_of(&view.children[1]) == 'None' && view.children[1].children.len == 0
	assert view.children[1].color == 'muted' && view.children[1].attributes['text_size'] == 'xsmall'
	assert view.children[2].children[0].attributes['path'] == 'theme/project.svg'
	assert view.children[3].children[0].icon == 'folder'
	assert view.children[4].children[0].icon == 'public'
	for i, expected in ['project', '/tmp', '*.example.org'] {
		row := &view.children[i + 2]
		assert row.kind == 'h_flex' && 'min_w_0' in row.styles
		assert row.children[0].color == 'muted' && row.children[0].attributes['size'] == 'small'
		assert 'overflow_hidden' in row.children[1].styles
		value := &row.children[1].children[0]
		assert text_of(value) == expected && value.attributes['font'] == 'buffer'
	}
}

fn test_enabled_with_and_without_thread_section() {
	icons := map[string]string{}
	settings := new_section('Settings').group(new_group('Files')).group(new_group('Network'))
	plain := enabled(settings.clone(), none).render(&icons)
	assert plain.attributes['w_rems_from_px'] == '280'
	assert text_of(&plain.children[0]) == 'Sandboxing'
	assert plain.children[1].children.len == 1
	section := &plain.children[1].children[0]
	assert text_of(&section.children[0]) == 'Settings'
	for i, heading in ['Files', 'Network'] {
		part := &section.children[i + 1]
		assert part.children[0].attributes['direction'] == 'horizontal'
		assert text_of(&part.children[1].children[0]) == heading
	}
	full := enabled(settings, new_section('Thread')).render(&icons)
	assert full.children[1].children.len == 2
	assert full.children[1].children[1].children[0].kind == 'divider'
	assert text_of(&full.children[1].children[1].children[1].children[0]) == 'Thread'
}

fn test_disabled_states() {
	icons := map[string]string{}
	local := disabled_for_thread(new_section('Settings')).render(&icons)
	body := &local.children[1]
	assert body.children.len == 3 && body.children[0].attributes['opacity'] == '0.5'
	assert body.children[1].kind == 'divider'
	assert text_of(&body.children[2]) == 'Sandboxing is disabled for this thread'
	off := disabled_in_settings().render(&icons)
	assert off.children[1].children.len == 1
	assert text_of(&off.children[1].children[0]) == 'You have sandboxing disabled in settings.'
	assert off.children[1].children[0].color == 'muted'
}

fn test_component_preview() {
	icons := map[string]string{}
	assert scope() == 'Agent' && name() == 'Sandbox Status Tooltip'
	assert description().contains('filesystem, network, and Git')
	view := preview(&icons)
	group := &view.children[0]
	assert group.children.len == 4
	for i, title in ['Enabled', 'Enabled (unrestricted, no overrides)', 'Disabled for thread', 'Disabled in settings'] {
		item := &group.children[i]
		assert text_of(item) == title
		assert 'elevation_2' in item.children[0].styles
		assert text_of(&item.children[0].children[0].children[0]) == 'Sandboxing'
	}
}
