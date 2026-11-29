// SPDX-License-Identifier: GPL-3.0-or-later
module outlinepanel

pub fn empty_icon() UiNode {
	return UiNode{
		kind:   .h_flex
		styles: {
			'size':      'default_icon_rems'
			'invisible': 'true'
			'flex':      'none'
		}
	}
}

pub fn (panel &OutlinePanel) chevron_toggle(entry PanelEntry, is_expanded bool, color UiColor, mut cx OutlineContext) UiNode {
	result := resolve_icon(UiIconQuery{ kind: .chevron, expanded: is_expanded, theme_generation: cx.ui.theme_generation }, mut cx)
	mut chevron := if path := result.path { ui_icon(path, color) } else { empty_icon() }
	chevron.ready = result.ready
	return panel.expand_collapse_icon(entry, is_expanded, chevron, mut cx)
}

pub fn (panel &OutlinePanel) expand_collapse_icon(entry PanelEntry, is_expanded bool, icon UiNode, mut _cx OutlineContext) UiNode {
	mut node := ui_parent(.h_flex, [icon])
	node.id = 'expand-collapse'
	label := if is_expanded { 'Collapse' } else { 'Expand' }
	node.styles = {
		'role':             'button'
		'aria_label':       label
		'aria_expanded':    is_expanded.str()
		'flex':             'none'
		'cursor':           'pointer'
		'rounded':          'small'
		'hover_background': 'theme.ghost_element_hover'
	}
	node.data = {
		'tooltip': label
	}
	node.callbacks = [UiCallback{ kind: .toggle_expanded, entry: entry }]
	return node
}

pub fn (panel &OutlinePanel) folder_expand_collapse_icon(entry PanelEntry, is_expanded bool, path string, color UiColor, mut cx OutlineContext) UiNode {
	indicator := cx.settings.folder_indicator
	result := resolve_icon(UiIconQuery{ kind: .folder_indicators, path: path, expanded: is_expanded, folder_indicator: indicator.str(), theme_generation: cx.ui.theme_generation }, mut cx)
	chevron := if icon_path := result.chevron {
		?UiNode(panel.expand_collapse_icon(entry, is_expanded, ui_icon(icon_path, color.clone()), mut cx))
	} else {
		?UiNode(none)
	}
	icon := if icon_path := result.icon {
		?UiNode(ui_icon(icon_path, color.clone()))
	} else {
		?UiNode(none)
	}
	mut children := []UiNode{}
	if cx.settings.file_icons || indicator == .both {
		children << (chevron or { empty_icon() })
		children << (icon or { empty_icon() })
	} else {
		children << (chevron or { icon or { empty_icon() } })
	}
	mut node := ui_parent(.h_flex, children)
	node.ready = node.ready && result.ready
	node.styles = {
		'flex': 'none'
		'gap':  '0.5'
	}
	return node
}

pub fn (panel &OutlinePanel) file_expand_collapse_icon(entry &FsEntry, is_expanded bool, icon ?UiNode, color UiColor, mut cx OutlineContext) UiNode {
	capture := UiIconCapture{ node: icon }
	if !panel.multi_buffer_active(&cx) { return capture.value() or { empty_icon() } }
	mut children := []UiNode{}
	children << if panel.hide_symbols_active(&cx) {
		empty_icon()
	} else {
		panel.chevron_toggle(PanelEntry{ kind: .fs, fs: entry.clone() }, is_expanded, color, mut cx)
	}
	if provided := capture.value() {
		children << provided
	} else if cx.settings.file_icons || cx.settings.folder_indicator == .both {
		children << empty_icon()
	}
	mut node := ui_parent(.h_flex, children)
	node.styles = {
		'flex': 'none'
		'gap':  '0.5'
	}
	return node
}
