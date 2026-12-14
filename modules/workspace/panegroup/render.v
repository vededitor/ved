// SPDX-License-Identifier: GPL-3.0-or-later
module panegroup

import sync.arc

// Unique, owned GPUI render descriptions. Captured pane/app owners and axis
// state are retained by the resulting element, not by temporary render frames.
pub enum ElementKind {
	empty
	container
	pane
	status
	border
	axis
}

pub struct Element implements Drop {
pub mut:
	kind         ElementKind
	styles       []string
	label        string
	color        ?Color
	border_color ?Color
	owners       []arc.Arc[Native]
	joins        []JoinAction
	children     []Element
	axes         []PaneAxisElement
}

@[markused]
pub fn (mut element Element) drop() {
	element.styles = []string{}
	element.label = ''
	element.owners = []arc.Arc[Native]{}
	element.joins = []JoinAction{}
	element.children = []Element{}
	element.axes = []PaneAxisElement{}
}

pub struct PaneRenderResult implements Drop {
pub mut:
	elements             []Element
	contains_active_pane bool
	decorated_pane_ix    ?int
}

pub fn (mut result PaneRenderResult) take_element() Element { return result.elements.pop() }

@[markused]
pub fn (mut result PaneRenderResult) drop() { result.elements = []Element{} }

fn empty_render() PaneRenderResult {
	return PaneRenderResult{ elements: [Element{ kind: .empty }] }
}

fn weak_matches(weak &[]arc.Weak[Native], pane &arc.Arc[Native]) bool {
	if weak.len == 0 { return false }
	mut owner := (*weak)[0].upgrade() or { return false }
	result := same(&owner, pane)
	owner.drop()
	return result
}

pub fn (group &PaneGroup) render['a](zoomed &[]arc.Weak[Native], maximized &[]arc.Weak[Native], decorator &PaneLeaderDecorator['a], api &Host) Element {
	mut rendered := [group.root().render(0, zoomed, maximized, decorator, api)]
	element := rendered[0].take_element()
	rendered = []PaneRenderResult{}
	return element
}

pub fn (member &Member) render['a](basis int, zoomed &[]arc.Weak[Native], maximized &[]arc.Weak[Native], decorator &PaneLeaderDecorator['a], api &Host) PaneRenderResult {
	if member.kind == .axis {
		return member.axes[0].render(basis + 1, zoomed, maximized, decorator, api)
	}
	pane := &member.panes[0]
	if weak_matches(zoomed, pane) { return empty_render() }
	is_maximized := maximized.len > 0
	if is_maximized && !weak_matches(maximized, pane) { return empty_render() }
	mut decoration := decorator.decorate(pane, api)
	defer { decoration.drop() }
	is_active := same(pane, decorator.active_pane())
	theme := api.theme()
	mut styles := ['relative', 'size-full']
	if is_maximized { styles << ['border-1', 'shadow-lg', 'overflow-hidden'] }
	mut children := []Element{}
	children << Element{ kind: .pane, styles: ['cached', 'v-flex', 'size-full'], owners: [pane.clone()] }
	if border := decoration.border {
		children << Element{
			kind:         .border
			styles:       ['absolute', 'size-full', 'left-0', 'top-0', 'border-2']
			border_color: border
		}
	}
	for decoration.status_box.len > 0 { children << decoration.status_box.pop() }
	mut outer_styles := ['relative', 'flex-1', 'size-full']
	if is_maximized { outer_styles << 'p-2' }
	return PaneRenderResult{
		contains_active_pane: is_active
		elements:             [Element{
			kind:     .container
			styles:   outer_styles
			children: [Element{
				kind:         .container
				styles:       styles
				children:     children
				color:        if is_maximized {
					theme.background
				} else {
					none
				}
				border_color: if is_maximized { theme.border } else { none }
			}]
		}]
	}
}

pub fn (axis &PaneAxis) render['a](basis int, zoomed &[]arc.Weak[Native], maximized &[]arc.Weak[Native], decorator &PaneLeaderDecorator['a], api &Host) PaneRenderResult {
	if maximized.len > 0 {
		if mut owner := (*maximized)[0].upgrade() {
			for member in &axis.members {
				if member.contains_pane(&owner) {
					owner.drop()
					return member.render(basis, zoomed, maximized, decorator, api)
				}
			}
			owner.drop()
		}
	}
	assert axis.members.len == axis.flexes.get().snapshot().len
	mut active_index := ?int(none)
	mut contains_active := false
	mut leaves := []bool{len: axis.members.len}
	mut children := []Element{}
	no_maximized := []arc.Weak[Native]{}
	for i, member in &axis.members {
		if member.kind == .pane {
			leaves[i] = true
			if same(&member.panes[0], decorator.active_pane()) {
				contains_active = true
				if api.has_focus(&member.panes[0]) { active_index = i }
			}
		}
		mut results := [member.render((basis + i) * 10, zoomed, &no_maximized, decorator, api)]
		if results[0].contains_active_pane { contains_active = true }
		children << results[0].take_element()
		results = []PaneRenderResult{}
	}
	mut element := pane_axis(axis.axis, basis, axis.flexes.clone(), axis.bounding_boxes.clone(), decorator.workspace().clone())
	element.with_is_leaf_pane_mask(leaves)
	element.extend(children)
	element.with_active_pane(active_index)
	return PaneRenderResult{ elements: [Element{ kind: .axis, axes: [element] }], contains_active_pane: contains_active, decorated_pane_ix: active_index }
}
