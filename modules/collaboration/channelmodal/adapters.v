// SPDX-License-Identifier: GPL-3.0-or-later
module channelmodal

import sync.arc

// Compileable external-module placeholders. A host must replace these native
// operations; no successful network request, entity or UI event is fabricated.
pub struct MissingRuntime {}

fn (_ &MissingRuntime) channel_for_id(_ u64, _ u64) ?Channel {
	panic('ChannelStore.channel_for_id adapter is missing')
}

fn (_ &MissingRuntime) current_user_id(_ u64) ?u64 {
	panic('UserStore.current_user adapter is missing')
}

fn (_ &MissingRuntime) has_pending_invite(_ u64, _ u64, _ u64) bool {
	panic('ChannelStore.has_pending_channel_invite adapter is missing')
}

fn (mut _ MissingRuntime) observe_channel(_ u64, observer ChannelObserver) ! {
	drop_owned(observer)
	return error('GPUI channel observer adapter is missing')
}

fn (mut _ MissingRuntime) search_members(_ u64, _ u64, _ &string, _ int) ![]Membership {
	return error('ChannelStore.fuzzy_search_members adapter is missing')
}

fn (mut _ MissingRuntime) search_users(_ u64, _ &string) ![]arc.Arc[User] {
	return error('UserStore.fuzzy_search_users adapter is missing')
}

fn (mut _ MissingRuntime) set_visibility(_ u64, _ u64, _ Visibility) ! {
	return error('ChannelStore.set_channel_visibility adapter is missing')
}

fn (mut _ MissingRuntime) set_member_role(_ u64, _ u64, _ u64, _ ChannelRole) ! {
	return error('ChannelStore.set_member_role adapter is missing')
}

fn (mut _ MissingRuntime) remove_member(_ u64, _ u64, _ u64) ! {
	return error('ChannelStore.remove_member adapter is missing')
}

fn (mut _ MissingRuntime) invite_member(_ u64, _ u64, _ u64, _ ChannelRole) ! {
	return error('ChannelStore.invite_member adapter is missing')
}

fn (mut _ MissingRuntime) create_menu(_ &[]MenuEntry) !NativeHandle {
	return error('GPUI context-menu adapter is missing')
}

fn (mut _ MissingRuntime) subscribe_menu(_ u64, dismissal MenuDismissal) !NativeHandle {
	drop_owned(dismissal)
	return error('GPUI menu subscription adapter is missing')
}

fn (mut _ MissingRuntime) focus_picker(_ u64) { panic('GPUI picker-focus adapter is missing') }

fn (mut _ MissingRuntime) focus_menu(_ u64) { panic('GPUI menu-focus adapter is missing') }

fn (mut _ MissingRuntime) notify(_ u64) { panic('GPUI notify adapter is missing') }

fn (mut _ MissingRuntime) dismiss(_ u64) { panic('GPUI dismiss adapter is missing') }

fn (mut _ MissingRuntime) write_clipboard(_ string) { panic('GPUI clipboard adapter is missing') }

fn (mut _ MissingRuntime) log_error(_ string) { panic('GPUI logging adapter is missing') }

fn (mut _ MissingRuntime) prompt_error(_ string, _ string) {
	panic('GPUI error-prompt adapter is missing')
}
