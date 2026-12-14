// vtest vflags: -ownership
// SPDX-License-Identifier: GPL-3.0-or-later
module sessionnotice

fn test_severities_and_fallback() {
	for i, severity in ['info', 'warning', 'error', 'maintenance', '_custom'] {
		row := new('row', &Notice{severity: severity.clone(), title: 'Update'}, '7').render(21)
		assert row.id == 'row' && row.styles == ['w_full', 'flex_none']
		callout := &row.children[0]
		if i < 3 {
			assert callout.children[0].children[0].icon == ['info', 'warning', 'x_circle'][i]
		} else {
			assert callout.background == 'info_background' && callout.children.len == 1
		}
		assert callout.children.last().children.len == 1
	}
}

fn test_dismiss_and_plain_text() {
	row := new('item', &Notice{severity: 'error', title: 'Offline', description: '**plain**\ntext'}, '42').render(23)
	body := &row.children[0].children[1]
	assert body.children[0].min_height == 23
	wrapper := &body.children[0].children[1].children[0]
	assert wrapper.attributes['debug_selector'] == 'dismiss-item'
	button := wrapper.children[0].clone()
	assert button.id == 'dismiss' && button.icon == 'close' && button.color == 'muted'
	assert button.attributes['aria_label'] == 'Dismiss notice: Offline'
	assert button.attributes['tab_index'] == '0' && button.attributes['tooltip'] == 'Dismiss Notice'
	assert button.attributes['dismiss'] == '42'
	detail := &body.children[1]
	assert 'overflow_y_scroll' !in detail.styles
	assert detail.children[0].kind == 'text'
	text := detail.children[0].text?
	assert *text.get() == '**plain**\ntext'
}

fn test_preview_groups_and_stack_limits() {
	assert scope() == 'Agent' && name() == 'Session Notice'
	assert description().contains('illustrative')
	tree := preview(20)
	assert tree.children.len == 2 && tree.children[0].children.len == 5
	layout := &tree.children[1]
	assert layout.children.len == 3
	assert layout.children[0].width == 320 && layout.children[1].width == 640
	assert layout.children[1].children[0].children.len == 2
	stack := &layout.children[2].children[0]
	assert stack.attributes['max_h_rems_from_px'] == '192'
	assert 'overflow_y_scroll' in stack.styles && 'flex_shrink_0' in stack.styles
	assert stack.children.len == 6
	for i, row in stack.children {
		assert row.id == 'preview-repeated-notice:${i}'
		button := &row.children[0].children[1].children[0].children[1].children[0].children[0]
		assert button.attributes['dismiss'] == ''
	}
}
