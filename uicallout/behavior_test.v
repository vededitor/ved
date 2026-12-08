// vtest vflags: -ownership
module uicallout

fn test_defaults_and_severity_icon_presence_quirk() {
	plain := new_callout().render(21)
	assert plain.children.len == 1 && plain.background == 'info_background'
	assert plain.children[0].children[0].min_height == 21
	for severity in [Severity.info, .success, .warning, .error] {
		view := new_callout().severity(severity).icon('unrelated_icon').render(20)
		assert view.children.len == 2
		expected := match severity { .info { 'info' } .success { 'check' } .warning { 'warning' } .error { 'x_circle' } }
		assert view.children[0].children[0].icon == expected
	}
}

fn test_description_slot_precedes_text_and_scroll_can_be_disabled() {
	view := new_callout().description('ignored').description_slot(label('custom')).scrollable_description(false).render(18)
	container := &view.children[0].children[1]
	assert container.id == 'callout-description-slot'
	assert 'overflow_y_scroll' !in container.styles
	assert container.children[0].kind == 'label'
	text := container.children[0].text or { panic('missing text') }
	assert *text.get() == 'custom'
	regular := new_callout().description('plain').render(18)
	assert 'overflow_y_scroll' in regular.children[0].children[1].styles
	assert regular.children[0].children[1].color == 'text_muted'
}

fn test_actions_dismiss_order_border_and_height() {
	view := new_callout().title('title').actions_slot(Element{kind: 'primary'}).dismiss_action(Element{kind: 'dismiss'}).line_height(33).border_position(.bottom).render(20)
	assert 'border_b_1' in view.styles && 'border_t_1' !in view.styles
	header := &view.children[0].children[0]
	assert header.min_height == 33
	assert header.children[1].children[0].kind == 'primary'
	assert header.children[1].children[1].kind == 'dismiss'
	only_dismiss := new_callout().dismiss_action(Element{kind: 'dismiss'}).render(10)
	assert only_dismiss.children[0].children[0].children[0].children.len == 1
}

fn test_preview_and_missing_renderer() {
	view := preview(20)
	assert view.children[0].children.len == 5 && view.children[1].children.len == 4
	assert view.children[0].children[0].width == 580
	assert view.children[0].children[4].children[0].background == 'error'
	assert scope() == 'DataDisplay' && description().contains('decision')
	mut failed := false
	MissingRenderer{}.render(view) or { failed = true; assert err.msg().contains('not connected') }
	assert failed
}
