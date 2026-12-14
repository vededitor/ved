// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/agent_ui/src/ui/sandbox_status_tooltip.rs.
module sandboxtooltip

import sync.arc
import modules.ui.uicallout as ui

enum RowKind {
	message
	path
	domain
}

pub struct SandboxRow implements IClone {
	kind RowKind
	text string
}

pub fn message(text string) SandboxRow {
	return SandboxRow{kind: .message, text: text}
}

pub fn path(value string) SandboxRow {
	return SandboxRow{kind: .path, text: value}
}

pub fn domain(value string) SandboxRow {
	return SandboxRow{kind: .domain, text: value}
}

fn label(text string, size string, color string) ui.Element {
	return ui.Element{
		kind: 'label'
		text: arc.new(text)
		color: color
		attributes: {'text_size': size}
	}
}

fn (row &SandboxRow) render(icons &map[string]string) ui.Element {
	if row.kind == .message { return label(row.text.clone(), 'xsmall', 'muted') }
	mut icon := ui.Element{kind: 'icon', color: 'muted', attributes: {'size': 'small'}}
	if row.kind == .domain {
		icon.icon = 'public'
	} else if asset := icons[row.text] {
		icon.attributes['path'] = asset.clone()
	} else {
		icon.icon = 'folder'
	}
	mut text := label(row.text.clone(), 'xsmall', '')
	text.attributes['font'] = 'buffer'
	return ui.Element{
		kind: 'h_flex'
		styles: ['items_start', 'min_w_0']
		attributes: {'gap': '1.5'}
		children: [icon, ui.Element{
			kind: 'div'
			styles: ['flex_1', 'min_w_0', 'overflow_hidden']
			children: [text]
		}]
	}
}

pub struct SandboxGroup implements IClone {
	heading string
mut:
	entries []SandboxRow
}

pub fn new_group(heading string) SandboxGroup {
	return SandboxGroup{heading: heading}
}

pub fn (group SandboxGroup) row(entry SandboxRow) SandboxGroup {
	mut result := group
	result.entries << entry
	return result
}

pub fn (group SandboxGroup) rows(entries []SandboxRow) SandboxGroup {
	mut result := group
	result.entries << entries
	return result
}

fn (group &SandboxGroup) render(icons &map[string]string) ui.Element {
	mut children := [label(group.heading.clone(), 'small', 'muted')]
	for entry in group.entries { children << entry.render(icons) }
	return ui.Element{kind: 'v_flex', attributes: {'gap': '1.5'}, children: children}
}

pub struct SandboxSection implements IClone {
	title string
mut:
	groups []SandboxGroup
}

pub fn new_section(title string) SandboxSection {
	return SandboxSection{title: title}
}

pub fn (section SandboxSection) group(value SandboxGroup) SandboxSection {
	mut result := section
	result.groups << value
	return result
}

fn divider() ui.Element {
	return ui.Element{kind: 'divider', attributes: {'direction': 'horizontal'}}
}

fn divided(child ui.Element) ui.Element {
	return ui.Element{kind: 'v_flex', attributes: {'gap': '2'}, children: [divider(), child]}
}

fn (section &SandboxSection) render(icons &map[string]string) ui.Element {
	mut children := [label(section.title.clone(), 'small', '')]
	for group in section.groups { children << divided(group.render(icons)) }
	return ui.Element{kind: 'v_flex', attributes: {'gap': '2'}, children: children}
}

enum Status {
	disabled_in_settings
	disabled_for_thread
	enabled
}

pub struct SandboxStatusTooltip implements Owned, IClone {
	status   Status
	settings SandboxSection
	thread   ?SandboxSection
}

pub fn enabled(settings SandboxSection, overrides ?SandboxSection) SandboxStatusTooltip {
	return SandboxStatusTooltip{status: .enabled, settings: settings, thread: overrides}
}

pub fn disabled_for_thread(settings SandboxSection) SandboxStatusTooltip {
	return SandboxStatusTooltip{status: .disabled_for_thread, settings: settings}
}

pub fn disabled_in_settings() SandboxStatusTooltip {
	return SandboxStatusTooltip{status: .disabled_in_settings}
}

pub fn (tooltip SandboxStatusTooltip) render(icons &map[string]string) ui.Element {
	mut content := ui.Element{kind: 'v_flex'}
	match tooltip.status {
		.disabled_in_settings {
			content.children << label('You have sandboxing disabled in settings.', 'small', 'muted')
		}
		.disabled_for_thread {
			content.attributes['gap'] = '1'
			content.children << ui.Element{
				kind: 'div'
				attributes: {'opacity': '0.5'}
				children: [tooltip.settings.render(icons)]
			}
			content.children << divider()
			content.children << label('Sandboxing is disabled for this thread', 'small', '')
		}
		.enabled {
			content.attributes['gap'] = '2'
			content.children << tooltip.settings.render(icons)
			if overrides := tooltip.thread { content.children << divided(overrides.render(icons)) }
		}
	}
	return ui.Element{
		kind: 'v_flex'
		attributes: {'w_rems_from_px': '280', 'gap': '1'}
		children: [ui.Element{kind: 'label', text: arc.new('Sandboxing')}, content]
	}
}

pub fn scope() string { return 'Agent' }

pub fn name() string { return 'Sandbox Status Tooltip' }

pub fn description() string {
	return 'The tooltip shown on the sandboxing lock icon in the agent panel, describing the filesystem, network, and Git access granted to the agent for each of the possible sandbox states.'
}

fn example(title string, tooltip SandboxStatusTooltip, icons &map[string]string) ui.Element {
	return ui.Element{
		kind: 'single_example'
		text: arc.new(title)
		children: [ui.Element{
			kind: 'div'
			styles: ['p_2', 'elevation_2', 'max_w_112']
			children: [tooltip.render(icons)]
		}]
	}
}

pub fn preview(icons &map[string]string) ui.Element {
	settings := new_section('Defined in your settings:')
		.group(new_group('Write Access').rows([path('/Users/you/project'), path('/tmp (isolated)')]))
		.group(new_group('Network Access').rows([domain('github.com'), domain('*.npmjs.org')]))
	overrides := new_section('Allowed for this thread:')
		.group(new_group('Write Access').row(path('/Users/you/project/build')))
		.group(new_group('Network Access').row(message('None')))
	unrestricted := new_section('Defined in your settings:')
		.group(new_group('Write Access').row(message('All paths except protected Git metadata')))
		.group(new_group('Network Access').row(message('All domains (unrestricted)')))
	group := ui.Element{kind: 'example_group', children: [
		example('Enabled', enabled(settings.clone(), overrides), icons),
		example('Enabled (unrestricted, no overrides)', enabled(unrestricted, none), icons),
		example('Disabled for thread', disabled_for_thread(settings), icons),
		example('Disabled in settings', disabled_in_settings(), icons),
	]}
	return ui.Element{kind: 'v_flex', attributes: {'gap': '4'}, children: [group]}
}
