// SPDX-License-Identifier: GPL-3.0-or-later
module channelstore

import sync.arc
import modules.collaboration.dbbuffers

pub fn init(client arc.Arc[NativeClient], users arc.Arc[NativeUserStore], entity arc.Arc[NativeStore], mut host Host) ChannelStore {
	store := new_channel_store(client, users, entity.downgrade(), mut host)
	host.set_global(entity)
	return store
}

pub fn global(mut host Host) arc.Arc[NativeStore] {
	return host.global_store() or { panic('ChannelStore global is not initialized') }
}

pub fn try_global(mut host Host) ?arc.Arc[NativeStore] { return host.global_store() }

pub fn (channel &Channel) link(mut host Host) string {
	return '${host.server_url()}/channel/${slug(&channel.name)}-${channel.id}'
}

pub fn (channel &Channel) notes_link(heading ?string, mut host Host) string {
	link := channel.link(mut host) + '/notes'
	if text := heading { return link + '#' + slug(&text) }
	return link
}

pub fn (channel &Channel) is_root_channel() bool { return channel.parent_path.len == 0 }

pub fn (channel &Channel) root_id() u64 {
	return if channel.parent_path.len == 0 { channel.id } else { channel.parent_path[0] }
}

pub fn slug(text &string) string {
	mut result := []rune{}
	for ch in text.runes() { result << if is_alphanumeric(ch) { ch } else { `-` } }
	return result.string().trim('-')
}

pub fn (membership &'a ChannelMembership) sort_key['a]() MembershipSortKey['a] {
	return MembershipSortKey['a]{
		role_order:     match membership.role {
			.admin { u8(0) }
			.member { 1 }
			.banned { 2 }
			.talker { 3 }
			.guest { 4 }
		}
		kind_order:     if membership.kind == .member { u8(0) } else { u8(1) }
		username_order: &membership.user.get().username
	}
}

pub fn new_channel_store(client arc.Arc[NativeClient], users arc.Arc[NativeUserStore], entity arc.Weak[NativeStore], mut host Host) ChannelStore {
	mut store := ChannelStore{ client_handle: client, user_store: users, self_handle: entity }
	store.subscriptions << host.register_handler(&store.self_handle, false)
	store.subscriptions << host.register_handler(&store.self_handle, true)
	store.workers << host.schedule(store.work(.watch_status, Request{}))
	store.workers << host.schedule(store.work(.update_queue, Request{}))
	return store
}

fn (store &ChannelStore) work(kind WorkKind, request Request) Work {
	return Work{ kind: kind, client: store.client_handle.clone(), store: store.self_handle.clone(), request: request }
}

pub fn (mut store ChannelStore) initialize(mut host Host) {
	if !store.did_subscribe {
		host.send(&store.client_handle, Request{ kind: .subscribe }) or {
			host.log_error(err.msg())
			return
		}
		store.did_subscribe = true
	}
}

pub fn (mut store ChannelStore) wait_for_channels(timeout_ms u64, mut host Host) arc.Arc[NativeTask] {
	if store.channels_loaded { return host.ready_ok() }
	if host.status(&store.client_handle) == .connected { store.initialize(mut host) }
	return host.schedule(Work{ kind: .wait_channels, client: store.client_handle.clone(), store: store.self_handle.clone(), wait_ms: timeout_ms })
}

// The executor polls with select_biased ordering: loaded, status, then timeout.
// A closed notification stream does not by itself make the wait successful.
pub fn (wait &WaitChannels) poll(mut store ChannelStore, event WaitEvent, mut host Host) !bool {
	match event.kind {
		.loaded { return true }
		.connected { store.initialize(mut host) }
		.timeout {
			return error('${duration_debug(wait.timeout_ms)} elapsed without receiving channels')
		}
		.other, .closed {}
	}
	return false
}

pub fn (store &ChannelStore) client() arc.Arc[NativeClient] { return store.client_handle.clone() }

pub fn (store &'a ChannelStore) favorite_channel_ids['a]() &'a []u64 { return &store.favorites }

pub fn (store &ChannelStore) is_channel_favorited(channel_id u64) bool {
	return channel_id in store.favorites
}

pub fn (mut store ChannelStore) toggle_favorite_channel(channel_id u64, mut host Host) {
	index := store.favorites.index(channel_id)
	if index >= 0 { store.favorites.delete(index) } else { store.favorites << channel_id }
	host.notify()
}

pub fn (mut store ChannelStore) set_favorite_channel_ids(ids []u64, mut host Host) {
	store.favorites = ids
	host.notify()
}

/// Returns the number of unique channels in the store
pub fn (store &ChannelStore) channel_count() int { return store.channel_index.by_id.len }

/// Returns an iterator over all unique channels
pub fn (store &'a ChannelStore) channels['a]() &'a map[u64]arc.Arc[Channel] {
	return &store.channel_index.by_id
}

pub struct OrderedChannel {
pub:
	depth   int
	channel arc.Arc[Channel] @[required]
}

/// Iterate over all entries in the channel DAG
pub fn (store &ChannelStore) ordered_channels() []OrderedChannel {
	mut result := []OrderedChannel{}
	for id in store.channel_index.ordered {
		if channel := store.channel_index.by_id[id] {
			result << OrderedChannel{ depth: channel.get().parent_path.len, channel: channel.clone() }
		}
	}
	return result
}

pub fn (store &ChannelStore) channel_at_index(index int) ?arc.Arc[Channel] {
	if index < 0 || index >= store.channel_index.ordered.len { return none }
	return store.channel_for_id(store.channel_index.ordered[index])
}

pub fn (store &'a ChannelStore) channel_invitations['a]() &'a []arc.Arc[Channel] {
	return &store.invitations
}

pub fn (store &ChannelStore) channel_for_id(id u64) ?arc.Arc[Channel] {
	if value := store.channel_index.by_id[id] { return value.clone() }
	return none
}

pub fn (store &ChannelStore) is_channel_admin(id u64) bool {
	return store.channel_role(id) == .admin
}

pub fn (store &ChannelStore) is_root_channel(id u64) bool {
	if channel := store.channel_index.by_id[id] { return channel.get().is_root_channel() }
	return false
}

pub fn (store &ChannelStore) is_public_channel(id u64) bool {
	if channel := store.channel_index.by_id[id] { return channel.get().visibility == .public }
	return false
}

pub fn (store &ChannelStore) channel_capability(id u64) Capability {
	return if store.channel_role(id) in [.admin, .member] { .read_write } else { .read_only }
}

pub fn (store &ChannelStore) channel_role(id u64) Role {
	channel := store.channel_index.by_id[id] or { return .guest }
	root_id := channel.get().root_id()
	if root_id !in store.channel_index.by_id { return .guest }
	state := store.states[root_id] or { return .guest }
	return state.role or { Role.guest }
}

// This snapshot clones Arc handles, retaining shared User identity.
pub fn (store &ChannelStore) channel_participants(id u64) []arc.Arc[User] {
	mut result := []arc.Arc[User]{}
	if users := store.participants[id] {
		for user in users { result << user.clone() }
	}
	return result
}

pub fn (store &ChannelStore) has_channel_buffer_changed(id u64) bool {
	if state := store.states[id] { return state.has_channel_buffer_changed() }
	return false
}

pub fn (mut store ChannelStore) acknowledge_notes_version(id u64, epoch u64, version &dbbuffers.GlobalVersion, mut host Host) {
	mut state := if existing := store.states[id] { existing.clone() } else { ChannelState{} }
	state.acknowledge_notes_version(epoch, version)
	store.states[id] = state
	host.notify()
}

pub fn (mut store ChannelStore) update_latest_notes_version(id u64, epoch u64, version &dbbuffers.GlobalVersion, mut host Host) {
	mut state := if existing := store.states[id] { existing.clone() } else { ChannelState{} }
	state.update_latest_notes_version(epoch, version)
	store.states[id] = state
	host.notify()
}

pub fn (mut state ChannelState) set_role(role Role) { state.role = role }

pub fn (state &ChannelState) has_channel_buffer_changed() bool {
	if state.latest.epoch > state.observed.epoch { return true }
	if state.latest.epoch != state.observed.epoch { return false }
	for replica, timestamp in state.latest.version.values {
		if timestamp > state.observed.version.values[replica] { return true }
	}
	return false
}

pub fn (mut state ChannelState) acknowledge_notes_version(epoch u64, version &dbbuffers.GlobalVersion) {
	if state.observed.epoch == epoch {
		for replica, timestamp in version.values {
			state.observed.version.observe(replica, timestamp)
		}
	} else {
		state.observed = NotesVersion{ epoch: epoch, version: version.clone() }
	}
}

pub fn (mut state ChannelState) update_latest_notes_version(epoch u64, version &dbbuffers.GlobalVersion) {
	if state.latest.epoch == epoch {
		for replica, timestamp in version.values {
			state.latest.version.observe(replica, timestamp)
		}
	} else {
		state.latest = NotesVersion{ epoch: epoch, version: version.clone() }
	}
}

fn duration_debug(milliseconds u64) string {
	if milliseconds == 0 { return '0ns' }
	if milliseconds < 1000 { return '${milliseconds}ms' }
	seconds := milliseconds / 1000
	remainder := milliseconds % 1000
	if remainder == 0 { return '${seconds}s' }
	fractional := '${remainder:03}'.trim_right('0')
	return '${seconds}.${fractional}s'
}
