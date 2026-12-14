// SPDX-License-Identifier: GPL-3.0-or-later
module channelmodal

import sync.arc

pub struct MenuCallback implements Owned, IClone {
pub:
	picker  NativeHandle
	user_id u64
	kind    OperationKind
	role    ChannelRole
}

pub struct MenuEntry implements Owned, IClone {
pub:
	text      string
	separator bool
	callbacks []MenuCallback
}

pub struct MenuDismissal implements Owned {
pub:
	picker arc.Weak[NativeLease]
}

pub struct MenuResources implements Owned {
pub:
	menu         NativeHandle
	subscription NativeHandle
}

pub struct MenuSession implements Owned {
pub:
	entries   []MenuEntry
	resources MenuResources
}

pub struct Label implements Owned {
pub:
	text  string
	muted bool
}

pub struct MatchView implements Owned {
pub:
	index         int
	inset         bool   = true
	spacing       string = 'sparse'
	selected      bool
	avatar_uri    string
	username      string
	labels        []Label
	ellipsis      bool
	ellipsis_id   string = 'ellipsis'
	end_slot_gap  int    = 2
	menus         []NativeHandle
	menu_anchor   string = 'top_right'
	menu_deferred bool   = true
	menu_priority int    = 1
}

pub struct ModeTab implements Owned {
pub:
	id              string
	label           string
	mode            Mode
	selected        bool
	styles          []string = ['px_2', 'py_1', 'cursor_pointer', 'border_b_2']
	selected_border string   = 'theme.border'
}

pub struct ModalView implements Owned {
pub:
	empty                  bool
	query                  string
	picker_embedded        bool   = true
	picker_uniform_list    bool   = true
	key_context            string = 'ChannelModal'
	elevation              int    = 3
	channel_name           string
	channel_id             u64
	visibility             ToggleState
	checkbox_id            string = 'is-public'
	checkbox_label         string = 'Public'
	copy_link              bool
	copy_link_id           string   = 'copy-link'
	copy_link_label        string   = 'Copy Link'
	copy_link_label_size   string   = 'Small'
	icon                   string   = 'Hash'
	icon_size              string   = 'Medium'
	header_styles          []string = ['v_flex', 'px_2', 'py_1', 'gap_2']
	title_styles           []string = ['h_flex', 'w_px', 'flex_1', 'gap_1']
	visibility_styles      []string = ['h_flex', 'w_full', 'justify_between']
	visibility_height_rems f32      = 22.0 / 16.0
	line_height_rems       f32      = 1.25
	tabs                   []ModeTab
	pickers                []NativeHandle
}

pub fn (modal &ChannelModal) render(runtime &Runtime) ModalView {
	return render_modal(modal, runtime)
}

fn render_modal(modal &ChannelModal, runtime &Runtime) ModalView {
	channel := runtime.channel_for_id(modal.channel_store.id(), modal.channel_id) or { return ModalView{ empty: true } }
	return ModalView{
		query:        modal.query.clone()
		channel_name: channel.name.clone()
		channel_id:   channel.id
		visibility:   if channel.visibility == .public_ { .selected } else { .unselected }
		copy_link:    channel.visibility == .public_
		tabs:         [
			ModeTab{ id: 'manage-members', label: 'Manage Members', mode: .manage_members, selected: modal.delegate.mode == .manage_members },
			ModeTab{ id: 'invite-members', label: 'Invite Members', mode: .invite_members, selected: modal.delegate.mode == .invite_members },
		]
		pickers:      [modal.picker.clone()]
	}
}

pub fn (delegate &ChannelModalDelegate) render_match(index int, selected bool, runtime &Runtime) ?MatchView {
	user := delegate.user_at_index(index) or { return none }
	return render_user(delegate, index, selected, user, runtime)
}

fn render_user(delegate &ChannelModalDelegate, index int, selected bool, user arc.Arc[User], runtime &Runtime) MatchView {
	status := delegate.member_status(user.get().legacy_id, runtime)
	is_me := runtime.current_user_id(delegate.user_store.id()) == ?u64(user.get().legacy_id)
	mut labels := []Label{}
	mut menus := []NativeHandle{}
	if delegate.mode == .manage_members {
		if status == ?MemberKind(.invitee) { labels << Label{ text: 'Invited' } }
		if member := delegate.member_at_index(index) {
			if member.role == .admin { labels << Label{ text: 'Admin' } }
			if member.role == .guest { labels << Label{ text: 'Guest' } }
		}
		if is_me { labels << Label{ text: 'You', muted: true } }
		if selected && delegate.context_menu.len > 0 {
			menus << delegate.context_menu[0].resources.menu.clone()
		}
	} else {
		if status == ?MemberKind(.invitee) { labels << Label{ text: 'Invited' } }
		if status == ?MemberKind(.member) { labels << Label{ text: 'Member' } }
	}
	return MatchView{
		index:      index
		selected:   selected
		avatar_uri: user.get().avatar_uri.clone()
		username:   user.get().username.clone()
		labels:     labels
		menus:      menus
		ellipsis:   delegate.mode == .manage_members && !is_me
	}
}

pub enum ModalAction {
	toggle_mode
	cancel
	manage_members
	invite_members
	copy_link
}

pub fn (mut modal ChannelModal) dispatch(action ModalAction, mut runtime Runtime) {
	dispatch_modal(mut modal, action, mut runtime)
}

fn dispatch_modal(mut modal ChannelModal, action ModalAction, mut runtime Runtime) {
	match action {
		.toggle_mode { modal.toggle_mode(mut runtime) }
		.cancel { modal.dismiss(mut runtime) }
		.manage_members { modal.set_mode(.manage_members, mut runtime) }
		.invite_members { modal.set_mode(.invite_members, mut runtime) }
		.copy_link {
			if channel := runtime.channel_for_id(modal.channel_store.id(), modal.channel_id) {
				runtime.write_clipboard(channel.link.clone())
			}
		}
	}
}
