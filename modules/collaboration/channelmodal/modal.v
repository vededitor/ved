// SPDX-License-Identifier: GPL-3.0-or-later
module channelmodal

pub fn new_modal(user_store NativeHandle, channel_store NativeHandle, channel_id u64, mode Mode,
	owner NativeHandle, picker NativeHandle, focus NativeHandle, mut runtime Runtime) !ChannelModal {
	runtime.observe_channel(channel_store.id(), ChannelObserver{ modal: owner.downgrade() })!
	mut delegate := ChannelModalDelegate{
		channel_modal: owner.downgrade()
		picker:        picker.downgrade()
		user_store:    user_store
		channel_store: channel_store.clone()
		channel_id:    channel_id
		mode:          mode
	}
	// Picker::uniform_list performs its initial empty-query search in new().
	initial_search := delegate.update_matches('')
	return ChannelModal{
		channel_store: channel_store
		channel_id:    channel_id
		owner:         owner
		picker:        picker
		focus:         focus
		delegate:      delegate
		searches:      [initial_search]
	}
}

pub fn (mut modal ChannelModal) toggle_mode(mut runtime Runtime) {
	mode := if modal.delegate.mode == .manage_members {
		Mode.invite_members
	} else {
		Mode.manage_members
	}
	modal.set_mode(mode, mut runtime)
}

pub fn (mut modal ChannelModal) set_mode(mode Mode, mut runtime Runtime) {
	modal.delegate.mode = mode
	modal.delegate.selected = 0
	modal.query = ''.clone()
	// The native Picker replaces its pending Task on each new query.
	modal.searches = []SearchTask{}
	modal.searches << modal.delegate.update_matches(modal.query.clone())
	runtime.notify(modal.picker.id())
	runtime.notify(modal.owner.id())
}

pub fn (mut modal ChannelModal) set_channel_visibility(selection ToggleState) {
	if selection == .indeterminate { return }
	modal.visibility_tasks << VisibilityTask{
		store:      modal.channel_store.clone()
		channel_id: modal.channel_id
		visibility: if selection == .selected { .public_ } else { .members }
	}
}

pub fn (task VisibilityTask) run(mut runtime Runtime) {
	run_visibility_task(task, mut runtime)
}

fn run_visibility_task(task VisibilityTask, mut runtime Runtime) {
	runtime.set_visibility(task.store.id(), task.channel_id, task.visibility) or { runtime.log_error(err.msg()) }
}

pub fn (modal &ChannelModal) dismiss(mut runtime Runtime) { runtime.dismiss(modal.owner.id()) }

pub fn (modal &ChannelModal) focus_handle() NativeHandle { return modal.focus.clone() }

pub fn delegate_name() string { return 'channel modal' }

pub fn (_ &ChannelModalDelegate) placeholder_text() string {
	return 'Search collaborator by username...'
}

pub fn (delegate &ChannelModalDelegate) match_count() int {
	return if delegate.mode == .manage_members {
		delegate.matching_member_indices.len
	} else {
		delegate.matching_users.len
	}
}

pub fn (delegate &ChannelModalDelegate) selected_index() int { return delegate.selected }

pub fn (mut delegate ChannelModalDelegate) set_selected_index(index int) {
	assert index >= 0
	delegate.selected = index
}
