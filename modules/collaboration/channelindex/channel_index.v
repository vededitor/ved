// SPDX-License-Identifier: GPL-3.0-or-later
module channelindex

import sync.arc
import modules.collaboration.channelstore

pub struct ChannelIndex {
mut:
	channels_ordered []u64
	channels_by_id map[u64]arc.Arc[channelstore.Channel]
}

pub fn (index &'a ChannelIndex) by_id['a]() &'a map[u64]arc.Arc[channelstore.Channel] {
	return &index.channels_by_id
}

pub fn (index &'a ChannelIndex) ordered_channels['a]() &'a []u64 {
	return &index.channels_ordered
}

pub fn (mut index ChannelIndex) clear() {
	index.channels_ordered.clear()
	index.channels_by_id.clear()
}

// Delete the given channels from this index.
pub fn (mut index ChannelIndex) delete_channels(channels &[]u64) {
	for id in *channels {
		index.channels_by_id.delete(id)
	}
	mut kept := []u64{}
	for id in index.channels_ordered {
		if id !in *channels { kept << id }
	}
	index.channels_ordered = kept
}

// A guard for ensuring that the paths index maintains its sort and uniqueness
// invariants after a series of insertions. V scopes the bulk operation under
// a single exclusive borrow, with deferred sorting in place of Rust Drop.
pub fn (mut index ChannelIndex) bulk_insert(channels []channelstore.Channel) []bool {
	defer { index.sort_and_dedup() }
	mut result := []bool{cap: channels.len}
	for i in 0 .. channels.len {
		result << index.insert_channel(channels[i].clone())
	}
	return result
}

fn (mut index ChannelIndex) insert_channel(channel channelstore.Channel) bool {
	mut changed := false
	if old := index.channels_by_id[channel.id] {
		existing := old.get()
		changed = existing.visibility != channel.visibility || existing.name != channel.name || existing.parent_path != channel.parent_path || existing.channel_order != channel.channel_order
	} else {
		index.insert_root(channel.id)
	}
	// Arc::make_mut translates to replacing the owner with a new Arc. Any
	// external clone of the previous channel continues to see the old value.
	id := channel.id
	index.channels_by_id[id] = arc.new(channel)
	return changed
}

fn (mut index ChannelIndex) insert_root(channel_id u64) {
	index.channels_ordered << channel_id
}

struct SortPart {
	order int
	id u64
}

fn (index &ChannelIndex) channel_path_sorting_key(id u64) []SortPart {
	mut result := []SortPart{}
	if handle := index.channels_by_id[id] {
		channel := handle.get()
		for parent in channel.parent_path {
			if parent_handle := index.channels_by_id[parent] {
				result << SortPart{order: parent_handle.get().channel_order, id: parent}
			}
		}
		result << SortPart{order: channel.channel_order, id: channel.id}
	}
	return result
}

fn key_less(a &[]SortPart, b &[]SortPart) bool {
	n := if a.len < b.len { a.len } else { b.len }
	for i in 0 .. n {
		if (*a)[i].order != (*b)[i].order { return (*a)[i].order < (*b)[i].order }
		if (*a)[i].id != (*b)[i].id { return (*a)[i].id < (*b)[i].id }
	}
	return a.len < b.len
}

fn (mut index ChannelIndex) sort_and_dedup() {
	for i in 1 .. index.channels_ordered.len {
		id := index.channels_ordered[i]
		key := index.channel_path_sorting_key(id)
		mut j := i
		for j > 0 {
			previous := index.channel_path_sorting_key(index.channels_ordered[j - 1])
			if !key_less(&key, &previous) { break }
			index.channels_ordered[j] = index.channels_ordered[j - 1]
			j--
		}
		index.channels_ordered[j] = id
	}
	mut unique := []u64{}
	for id in index.channels_ordered {
		if unique.len == 0 || unique.last() != id { unique << id }
	}
	index.channels_ordered = unique
}
