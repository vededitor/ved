// SPDX-License-Identifier: GPL-3.0-or-later
module collabpanel

fn user_index(snapshot &Snapshot, id u64) ?int {
	for i in 0 .. snapshot.users.len { if snapshot.users[i].id == id { return i } }
	return none
}

fn channel_index(snapshot &Snapshot, id u64) ?int {
	for i in 0 .. snapshot.channels.len { if snapshot.channels[i].id == id { return i } }
	return none
}

pub fn channel_root(channel &Channel) u64 {
	return if channel.parent_path.len > 0 { channel.parent_path[0] } else { channel.id }
}

fn matches_for_users(host &Host, users &[]User, query &string) ![]StringMatch {
	mut candidates := []Candidate{}
	for i in 0 .. users.len { candidates << Candidate{ id: i, text: users[i].username.clone() } }
	return host.match_strings(&candidates, query)
}

fn matches_for_channels(host &Host, channels &[]Channel, query &string) ![]StringMatch {
	mut candidates := []Candidate{}
	for i in 0 .. channels.len { candidates << Candidate{ id: i, text: channels[i].name.clone() } }
	return host.match_strings(&candidates, query)
}

fn has_match(matches &[]StringMatch, index int) bool {
	for m in matches { if m.candidate_id == index { return true } }
	return false
}

fn owned_match(matches &[]StringMatch, index int) []StringMatch {
	for i in 0 .. matches.len {
		if matches[i].candidate_id == index { return [matches[i].clone()] }
	}
	return []StringMatch{}
}

fn add_participant(mut entries []ListEntry, participant &Participant, pending bool) {
	entries << ListEntry{ kind: .call_participant, user: participant.user.clone(), peer_id: participant.peer_id, is_pending: pending, role: participant.role }
	for i in 0 .. participant.projects.len {
		entries << ListEntry{ kind: .participant_project, project_id: participant.projects[i].id, worktree_root_names: participant.projects[i].worktree_root_names.clone(), host_user_id: participant.user.id, is_last: i == participant.projects.len - 1 && !participant.sharing_screen }
	}
	if participant.sharing_screen {
		entries << ListEntry{ kind: .participant_screen, peer_id: participant.peer_id, is_last: true }
	}
}

struct RemoteMatch implements IClone {
	value StringMatch
	guest bool
}

// This is the source's identity comparison, deliberately excluding mutable
// presentation state such as names, selection, role and participant projects.
pub fn entries_equal(a &ListEntry, b &ListEntry) bool {
	if a.kind != b.kind { return false }
	return match a.kind {
		.header { a.section == b.section }
		.call_participant, .incoming_request, .outgoing_request { a.user.id == b.user.id }
		.participant_project { a.project_id == b.project_id }
		.participant_screen { a.peer_id == b.peer_id }
		.channel { a.channel.id == b.channel.id && a.is_favorite == b.is_favorite }
		.channel_notes { a.channel_id == b.channel_id }
		.channel_invite { a.channel.id == b.channel.id }
		.contact { a.contact.user.id == b.contact.user.id }
		.channel_editor { a.depth == b.depth }
		.contact_placeholder { true }
	}
}

fn find_entry(entries &[]ListEntry, value &ListEntry) ?int {
	for i in 0 .. entries.len { if entries_equal(&(*entries)[i], value) { return i } }
	return none
}

pub fn update_entries(mut p CollabPanel, select_same_item bool) ! {
	query := p.filter_text.clone()
	mut previous := EntryBatch{}
	if ix := p.selection {
		if ix >= 0 && ix < p.entries.len { previous.items << p.entries[ix].clone() }
	}
	old := EntryBatch{ items: p.entries }
	p.entries = []ListEntry{}
	mut scroll_top := false
	if p.snapshot.room.present {
		p.entries << ListEntry{ kind: .header, section: .active_call }
		mut had_call := false
		for entry in old.items {
			if entry.kind == .header && entry.section == .active_call {
				had_call = true
				break
			}
		}
		scroll_top = !had_call
		if Section.active_call !in p.collapsed_sections {
			if query.len == 0 {
				if cid := p.snapshot.room.channel_id {
					p.entries << ListEntry{ kind: .channel_notes, channel_id: cid }
				}
			}
			// Populate the active user, including their projects and screen.
			if uid := p.snapshot.current_user {
				if ui := user_index(&p.snapshot, uid) {
					values := [p.snapshot.users[ui].clone()]
					matches := matches_for_users(&p.host, &values, &query)!
					if matches.len > 0 {
						participant := Participant{ user: p.snapshot.users[ui].clone(), role: p.snapshot.room.local.role, projects: p.snapshot.room.local.projects.clone(), sharing_screen: p.snapshot.room.local.sharing_screen }
						add_participant(mut p.entries, &participant, false)
					}
				}
			}
			// Match first, then sort remote members before guests by username.
			mut candidates := []Candidate{}
			for i in 0 .. p.snapshot.room.remote.len {
				remote := &p.snapshot.room.remote[i]
				candidates << Candidate{ id: i, text: remote.user.username.clone() }
			}
			matches := p.host.match_strings(&candidates, &query)!
			mut sorted := []RemoteMatch{}
			for i in 0 .. matches.len {
				for j in 0 .. p.snapshot.room.remote.len {
					if j == matches[i].candidate_id {
						sorted << RemoteMatch{ value: matches[i].clone(), guest: p.snapshot.room.remote[j].role == .guest }
						break
					}
				}
			}
			sorted.sort_with_compare(fn (a &RemoteMatch, b &RemoteMatch) int {
				if a.guest != b.guest { return if a.guest { 1 } else { -1 } }
				return if a.value.text < b.value.text {
					-1
				} else if a.value.text > b.value.text {
					1
				} else {
					0
				}
			})
			for i in 0 .. sorted.len {
				for j in 0 .. p.snapshot.room.remote.len {
					if j == sorted[i].value.candidate_id {
						add_participant(mut p.entries, &p.snapshot.room.remote[j], false)
						break
					}
				}
			}
			pending_matches := matches_for_users(&p.host, &p.snapshot.room.pending, &query)!
			for m in pending_matches {
				if m.candidate_id < 0 || m.candidate_id >= p.snapshot.room.pending.len {
					return error('invalid pending participant match index')
				}
				p.entries << ListEntry{ kind: .call_participant, user: p.snapshot.room.pending[m.candidate_id].clone(), is_pending: true, role: .member }
			}
		}
	}
	// Favorites retain the store's user-defined ordering, even when fuzzy
	// scores have a different order. A favorite and its tree row are distinct.
	if p.snapshot.favorites.len > 0 {
		mut favorites := []int{}
		mut candidates := []Candidate{}
		for id in p.snapshot.favorites {
			if ci := channel_index(&p.snapshot, id) {
				candidates << Candidate{ id: favorites.len, text: p.snapshot.channels[ci].name.clone() }
				favorites << ci
			}
		}
		matches := p.host.match_strings(&candidates, &query)!
		if matches.len > 0 || query.len == 0 {
			p.entries << ListEntry{ kind: .header, section: .favorite_channels }
			for i in 0 .. favorites.len {
				if query.len > 0 && !has_match(&matches, i) { continue }
				p.entries << ListEntry{ kind: .channel, channel: p.snapshot.channels[favorites[i]].clone(), is_favorite: true, string_matches: owned_match(&matches, i) }
			}
		}
	}
	p.entries << ListEntry{ kind: .header, section: .channels }
	if p.snapshot.channels.len > 0 || p.editing.len > 0 {
		matches := matches_for_channels(&p.host, &p.snapshot.channels, &query)!
		mut included := map[u64]bool{}
		for m in matches {
			if m.candidate_id < 0 || m.candidate_id >= p.snapshot.channels.len {
				return error('invalid channel match index')
			}
			ch := &p.snapshot.channels[m.candidate_id]
			included[ch.id] = true
			for parent in ch.parent_path { included[parent] = true }
		}
		mut occupied := map[u64]bool{}
		if p.filter_occupied_channels {
			for i in 0 .. p.snapshot.channels.len {
				ch := &p.snapshot.channels[i]
				if ch.participants.len > 0 {
					occupied[ch.id] = true
					for parent in ch.parent_path { occupied[parent] = true }
				}
			}
		}
		mut channels := []int{}
		for i in 0 .. p.snapshot.channels.len {
			id := p.snapshot.channels[i].id
			if included[id] && (!p.filter_occupied_channels || occupied[id]) { channels << i }
		}
		if p.editing.len > 0 && p.editing[0].kind == .create && p.editing[0].location == none {
			p.entries << ListEntry{ kind: .channel_editor }
		}
		respect_collapse := query.len == 0 && !p.filter_occupied_channels
		mut collapse_depth := ?int(none)
		for filtered_index, ci in channels {
			ch := &p.snapshot.channels[ci]
			depth := ch.parent_path.len
			if respect_collapse {
				if collapsed := collapse_depth {
					if depth > collapsed { continue }
					collapse_depth = if is_channel_collapsed(&p, ch.id) {
						?int(depth)
					} else {
						?int(none)
					}
				} else if is_channel_collapsed(&p, ch.id) {
					collapse_depth = depth
				}
			}
			// The Rust code queries the original store with filtered_index+1;
			// preserve that exact lookup rather than substituting a filtered row.
			mut children := false
			if filtered_index + 1 < p.snapshot.channels.len {
				path := &p.snapshot.channels[filtered_index + 1].parent_path
				children = path.len > 0 && (*path)[path.len - 1] == ch.id
			}
			if p.editing.len > 0 && p.editing[0].location == ?u64(ch.id) {
				if p.editing[0].kind == .create {
					p.entries << ListEntry{ kind: .channel, channel: ch.clone(), depth: depth, string_matches: owned_match(&matches, ci) }
					p.entries << ListEntry{ kind: .channel_editor, depth: depth + 1 }
				} else {
					p.entries << ListEntry{ kind: .channel_editor, depth: depth }
				}
			} else {
				p.entries << ListEntry{ kind: .channel, channel: ch.clone(), depth: depth, has_children: children, string_matches: owned_match(&matches, ci) }
			}
		}
	}
	if p.snapshot.invitations.len > 0 {
		matches := matches_for_channels(&p.host, &p.snapshot.invitations, &query)!
		if matches.len > 0 {
			p.entries << ListEntry{ kind: .header, section: .channel_invites }
			if Section.channel_invites !in p.collapsed_sections {
				for m in matches {
					p.entries << ListEntry{ kind: .channel_invite, channel: p.snapshot.invitations[m.candidate_id].clone() }
				}
			}
		}
	}
	p.entries << ListEntry{ kind: .header, section: .contacts }
	mut requests := []ListEntry{}
	if p.snapshot.incoming.len > 0 {
		incoming := matches_for_users(&p.host, &p.snapshot.incoming, &query)!
		for m in incoming {
			requests << ListEntry{ kind: .incoming_request, user: p.snapshot.incoming[m.candidate_id].clone() }
		}
	}
	if p.snapshot.outgoing.len > 0 {
		outgoing := matches_for_users(&p.host, &p.snapshot.outgoing, &query)!
		for m in outgoing {
			requests << ListEntry{ kind: .outgoing_request, user: p.snapshot.outgoing[m.candidate_id].clone() }
		}
	}
	if requests.len > 0 {
		p.entries << ListEntry{ kind: .header, section: .contact_requests }
		if Section.contact_requests !in p.collapsed_sections {
			p.entries << requests.clone()
		}
	}
	if p.snapshot.contacts.len > 0 {
		mut candidates := []Candidate{}
		for i in 0 .. p.snapshot.contacts.len {
			candidates << Candidate{ id: i, text: p.snapshot.contacts[i].user.username.clone() }
		}
		matches := p.host.match_strings(&candidates, &query)!
		for section in [Section.online, .offline] {
			mut indices := []int{}
			for m in matches {
				if p.snapshot.contacts[m.candidate_id].online == (section == .online) {
					indices << m.candidate_id
				}
			}
			if indices.len == 0 { continue }
			p.entries << ListEntry{ kind: .header, section: section }
			if section !in p.collapsed_sections {
				for i in indices {
					p.entries << ListEntry{ kind: .contact, contact: p.snapshot.contacts[i].clone(), calling: p.snapshot.contacts[i].user.id in p.snapshot.pending_invites }
				}
			}
		}
	}
	if p.snapshot.incoming.len == 0 && p.snapshot.outgoing.len == 0 && p.snapshot.contacts.len == 0 {
		p.entries << ListEntry{ kind: .contact_placeholder }
	}
	if select_same_item {
		if previous.items.len > 0 {
			previous_index := p.selection
			p.selection = find_entry(&p.entries, &previous.items[0])
			if p.selection == none {
				if old_ix := previous_index {
					p.selection = if p.entries.len > 0 {
						?int(int_min(old_ix, p.entries.len - 1))
					} else {
						?int(none)
					}
				}
			}
		}
	} else if old_ix := p.selection {
		p.selection = if p.entries.len > 0 {
			?int(int_min(old_ix, p.entries.len - 1))
		} else {
			?int(none)
		}
	}
	if scroll_top {
		p.scroll.offset = Point{}
		emit(mut p, Effect{ kind: .set_scroll_offset })
	} else if height := row_height(&p, old.items.len) {
		old_y := -p.scroll.offset.y
		old_top := if old_y > 0 { int(old_y / height) } else { 0 }
		remainder := old_y - height * f32(old_top)
		if old_top >= 0 && old_top < old.items.len {
			mut new_y := old_y
			if next := find_entry(&p.entries, &old.items[old_top]) {
				new_y = height * f32(next) + remainder
			} else {
				mut found := false
				if old_top + 1 < old.items.len {
					if next := find_entry(&p.entries, &old.items[old_top + 1]) {
						new_y = height * f32(next)
						found = true
					}
				}
				if !found {
					before := int_max(old_top - 1, 0)
					if next := find_entry(&p.entries, &old.items[before]) {
						new_y = height * f32(next)
					}
				}
			}
			p.scroll.offset = Point{ x: p.scroll.offset.x, y: -new_y }
			emit(mut p, Effect{ kind: .set_scroll_offset, position: p.scroll.offset })
		}
	}
	notify(mut p)
}

fn int_min(a int, b int) int { return if a < b { a } else { b } }

fn int_max(a int, b int) int { return if a > b { a } else { b } }
