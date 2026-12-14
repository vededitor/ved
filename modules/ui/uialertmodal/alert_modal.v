// SPDX-License-Identifier: GPL-3.0-or-later
// Translated from crates/ui/src/components/notification/alert_modal.rs.
module uialertmodal

import modules.ui.componentpreview as cp
import modules.gpui.geometry
import sync.arc
import modules.ui.uimodal

// The native host resolves the listener and action payload in the current
// window and app. Retain each listener for as long as the rendered root lives.
pub interface ActionHost {
mut:
	invoke(listener u64, action &string, payload u64) !
}

pub struct Binding implements Owned {
pub:
	action string
	listener arc.Arc[uimodal.NativeLease]
}

pub struct AlertModal implements Owned {
mut:
	id string
	custom_header ?cp.Node
	children []cp.Node
	custom_footer ?cp.Node
	title_text ?string
	primary ?string
	dismiss ?string
	length geometry.DefiniteLength
	context ?string
	handlers []Binding
	focus ?arc.Arc[uimodal.NativeLease]
}

pub fn new(id string) AlertModal {
	return AlertModal{id: id, length: geometry.definite_pixels(geometry.px(440))}
}

pub fn (modal AlertModal) title(text string) AlertModal {
	mut owned := modal
	owned.title_text = text
	return owned
}

pub fn (modal AlertModal) header(node cp.Node) AlertModal {
	mut owned := modal
	owned.custom_header = node
	return owned
}

pub fn (modal AlertModal) footer(node cp.Node) AlertModal {
	mut owned := modal
	owned.custom_footer = node
	return owned
}

pub fn (modal AlertModal) primary_action(label string) AlertModal {
	mut owned := modal
	owned.primary = label
	return owned
}

pub fn (modal AlertModal) dismiss_label(label string) AlertModal {
	mut owned := modal
	owned.dismiss = label
	return owned
}

pub fn (modal AlertModal) width(length geometry.DefiniteLength) AlertModal {
	mut owned := modal
	owned.length = length
	return owned
}

pub fn (modal AlertModal) key_context(context string) AlertModal {
	mut owned := modal
	owned.context = context
	return owned
}

pub fn (modal AlertModal) on_action(action string, listener arc.Arc[uimodal.NativeLease]) AlertModal {
	mut owned := modal
	owned.handlers << Binding{action, listener}
	return owned
}

pub fn (modal AlertModal) track_focus(handle &arc.Arc[uimodal.NativeLease]) AlertModal {
	mut owned := modal
	owned.focus = handle.clone()
	return owned
}

pub fn (mut modal AlertModal) extend(elements []cp.Node) {
	modal.children << elements
}

pub fn (modal AlertModal) child(node cp.Node) AlertModal {
	mut owned := modal
	owned.extend([node])
	return owned
}

pub struct RenderedAlert implements Owned {
pub:
	root cp.Node
	width geometry.DefiniteLength
	focus ?arc.Arc[uimodal.NativeLease]
	handlers []Binding
}

pub fn (view &RenderedAlert) dispatch(action &string, payload u64, mut host ActionHost) ! {
	for index in 0 .. view.handlers.len {
		handler := &view.handlers[index]
		if handler.action == *action {
			host.invoke(handler.listener.get().id, action, payload)!
		}
	}
}

fn headline(text string) cp.Node {
	return cp.Node{kind: 'headline', text: text, properties: {'size': 'small'}}
}

fn button(id string, label string, muted bool) cp.Node {
	mut props := map[string]string{}
	if muted { props['color'] = 'muted' }
	return cp.Node{kind: 'button', id: id, text: label, properties: props}
}

pub fn (modal AlertModal) render() RenderedAlert {
	owned := modal
	// DefiniteLength.str() truncates percentages to whole numbers.
	width := if owned.length.unit == .fraction {
		'${owned.length.fraction * 100}%'
	} else {
		owned.length.str()
	}
	mut props := {
		'width': width
		'elevation': '3'
		'background': 'elevated_surface_background'
		'overflow': 'hidden'
	}
	if context := owned.context { props['key_context'] = context }
	mut sections := []cp.Node{cap: 3}
	if header := owned.custom_header {
		sections << header
	} else if title := owned.title_text {
		sections << cp.Node{kind: 'v_flex', properties: {'pt': '3', 'pr': '3', 'pl': '3', 'pb': '1'},
			children: [headline(title)]}
	}
	if owned.children.len > 0 {
		sections << cp.Node{kind: 'v_flex', properties: {'p': '3', 'text': 'ui', 'color': 'muted', 'gap': '1'},
			children: owned.children}
	}
	if footer := owned.custom_footer {
		sections << footer
	} else if owned.primary != none || owned.dismiss != none {
		primary := owned.primary or { 'OK'.to_owned() }
		dismiss := owned.dismiss or { 'Cancel'.to_owned() }
		sections << cp.Node{kind: 'h_flex', properties: {'p': '3', 'items': 'center', 'justify': 'end', 'gap': '1'},
			children: [button(dismiss.clone(), dismiss, true), button(primary.clone(), primary, false)]}
	}
	return RenderedAlert{
		root: cp.Node{kind: 'v_flex', id: owned.id, properties: props, children: sections}
		width: owned.length
		focus: owned.focus
		handlers: owned.handlers
	}
}

pub fn scope() cp.ComponentScope { return .notification }

pub fn status() cp.ComponentStatus { return .work_in_progress }

pub fn description() string {
	return 'A modal dialog that presents an alert message with primary and dismiss actions.'
}

pub fn component() cp.Component {
	return cp.Component{name: 'AlertModal', scope: scope(), status: status(),
		description: description(), preview: preview}
}

fn example(name string, view RenderedAlert) cp.Node {
	return cp.Node{kind: 'example_group', children: [
		cp.Node{kind: 'single_example', text: name, children: [view.root.clone()]},
	]}
}

pub fn preview(mut _host cp.Host) cp.Node {
	basic := new('simple-modal').title('Do you want to leave the current call?')
		.child(cp.Node{kind: 'text', text: 'The current window will be closed, and connections to any shared projects will be terminated.'})
		.primary_action('Leave Call').dismiss_label('Cancel').render()
	header := cp.Node{kind: 'v_flex', properties: {'p': '3', 'background': 'background', 'gap': '1'}, children: [
		cp.Node{kind: 'h_flex', properties: {'gap': '1'}, children: [
			cp.Node{kind: 'icon', text: 'Warning', properties: {'color': 'warning'}},
			headline('Unrecognized Workspace'),
		]},
		cp.Node{kind: 'h_flex', properties: {'pl': '1.5rem'}, children: [
			cp.Node{kind: 'label', text: '~/projects/my-project', properties: {'color': 'muted'}},
		]},
	]}
	restrictions := cp.Node{kind: 'v_flex', properties: {'mt': '1'}, children: [
		cp.Node{kind: 'label', text: 'Restricted mode prevents:', properties: {'color': 'muted'}},
		cp.Node{kind: 'list_bullet_item', text: 'Project settings from being applied'},
		cp.Node{kind: 'list_bullet_item', text: 'Language servers from running'},
		cp.Node{kind: 'list_bullet_item', text: 'MCP integrations from installing'},
	]}
	footer := cp.Node{kind: 'h_flex', properties: {'p': '3', 'justify': 'between'}, children: [
		cp.Node{kind: 'checkbox', id: 'trust-parent', text: 'Trust all projects in parent directory',
			properties: {'state': 'unselected'}},
		cp.Node{kind: 'h_flex', properties: {'gap': '1'}, children: [
			button('restricted', 'Stay in Restricted Mode', true),
			cp.Node{kind: 'button', id: 'trust', text: 'Trust and Continue', properties: {'style': 'filled'}},
		]},
	]}
	custom := new('custom-header-modal').header(header)
		.child(cp.Node{kind: 'text', text: 'Untrusted workspaces are opened in Restricted Mode to protect your system.\nReview .zed/settings.json for any extensions or commands configured by this project.'})
		.child(restrictions).footer(footer).width(geometry.definite_rems(geometry.rems(40))).render()
	return cp.Node{kind: 'v_flex', properties: {'gap': '6', 'p': '4'},
		children: [example('Basic Alert', basic), example('Custom Header', custom)]}
}
