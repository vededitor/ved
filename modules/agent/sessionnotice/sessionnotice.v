// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/agent_ui/src/ui/session_notice.rs.
module sessionnotice

import sync.arc
import modules.ui.uicallout as ui

pub struct Notice {
pub:
	severity string
	title string
	description ?string
}

pub struct SessionNotice implements Owned {
	id string
	callout ui.Callout
}

// The host binds the dismiss token to its click handler. Previews omit it.
pub fn new(id string, notice &Notice, dismiss string) SessionNotice {
	severity, icon := match notice.severity {
		'info' { ui.Severity.info, 'info' }
		'warning' { ui.Severity.warning, 'warning' }
		'error' { ui.Severity.error, 'x_circle' }
		else { ui.Severity.info, '' }
	}
	mut callout := ui.new_callout().severity(severity).title(notice.title.clone())
	if icon != '' { callout = callout.icon(icon.clone()) }
	if detail := notice.description { callout = callout.description(detail.clone()) }
	button := ui.Element{
		kind: 'icon_button'
		id: 'dismiss'
		icon: 'close'
		color: 'muted'
		styles: ['size_small']
		attributes: {
			'aria_label': 'Dismiss notice: ${notice.title}'
			'tooltip': 'Dismiss Notice'
			'tab_index': '0'
			'dismiss': dismiss
		}
	}
	action := ui.Element{
		kind: 'div'
		attributes: {'debug_selector': 'dismiss-${id}'}
		children: [button]
	}
	return SessionNotice{id: id, callout: callout.scrollable_description(false).dismiss_action(action)}
}

pub fn (notice SessionNotice) render(line_height f32) ui.Element {
	return ui.Element{
		kind: 'div'
		id: notice.id
		styles: ['w_full', 'flex_none']
		children: [notice.callout.render(line_height)]
	}
}

pub fn session_notice_list(id string) ui.Element {
	return ui.Element{
		kind: 'v_flex'
		id: id
		styles: ['w_full', 'flex_shrink_0', 'overflow_y_scroll']
		attributes: {'max_h_rems_from_px': '192'}
	}
}

fn preview_notice(id string, notice Notice, height f32) ui.Element {
	return new(id, &notice, '').render(height)
}

pub fn scope() string { return 'Agent' }
pub fn name() string { return 'Session Notice' }
pub fn description() string {
	return 'Live ACP session notices as rendered above the agent composer. Dismiss buttons are illustrative in these previews.'
}

fn example(title string, width f32, child ui.Element) ui.Element {
	return ui.Element{kind: 'single_example', text: arc.new(title), width: width, children: [child]}
}

pub fn preview(height f32) ui.Element {
	severities := ui.Element{kind: 'example_group_with_title', text: arc.new('Severities'), children: [
		example('Info', 640, preview_notice('preview-info-notice', Notice{
			severity: 'info', title: 'Indexing resumed'
		}, height)),
		example('Warning with detail', 640, preview_notice('preview-warning-notice', Notice{
			severity: 'warning', title: 'MCP server unavailable'
			description: 'Continuing without it. Other integrations are still available.'
		}, height)),
		example('Error', 640, preview_notice('preview-error-notice', Notice{
			severity: 'error', title: 'Optional integration failed'
			description: 'Work will continue without this integration.'
		}, height)),
		example('Future severity', 640, preview_notice('preview-custom-notice', Notice{
			severity: 'maintenance', title: 'Scheduled maintenance'
		}, height)),
		example('Custom severity', 640, preview_notice('preview-extension-notice', Notice{
			severity: '_agent_advisory', title: 'Using the workspace configuration'
			description: 'Agent-specific and future severities use the same generic presentation.'
		}, height)),
	]}
	narrow := preview_notice('preview-narrow-notice', Notice{
		severity: 'warning'
		title: 'The optional documentation integration is unavailable in this remote environment'
		description: 'Work continues using the files in your project.\nThe agent could not connect to the documentation service after several attempts.\n**This is plain text**, not Markdown.'
	}, height)
	mut stack := session_notice_list('preview-notice-stack')
	stack.children << preview_notice('preview-stack-info', Notice{
		severity: 'info', title: 'Connected to the remote environment'
	}, height)
	stack.children << preview_notice('preview-stack-warning', Notice{
		severity: 'warning', title: 'Network performance is degraded'
		description: 'Responses may take longer than usual.'
	}, height)
	mut overflow := session_notice_list('preview-overflow-notice-stack')
	for i in 0 .. 6 {
		overflow.children << preview_notice('preview-repeated-notice:${i}', Notice{
			severity: 'warning', title: 'MCP server unavailable'
			description: 'Continuing without it. Repeated notices are shown as separate events.'
		}, height)
	}
	layout := ui.Element{kind: 'example_group_with_title', text: arc.new('Layout'), children: [
		example('Narrow', 320, narrow),
		example('Notice stack', 640, stack),
		example('Overflowing notice stack', 320, overflow),
	]}
	return ui.Element{kind: 'v_flex', styles: ['gap_6'], children: [severities, layout]}
}
