// SPDX-License-Identifier: GPL-3.0-or-later
module manageprofiles

pub enum IntentKind {
	confirm
	cancel
	view_profile
	new_profile
	configure_model
	configure_tools
	configure_mcps
	delete_profile
}

pub struct Intent implements Owned, IClone {
pub:
	kind    IntentKind
	profile ?ProfileId
}

pub enum NodeKind {
	div
	vertical
	horizontal
	header
	separator
	label
	icon
	list_item
	key_binding
	native_view
	navigable
}

pub enum ColorRole {
	normal
	muted
	error
}

pub enum Icon {
	none
	plus
	scissors
	pencil
	chat
	user_round_pen
	zed_assistant
	settings
	tool_hammer
	trash
	arrow_left
	zed_agent
}

pub struct Style {
pub:
	full_size      bool
	width_rems     f32
	elevation      int
	padding        int
	padding_left   int
	padding_bottom int
	gap            int
}

// A complete, owned plan for the missing GPUI/UI renderer. Its native handle
// owners remain live through drawing and event dispatch.
pub struct Node implements Owned {
pub:
	kind                       NodeKind
	id                         string
	text                       string
	icon                       Icon
	small                      bool
	color                      ColorRole
	style                      Style
	focus                      ?NativeRef
	native                     ?NativeRef
	navigation                 []NativeRef
	toggled                    bool
	inset                      bool
	sparse                     bool
	disabled                   bool
	confirm                    ?Intent
	click                      ?Intent
	key_action                 IntentKind
	key_size_px                f32
	key_context                string
	listen_cancel              bool
	listen_confirm             bool
	capture_mouse_focus        bool
	dismiss_mouse_down_outside bool
	children                   []Node
}

pub fn (node &Node) has_label(label &string) bool {
	if node.text == *label { return true }
	for index in 0 .. node.children.len {
		child := &node.children[index]
		if child.has_label(label) { return true }
	}
	return false
}

pub fn (node &Node) has_id(id &string) bool {
	if node.id == *id { return true }
	for index in 0 .. node.children.len {
		child := &node.children[index]
		if child.has_id(id) { return true }
	}
	return false
}

fn separator() Node { return Node{ kind: .separator } }

fn label(text string, small bool, color ColorRole) Node {
	return Node{ kind: .label, text: text, small: small, color: color }
}

fn header(text string, icon Icon) Node { return Node{ kind: .header, text: text, icon: icon } }

fn key_binding(action IntentKind, focus &NativeRef, size f32) Node {
	return Node{ kind: .key_binding, key_action: action, focus: focus.clone(), key_size_px: size }
}

pub fn (mut modal ManageProfilesModal) dispatch(intent &Intent, mut host Host) {
	match intent.kind {
		.confirm { modal.confirm(mut host) }
		.cancel { modal.cancel(mut host) }
		.new_profile {
			modal.new_profile(if id := intent.profile { ?ProfileId(id.clone()) } else { none }, mut host)
		}
		.view_profile {
			if id := intent.profile { modal.view_profile(id.clone(), mut host) }
		}
		.configure_model {
			if id := intent.profile { modal.configure_default_model(id.clone(), mut host) }
		}
		.configure_tools {
			if id := intent.profile { modal.configure_builtin_tools(id.clone(), mut host) }
		}
		.configure_mcps {
			if id := intent.profile { modal.configure_mcp_tools(id.clone(), mut host) }
		}
		.delete_profile {
			if id := intent.profile { modal.delete_profile(id.clone(), mut host) }
		}
	}
}

pub fn (modal &ManageProfilesModal) mouse_down(mut host Host) {
	focus := modal.focus_handle()
	host.focus(&focus)
}

pub fn (modal &ManageProfilesModal) mouse_down_outside(mut host Host) { host.dismiss() }

pub fn (modal &ManageProfilesModal) render_profile(profile &ProfileEntry, mut host Host) Node {
	focused := host.contains_focused(&profile.navigation)
	mut content := [label(profile.name.clone(), false, .normal)]
	if focused {
		content << Node{
			kind:     .horizontal
			style:    Style{ gap: 1 }
			children: [
				label('Customize', true, .muted),
				key_binding(.confirm, &modal.focus, 0),
			]
		}
	}
	id := 'profile-${profile.id.text()}'
	item := Node{ kind: .list_item, id: id.clone(), toggled: focused, inset: true, sparse: true, click: Intent{ kind: .view_profile, profile: profile.id.clone() }, children: content }
	return Node{ kind: .div, id: id, focus: profile.navigation.clone(), confirm: Intent{ kind: .view_profile, profile: profile.id.clone() }, children: [item] }
}

pub fn (modal &ManageProfilesModal) render_choose_profile(mode &ChooseProfileMode, mut host Host) Node {
	mut children := [separator()]
	mut navigation := []NativeRef{}
	for index in 0 .. mode.builtin_profiles.len {
		profile := &mode.builtin_profiles[index]
		children << modal.render_profile(profile, mut host)
		navigation << profile.navigation.clone()
	}
	if mode.custom_profiles.len > 0 {
		children << separator()
		children << Node{ kind: .div, style: Style{ padding_left: 2, padding_bottom: 1 }, children: [label('Custom Profiles', true, .muted)] }
		for index in 0 .. mode.custom_profiles.len {
			profile := &mode.custom_profiles[index]
			children << modal.render_profile(profile, mut host)
			navigation << profile.navigation.clone()
		}
	}
	children << separator()
	focused := host.contains_focused(&mode.add_new_profile)
	new_item := Node{
		kind:     .list_item
		id:       'new-profile'
		toggled:  focused
		inset:    true
		sparse:   true
		click:    Intent{ kind: .new_profile }
		children: [
			Node{ kind: .icon, icon: .plus },
			label('Add New Profile', false, .normal),
		]
	}
	children << Node{ kind: .div, id: 'new-profile', focus: mode.add_new_profile.clone(), confirm: Intent{ kind: .new_profile }, children: [new_item] }
	navigation << mode.add_new_profile.clone()
	content := Node{ kind: .vertical, style: Style{ padding_bottom: 1 }, children: children }
	return Node{
		kind:       .navigable
		navigation: navigation
		children:   [Node{
			kind:     .div
			focus:    modal.focus_handle()
			style:    Style{ full_size: true }
			children: [
				header('Agent Profiles', .none),
				content,
			]
		}]
	}
}

pub fn (modal &ManageProfilesModal) render_new_profile(mode &NewProfileMode, mut host Host) Node {
	settings := host.settings()
	mut title := 'New Profile'
	mut icon := Icon.plus
	if id := mode.base_profile_id {
		name := settings.profile_name(&id)
		title = 'Fork ${name}'
		icon = .scissors
	}
	return Node{
		kind:     .vertical
		id:       'new-profile'
		focus:    modal.focus_handle()
		children: [
			header(title, icon),
			separator(),
			Node{ kind: .horizontal, style: Style{ padding: 2 }, children: [Node{ kind: .native_view, native: mode.name_editor.clone() }] },
		]
	}
}

fn action_row(id string, item_id string, title string, icon Icon, color ColorRole, focus &NativeRef, action Intent, disabled bool, binding ?Node, mut host Host) Node {
	focused := host.contains_focused(focus)
	mut children := [Node{ kind: .icon, icon: icon, small: true, color: color },
		label(title, false, if color == .error { .error } else { .normal })]
	if item := binding { children << Node{ kind: .div, children: [item] } }
	item := Node{ kind: .list_item, id: item_id, toggled: focused, inset: true, sparse: true, disabled: disabled, click: action.clone(), children: children }
	return Node{ kind: .div, id: id, focus: focus.clone(), confirm: action, children: [item] }
}

pub fn (modal &ManageProfilesModal) render_view_profile(mode &ViewProfileMode, mut host Host) Node {
	settings := host.settings()
	name := settings.profile_name(&mode.profile_id)
	icon := match mode.profile_id.text() {
		'write' { Icon.pencil }
		'ask' { Icon.chat }
		else { Icon.user_round_pen }
	}
	builtin := host.is_builtin(&mode.profile_id)
	children := [separator(),
		action_row('fork-profile', 'fork-profile', 'Fork Profile', .scissors, .muted, &mode.fork_profile, Intent{ kind: .new_profile, profile: mode.profile_id.clone() }, false, none, mut host),
		action_row('configure-default-model', 'model-item', 'Configure Default Model', .zed_assistant, .muted, &mode.configure_default_model, Intent{ kind: .configure_model, profile: mode.profile_id.clone() }, false, none, mut host),
		action_row('configure-builtin-tools', 'configure-builtin-tools-item', 'Configure Built-in Tools', .settings, .muted, &mode.configure_tools, Intent{ kind: .configure_tools, profile: mode.profile_id.clone() }, false, none, mut host),
		action_row('configure-mcps', 'configure-mcp-tools', 'Configure MCP Tools', .tool_hammer, .muted, &mode.configure_mcps, Intent{ kind: .configure_mcps, profile: mode.profile_id.clone() }, false, none, mut host),
		action_row('delete-profile', 'delete-profile', 'Delete Profile', .trash, .error, &mode.delete_profile, Intent{ kind: .delete_profile, profile: mode.profile_id.clone() }, builtin, none, mut host),
		separator(),
		action_row('cancel-item', 'cancel-item', 'Go Back', .arrow_left, .muted, &mode.cancel_item, Intent{ kind: .cancel }, false, key_binding(.cancel, &modal.focus, 12), mut host)]
	return Node{
		kind:       .navigable
		navigation: [mode.fork_profile.clone(), mode.configure_default_model.clone(),
			mode.configure_tools.clone(), mode.configure_mcps.clone(), mode.delete_profile.clone(),
			mode.cancel_item.clone()]
		children:   [Node{
			kind:     .div
			focus:    modal.focus_handle()
			style:    Style{ full_size: true }
			children: [
				header(name, icon),
				Node{ kind: .vertical, style: Style{ padding_bottom: 1 }, children: children },
			]
		}]
	}
}

pub fn (modal &ManageProfilesModal) render(mut host Host) Node {
	content := match modal.mode {
		ChooseProfileMode { modal.render_choose_profile(&modal.mode, mut host) }
		NewProfileMode { modal.render_new_profile(&modal.mode, mut host) }
		ViewProfileMode { modal.render_view_profile(&modal.mode, mut host) }
		ConfigureMode {
			settings := host.settings()
			go_back_item := action_row('cancel-item', 'cancel-item', 'Go Back', .arrow_left, .muted, &modal.focus, Intent{ kind: .cancel }, false, key_binding(.cancel, &modal.focus, 12), mut host)
			name := settings.profile_name(&modal.mode.profile_id)
			title := match modal.mode.kind {
				.tools { '${name} — Configure Built-in Tools' }
				.model { '${name} — Configure Default Model' }
				.mcps { '${name} — Configure MCP Tools' }
			}
			icon := match modal.mode.kind {
				.tools { Icon.settings }
				.model { Icon.zed_agent }
				.mcps { Icon.tool_hammer }
			}
			native := Node{ kind: .native_view, native: modal.mode.picker.clone() }
			picker := if modal.mode.kind == .model {
				Node{ kind: .vertical, style: Style{ width_rems: 34 }, children: [native] }
			} else {
				native
			}
			Node{
				kind:     .vertical
				style:    Style{ padding_bottom: 1 }
				children: [
					header(title, icon),
					separator(),
					picker,
					separator(),
					go_back_item,
				]
			}
		}
	}
	return Node{ kind: .div, style: Style{ elevation: 3, width_rems: 34 }, key_context: 'ManageProfilesModal', listen_cancel: true, listen_confirm: true, capture_mouse_focus: true, dismiss_mouse_down_outside: true, children: [content] }
}
