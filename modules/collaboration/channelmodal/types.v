// SPDX-License-Identifier: GPL-3.0-or-later
module channelmodal

import sync.arc
import modules.search.fuzzymatcher

/// Toggles between invite members and manage members mode.
pub struct ToggleMode implements Owned, IClone {}

pub fn (_ &ToggleMode) name() string { return 'channel_modal::ToggleMode' }

pub enum Mode {
	manage_members
	invite_members
}

pub enum ChannelRole {
	admin
	member
	banned
	talker
	guest
}

pub enum MemberKind {
	member
	invitee
}

pub enum Visibility {
	members
	public_
}

pub enum ToggleState {
	unselected
	selected
	indeterminate
}

pub struct User implements Owned, IClone {
pub:
	legacy_id  u64
	username   string
	avatar_uri string
}

pub struct Membership implements Owned, IClone {
pub:
	user arc.Arc[User]
	kind MemberKind
pub mut:
	role ChannelRole
}

pub struct Channel implements Owned, IClone {
pub:
	id         u64
	name       string
	visibility Visibility
	link       string
}

// The final-release callback destroys the actual retained native resource.
pub struct NativeLease implements Owned, Drop {
pub:
	id      u64
	release fn (u64) @[required]
}

pub fn (mut lease NativeLease) drop() { lease.release(lease.id) }

pub struct NativeHandle implements Owned, IClone, Drop {
mut:
	core arc.Arc[NativeLease]
}

pub fn native_handle(id u64, release fn (u64)) NativeHandle {
	return NativeHandle{ core: arc.new(NativeLease{ id: id, release: release }) }
}

pub fn (handle &NativeHandle) id() u64 { return handle.core.get().id }

pub fn (handle &NativeHandle) clone() NativeHandle {
	return NativeHandle{ core: handle.core.clone() }
}

pub fn (handle &NativeHandle) downgrade() arc.Weak[NativeLease] { return handle.core.downgrade() }

pub fn (handle &NativeHandle) strong_count() u64 { return handle.core.strong_count() }

pub fn (mut handle NativeHandle) drop() { handle.core.drop() }

fn same_weak(left &arc.Weak[NativeLease], right &arc.Weak[NativeLease]) bool {
	if owner := left.upgrade() { return compare_weak_owner(owner, right) }
	return false
}

fn compare_weak_owner(owner arc.Arc[NativeLease], right &arc.Weak[NativeLease]) bool {
	if other := right.upgrade() { return compare_owners(owner, other) }
	drop_owned(owner)
	return false
}

fn compare_owners(left arc.Arc[NativeLease], right arc.Arc[NativeLease]) bool {
	equal := arc.ptr_eq(&left, &right)
	drop_owned(left)
	drop_owned(right)
	return equal
}

fn handle_matches(handle &NativeHandle, weak &arc.Weak[NativeLease]) bool {
	if owner := weak.upgrade() { return compare_handle_owner(handle, owner) }
	return false
}

fn compare_handle_owner(handle &NativeHandle, owner arc.Arc[NativeLease]) bool {
	equal := arc.ptr_eq(&handle.core, &owner)
	drop_owned(owner)
	return equal
}

pub struct ChannelObserver implements Owned {
pub:
	modal arc.Weak[NativeLease]
}

pub fn (observer &ChannelObserver) changed(mut runtime Runtime) {
	if owner := observer.modal.upgrade() { notify_owner(owner, mut runtime) }
}

fn notify_owner(owner arc.Arc[NativeLease], mut runtime Runtime) { runtime.notify(owner.get().id) }

fn dismiss_owner(owner arc.Arc[NativeLease], mut runtime Runtime) {
	runtime.dismiss(owner.get().id)
}

// Native allocation, scheduling and server operations are typed host boundaries.
pub interface Runtime {
	channel_for_id(store_id u64, channel_id u64) ?Channel
	current_user_id(store_id u64) ?u64
	has_pending_invite(store_id u64, channel_id u64, user_id u64) bool
mut:
	observe_channel(store_id u64, observer ChannelObserver) !
	search_members(store_id u64, channel_id u64, query &string, limit int) ![]Membership
	search_users(store_id u64, query &string) ![]arc.Arc[User]
	set_visibility(store_id u64, channel_id u64, visibility Visibility) !
	set_member_role(store_id u64, channel_id u64, user_id u64, role ChannelRole) !
	remove_member(store_id u64, channel_id u64, user_id u64) !
	invite_member(store_id u64, channel_id u64, user_id u64, role ChannelRole) !
	create_menu(entries &[]MenuEntry) !NativeHandle
	subscribe_menu(menu_id u64, dismissal MenuDismissal) !NativeHandle
	focus_picker(id u64)
	focus_menu(id u64)
	notify(id u64)
	dismiss(id u64)
	write_clipboard(text string)
	log_error(message string)
	prompt_error(title string, message string)
}

pub struct ChannelModal implements Owned {
pub:
	channel_store NativeHandle
	channel_id    u64
	owner         NativeHandle
	picker        NativeHandle
	focus         NativeHandle
pub mut:
	delegate         ChannelModalDelegate
	query            string
	searches         []SearchTask
	visibility_tasks []VisibilityTask
}

pub struct ChannelModalDelegate implements Owned {
pub:
	channel_modal arc.Weak[NativeLease]
	picker        arc.Weak[NativeLease]
	user_store    NativeHandle
	channel_store NativeHandle
	channel_id    u64
pub mut:
	matching_users          []arc.Arc[User]
	matching_member_indices []int
	selected                int
	mode                    Mode
	match_candidates        []fuzzymatcher.StringCandidate
	members                 []Membership
	has_all_members         bool
	context_menu            []MenuSession
	operations              []OperationTask
}

pub enum SearchKind {
	local
	members
	users
}

pub struct SearchTask implements Owned {
pub:
	kind       SearchKind
	query      string
	picker     arc.Weak[NativeLease]
	store      NativeHandle
	channel_id u64
	indices    []int
}

pub struct SearchResult implements Owned {
pub:
	kind    SearchKind
	query   string
	picker  arc.Weak[NativeLease]
	indices []int
	members []Membership
	users   []arc.Arc[User]
}

pub struct VisibilityTask implements Owned {
pub:
	store      NativeHandle
	channel_id u64
	visibility Visibility
}

pub enum OperationKind {
	set_role
	remove
	invite
}

pub struct OperationTask implements Owned {
pub:
	kind       OperationKind
	store      NativeHandle
	picker     arc.Weak[NativeLease]
	channel_id u64
	user_id    u64
	role       ChannelRole
pub mut:
	users []arc.Arc[User]
}
