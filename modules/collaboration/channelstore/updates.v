// SPDX-License-Identifier: GPL-3.0-or-later
module channelstore

import sync.arc
import modules.collaboration.dbbuffers

pub fn (mut index ChannelIndex) clear() {
	index.by_id.clear()
	index.ordered.clear()
}

fn (mut index ChannelIndex) delete_channels(ids &[]u64) {
	for id in ids { index.by_id.delete(id) }
	index.ordered = index.ordered.filter(it !in ids)
}

fn (mut index ChannelIndex) insert(channel Channel) bool {
	id := channel.id
	mut changed := false
	if old := index.by_id[id] {
		previous := old.get()
		changed = previous.visibility != channel.visibility || previous.name != channel.name || previous.parent_path != channel.parent_path || previous.channel_order != channel.channel_order
	} else {
		index.ordered << id
	}
	index.by_id[id] = arc.new(channel)
	return changed
}

struct PathPart {
	order int
	id    u64
}

fn (index &ChannelIndex) sort_key(id u64) []PathPart {
	mut result := []PathPart{}
	if channel := index.by_id[id] {
		for parent_id in channel.get().parent_path {
			if parent := index.by_id[parent_id] {
				result << PathPart{parent.get().channel_order, parent_id}
			}
		}
		result << PathPart{channel.get().channel_order, id}
	}
	return result
}

fn (index &ChannelIndex) compare(a u64, b u64) int {
	left := index.sort_key(a)
	right := index.sort_key(b)
	for i in 0 .. if left.len < right.len { left.len } else { right.len } {
		if left[i].order != right[i].order {
			return if left[i].order < right[i].order { -1 } else { 1 }
		}
		if left[i].id != right[i].id { return if left[i].id < right[i].id { -1 } else { 1 } }
	}
	return if left.len < right.len {
		-1
	} else if left.len > right.len {
		1
	} else {
		0
	}
}

fn (mut index ChannelIndex) finish_insert() {
	for i in 1 .. index.ordered.len {
		mut j := i
		for j > 0 && index.compare(index.ordered[j - 1], index.ordered[j]) > 0 {
			previous := index.ordered[j - 1]
			index.ordered[j - 1] = index.ordered[j]
			index.ordered[j] = previous
			j--
		}
	}
	mut unique := []u64{}
	for id in index.ordered { if unique.len == 0 || unique.last() != id { unique << id } }
	index.ordered = unique
}

pub fn (mut store ChannelStore) handle_update_channels(payload UpdateChannels) {
	store.update_queue << payload
}

// The executor awaits the returned task before draining the next queued update.
pub fn (mut store ChannelStore) process_next_update(mut host Host) []arc.Arc[NativeTask] {
	if store.update_queue.len == 0 { return []arc.Arc[NativeTask]{} }
	payload := store.update_queue[0].clone()
	store.update_queue.delete(0)
	return store.update_channels(payload, mut host)
}

pub fn (mut store ChannelStore) handle_update_user_channels(payload UpdateUserChannels, mut host Host) {
	for buffer in payload.observed_channel_buffer_version {
		version := dbbuffers.version_from_wire(&buffer.version)
		store.acknowledge_notes_version(buffer.channel_id, buffer.epoch, &version, mut host)
	}
	for membership in payload.channel_memberships {
		if membership.role < 0 || membership.role > 4 { continue }
		role := match membership.role {
			0 { Role.admin }
			1 { .member }
			2 { .guest }
			3 { .banned }
			else { .talker }
		}
		mut state := if old := store.states[membership.channel_id] {
			old.clone()
		} else {
			ChannelState{}
		}
		state.set_role(role)
		store.states[membership.channel_id] = state
	}
}

pub fn (mut store ChannelStore) update_channels(payload UpdateChannels, mut host Host) []arc.Arc[NativeTask] {
	if payload.remove_channel_invitations.len > 0 {
		mut retained := []arc.Arc[Channel]{}
		for invitation in store.invitations {
			if invitation.get().id !in payload.remove_channel_invitations {
				retained << invitation.clone()
			}
		}
		store.invitations = retained
	}
	for channel in payload.channel_invitations {
		mut index := 0
		for index < store.invitations.len && store.invitations[index].get().id < channel.id {
			index++
		}
		if index < store.invitations.len && store.invitations[index].get().id == channel.id {
			old := store.invitations[index].get()
			// Arc::make_mut preserves other owners' snapshots. Invitations only change name.
			store.invitations[index] = arc.new(Channel{ id: old.id, name: channel.name.clone(), visibility: old.visibility, parent_path: old.parent_path.clone(), channel_order: old.channel_order })
		} else {
			store.invitations.insert(index, arc.new(channel.clone()))
		}
	}
	changed := payload.channels.len > 0 || payload.delete_channels.len > 0 || payload.latest_channel_buffer_versions.len > 0
	if changed {
		if payload.delete_channels.len > 0 {
			store.channel_index.delete_channels(&payload.delete_channels)
			for id in payload.delete_channels { store.participants.delete(id) }
			store.favorites = store.favorites.filter(it !in payload.delete_channels)
			for id in payload.delete_channels {
				mut reinserted := false
				for channel in payload.channels {
					if channel.id == id {
						reinserted = true
						break
					}
				}
				if reinserted { continue }
				if handle := store.opened_buffers[id] {
					if handle is OpenBuffer {
						if buffer := handle.buffer.upgrade() { host.disconnect(&buffer) }
					}
				}
				store.opened_buffers.delete(id)
			}
		}
		for channel in payload.channels {
			id := channel.id
			if store.channel_index.insert(channel.clone()) {
				if handle := store.opened_buffers[id] {
					if handle is OpenBuffer {
						if buffer := handle.buffer.upgrade() { host.channel_changed(&buffer) }
					}
				}
			}
		}
		store.channel_index.finish_insert()
		for latest in payload.latest_channel_buffer_versions {
			version := dbbuffers.version_from_wire(&latest.version)
			mut state := ChannelState{}
			if previous_state := store.states[latest.channel_id] { state = previous_state.clone() }
			state.update_latest_notes_version(latest.epoch, &version)
			store.states[latest.channel_id] = state
		}
		store.channels_loaded = true
		host.loaded(true) or { host.log_error(err.msg()) }
	}
	host.notify()
	if payload.channel_participants.len == 0 { return []arc.Arc[NativeTask]{} }
	mut ids := []u64{}
	for entry in payload.channel_participants {
		for id in entry.participant_user_ids { if id !in ids { ids << id } }
	}
	ids.sort()
	task := host.schedule(Work{ kind: .participants, client: store.client_handle.clone(), store: store.self_handle.clone(), user_store: [store.user_store.clone()], participants: payload.channel_participants.clone(), user_ids: ids })
	return [task]
}

pub fn (mut store ChannelStore) apply_participants(entries &[]ParticipantEntry, users &[]arc.Arc[User], mut host Host) {
	for entry in entries {
		mut participants := []arc.Arc[User]{}
		for id in entry.participant_user_ids {
			mut low := 0
			mut high := users.len
			for low < high {
				mid := (low + high) / 2
				if users[mid].get().legacy_id < id { low = mid + 1 } else { high = mid }
			}
			if low < users.len && users[low].get().legacy_id == id {
				participants << users[low].clone()
			}
		}
		for i in 1 .. participants.len {
			mut j := i
			for j > 0 && participants[j - 1].get().legacy_id > participants[j].get().legacy_id {
				left := participants[j - 1].clone()
				participants[j - 1] = participants[j].clone()
				participants[j] = left
				j--
			}
		}
		store.participants[entry.channel_id] = participants
	}
	host.notify()
}
