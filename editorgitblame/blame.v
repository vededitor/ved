// SPDX-License-Identifier: GPL-3.0-or-later
module editorgitblame

import sync.arc

pub struct GitBlameBuffer {
pub:
	id           u64
	subscription arc.Arc[NativeEntity]
	details      map[string]ParsedCommitMessage
	tags         map[string][]string
pub mut:
	entries  []GitBlameEntry
	snapshot BufferSnapshot
}

/// Determines where the blame data comes from and whether it is kept up to date.
pub enum GitBlameKind {
	// Working copies regenerate from edits, saves and repository changes.
	live
	// Fixed-revision synthetic read-only buffers share an explicit repository.
	fixed
}

@[noinit]
pub struct GitBlame {
	project           arc.Arc[NativeEntity]
	multi_buffer      arc.Weak[NativeEntity]
	identity          arc.Arc[NativeEntity]
	kind              GitBlameKind
	static_repository ?arc.Arc[NativeEntity]
	highlighted       ?string
	subscriptions     []arc.Arc[NativeEntity]
mut:
	jobs   []GenerationTask
	timers []arc.Arc[NativeEntity]
pub mut:
	buffers               []GitBlameBuffer
	focused               bool
	changed_while_blurred bool
	user_triggered        bool
}

pub fn new_blame(multi_buffer arc.Arc[NativeEntity], project arc.Arc[NativeEntity], user_triggered bool, focused bool, mut host Host) GitBlame {
	identity := host.new_owner()
	multi_subscription := host.subscribe(.multibuffer, multi_buffer.get().id, identity.downgrade())
	project_subscription := host.subscribe(.project, project.get().id, identity.downgrade())
	git_store := host.git_store(project.get().id)
	git_subscription := host.subscribe(.git_store, git_store.get().id, identity.downgrade())
	mut blame := GitBlame{ project: project, multi_buffer: multi_buffer.downgrade(), identity: identity, kind: .live, focused: focused, user_triggered: user_triggered, subscriptions: [
		multi_subscription,
		project_subscription,
		git_subscription,
	] }
	blame.generate(mut host)
	return blame
}

pub fn new_static(multi_buffer arc.Arc[NativeEntity], project arc.Arc[NativeEntity], repository arc.Arc[NativeEntity], blames []StaticBufferBlame, highlighted_sha ?string, mut host Host) GitBlame {
	remote_url := RemoteUrl{ value: host.default_remote_url(repository.get().id) }
	registry := host.provider_registry()
	mut buffers := []GitBlameBuffer{}
	for index in 0 .. blames.len {
		item := &blames[index]
		snapshot := host.snapshot(item.buffer.get().id)
		subscription := host.subscribe_buffer(item.buffer.get().id)
		details := parse_commit_details(item.blame.messages.clone(), item.blame.tag_names.clone(), &remote_url, registry.clone(), mut host)
		entries := build_blame_entry_sum_tree(item.blame.entries.clone(), snapshot.max_row())
		record := GitBlameBuffer{ id: snapshot.remote_id, snapshot: snapshot, subscription: subscription, entries: entries, details: details.messages, tags: details.tags }
		replace_buffer(mut buffers, record)
	}
	return GitBlame{ project: project, multi_buffer: multi_buffer.downgrade(), identity: host.new_owner(), kind: .fixed, static_repository: repository, highlighted: highlighted_sha, buffers: buffers, focused: true, user_triggered: true }
}

fn replace_buffer(mut buffers []GitBlameBuffer, record GitBlameBuffer) {
	for index in 0 .. buffers.len {
		if buffers[index].id == record.id {
			buffers[index] = record
			return
		}
	}
	buffers << record
}

pub fn (blame &GitBlame) is_static() bool { return blame.kind == .fixed }

pub fn (blame &GitBlame) highlighted_sha() ?string {
	if blame.kind == .fixed {
		if sha := blame.highlighted { return sha.clone() }
	}
	return none
}

pub fn (blame &GitBlame) repository(id u64, mut host Host) ?arc.Arc[NativeEntity] {
	if blame.kind == .fixed {
		if repository := blame.static_repository { return repository.clone() }
		return none
	}
	return host.repository(blame.project.get().id, id)
}

pub fn (blame &GitBlame) has_generated_entries() bool { return blame.buffers.len > 0 }

fn (blame &GitBlame) buffer_index(id u64) ?int {
	for index in 0 .. blame.buffers.len { if blame.buffers[index].id == id { return index } }
	return none
}

pub fn (blame &GitBlame) details_for_entry(buffer u64, entry &BlameEntry) ?ParsedCommitMessage {
	index := blame.buffer_index(buffer) or { return none }
	if message := blame.buffers[index].details[entry.sha] { return message.clone() }
	return none
}

pub fn (blame &GitBlame) tag_names_for_entry(buffer u64, entry &BlameEntry) []string {
	index := blame.buffer_index(buffer) or { return []string{} }
	if names := blame.buffers[index].tags[entry.sha] { return names.clone() }
	return []string{}
}

// The iterator borrows both the mutable blame owner and the row slice. Each
// next call synchronizes only when the adjacent buffer id changes, as Rust does.
pub struct BlameRows['a] {
	rows &'a []RowInfo
mut:
	owner       &'a GitBlame
	index       int
	last_synced ?u64
}

pub struct RowResult {
pub:
	value ?BlameRow
}

pub fn (mut blame GitBlame) blame_for_rows['a](rows &'a []RowInfo) BlameRows['a] {
	return BlameRows['a]{ owner: blame, rows: rows }
}

pub fn (mut iterator BlameRows['a]) next['a](mut host Host) ?RowResult {
	if iterator.index >= iterator.rows.len { return none }
	info := (*iterator.rows)[iterator.index]
	iterator.index++
	id := info.buffer_id or { return RowResult{} }
	if iterator.last_synced != ?u64(id) {
		iterator.owner.sync(id, mut host)
		iterator.last_synced = id
	}
	row := info.buffer_row or { return RowResult{} }
	index := iterator.owner.buffer_index(id) or { return RowResult{} }
	entry := entry_at(&iterator.owner.buffers[index].entries, row) or { return RowResult{} }
	return RowResult{ value: BlameRow{ buffer_id: id, entry: entry } }
}

pub fn (mut blame GitBlame) max_author_length(mut host Host) int {
	blame.sync_all(mut host)
	mut maximum := 0
	for index in 0 .. blame.buffers.len {
		for entry_index in 0 .. blame.buffers[index].entries.len {
			length := blame.buffers[index].entries[entry_index].author_length()
			if length > maximum { maximum = length }
		}
	}
	return maximum
}

pub fn (mut blame GitBlame) blur() { blame.focused = false }

pub fn (mut blame GitBlame) focus(mut host Host) {
	if blame.focused { return }
	blame.focused = true
	if blame.changed_while_blurred {
		blame.changed_while_blurred = false
		blame.generate(mut host)
	}
}

pub fn (mut blame GitBlame) sync_all(mut host Host) {
	multi := blame.multi_buffer.upgrade() or { return }
	ids := host.all_buffer_ids(multi.get().id)
	for id in ids { blame.sync(id, mut host) }
}

pub fn (mut blame GitBlame) sync(buffer_id u64, mut host Host) {
	index := blame.buffer_index(buffer_id) or { return }
	multi := blame.multi_buffer.upgrade() or { return }
	buffer := host.buffer(multi.get().id, buffer_id) or { return }
	edits := host.consume_edits(blame.buffers[index].subscription.get().id)
	snapshot := host.snapshot(buffer.get().id)
	entries := sync_entries(&blame.buffers[index].entries, &blame.buffers[index].snapshot, &snapshot, &edits)
	blame.buffers[index].snapshot = snapshot
	blame.buffers[index].entries = entries
}

pub fn (mut blame GitBlame) on_multibuffer_event(event MultiBufferEvent, mut host Host) {
	if blame.is_static() { return }
	match event {
		.dirty_changed {
			if mut multi := blame.multi_buffer.upgrade() {
				defer { multi.drop() }
				if !host.multibuffer_dirty(multi.get().id) { blame.generate(mut host) }
			}
		}
		.ranges_updated, .buffers_edited { blame.regenerate_on_edit(mut host) }
		.other {}
	}
}

pub fn (mut blame GitBlame) on_project_entries_updated(ids &[]u64, mut host Host) {
	if blame.is_static() { return }
	multi := blame.multi_buffer.upgrade() or { return }
	id := host.singleton_entry_id(multi.get().id) or { return }
	for entry_id in ids {
		if id == *entry_id {
			message := 'Updated buffers. Regenerating blame data...'
			host.debug(&message)
			blame.generate(mut host)
			return
		}
	}
}

pub fn (mut blame GitBlame) on_git_store_event(event GitStoreEvent, mut host Host) {
	if blame.is_static() || event == .other { return }
	message := 'Status of git repositories updated. Regenerating blame data...'
	host.debug(&message)
	blame.generate(mut host)
}
