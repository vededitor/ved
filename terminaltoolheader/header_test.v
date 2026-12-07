// vtest vflags: -ownership
module terminaltoolheader

import math

fn on_stop(_ &ClickEvent, mut _ Window, mut app AppContext) { app.stops++ }

fn on_toggle(_ &ClickEvent, mut _ Window, mut app AppContext) { app.toggles++ }

fn test_elapsed_boundary_and_duration_formatting() {
	theme := Theme{}
	at_threshold := new_header('exact', 'group', '/work', false).elapsed(Duration{ seconds: 10 }).render(&theme)
	assert at_threshold.children[0].children.len == 2
	above := new_header('above', 'group', '/work', false).elapsed(Duration{ seconds: 10, nanoseconds: 1 }).render(&theme)
	assert above.children[0].children[2].text == '(10s)'
	assert duration_alt_display(Duration{ seconds: 83 }) == '1m 23s'
	assert duration_alt_display(Duration{ seconds: 3671 }) == '1h 1m 11s'
	assert duration_alt_display(Duration{}) == '0s'
}

fn test_running_stop_requires_control_and_callbacks_remain_callable() {
	theme := Theme{}
	without := new_header('without', 'group', '/work', false).running(true).render(&theme)
	assert without.children[0].children.len == 3
	assert without.children[0].children[2].icon == 'LoadCircle'
	assert without.children[0].children[2].rotation_seconds == 2
	stoppable := new_header('with', 'group', '/work', true).running(true).on_stop(on_stop)
		.on_toggle_expand(on_toggle).stop_description('Interrupt the process').render(&theme)
	assert stoppable.children[0].children.len == 5
	assert stoppable.children[0].children[3].kind == 'Divider'
	stop := &stoppable.children[0].children[4]
	assert stop.id == 'terminal-tool-stop-with'
	tooltip := stop.tooltip or { panic('missing stop tooltip') }
	assert tooltip.title == 'Stop This Command' && tooltip.meta == 'Interrupt the process'
	mut window := Window{}
	mut app := AppContext{}
	event := ClickEvent{}
	stop.click(&event, mut window, mut app)
	stoppable.children[0].children[1].click(&event, mut window, mut app)
	assert app.stops == 1 && app.toggles == 1
	not_running := new_header('idle', 'group', '/work', false).on_stop(on_stop).render(&theme)
	assert not_running.children[0].children.len == 2
}

fn test_failure_truncation_sandbox_slot_and_rounding() {
	theme := Theme{ editor_foreground: Color{ r: 1, g: 1, b: 1 } }
	warning := TerminalSandboxWarning{'Sandbox unavailable', 'A detailed reason.', 'https://example.test/sandbox'}
	header := new_header('all', 'hover', '/a/long/path', true).elapsed(Duration{ seconds: 83 })
		.truncated('Truncated detail').failed(i64(101)).sandbox_warning(warning)
		.command_slot(Element{ text: 'command' }).rounded_corners(true, true).render(&theme)
	assert header.hover_group == 'hover'
	assert header.styles == ['text_xs', 'rounded_t_md', 'rounded_b_md']
	assert math.abs(header.background.r - 0.025) < 0.000001
	assert header.children[1].text == 'command'
	row := &header.children[0]
	assert row.debug_selector == 'terminal-tool-failed-Some(101)'
	assert row.children[0].children[0].styles.last() == 'truncate_start'
	assert row.children[2].styles.last() == 'mr_0'
	assert row.children[3].tooltip or { panic('missing truncated tooltip') }.title == 'Truncated detail'
	assert row.children[4].tooltip or { panic('missing failure tooltip') }.title == 'Exited with code 101'
	assert row.children[5].icon == 'LockOff'
	assert row.children[5].tooltip or { panic('missing sandbox tooltip') }.meta == 'A detailed reason. Click to learn more about sandboxing.'
	mut window := Window{}
	mut app := AppContext{}
	event := ClickEvent{}
	row.children[5].click(&event, mut window, mut app)
	assert app.opened_urls == ['https://example.test/sandbox']
	unknown := new_header('unknown', 'group', '/work', false).failed(none).render(&theme)
	assert unknown.children[0].debug_selector == 'terminal-tool-failed-None'
	assert unknown.children[0].children[2].tooltip == none
}

fn test_component_preview_contains_all_seven_states() {
	theme := Theme{}
	assert scope() == 'Agent' && name() == 'Terminal Tool Header'
	assert description().contains('agent panel')
	samples := preview(&theme)
	assert samples.examples.len == 7
	assert samples.examples[0].label == 'Running'
	assert samples.examples[1].card.children[0].children[0].children[2].text == '(1m 23s)'
	assert samples.examples[5].card.styles == ['w_80']
	assert samples.examples[6].card.children[0].children[0].children[2].text == '(1h 1m 11s)'
	assert samples.examples[0].card.children[0].children[1].children[0].text == 'cargo build --release'
}

fn test_translucent_header_blend_preserves_the_pinned_gpui_alpha() {
	theme := Theme{
		element_background: Color{ a: 0.5 }
		editor_foreground:  Color{ r: 1, g: 1, b: 1 }
	}
	header := new_header('translucent', 'group', '/work', false).render(&theme)
	assert math.abs(header.background.r - 0.025) < 0.000001
	assert math.abs(header.background.g - 0.025) < 0.000001
	assert math.abs(header.background.b - 0.025) < 0.000001
	assert header.background.a == 0.5
	background := Color{ r: 0.2, g: 0.4, b: 0.6, a: 0.3 }
	foreground := Color{ r: 0.9, g: 0.7, b: 0.5 }
	assert background.blend(foreground.opacity(0)) == background
	assert background.blend(foreground) == foreground
	assert foreground.opacity(-0.5).a == 0
	assert foreground.opacity(1.5).a == 1
}
