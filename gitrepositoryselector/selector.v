// SPDX-License-Identifier: GPL-3.0-or-later
// Source: crates/git_ui/src/repository_selector.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module gitrepositoryselector

import sync.arc

// A cloned GPUI Entity keeps the same native repository allocation alive.
// Native fields are read through Host so status/name changes remain observable.
pub struct RepositoryResource implements Drop {
pub:
	id u64
	release fn (u64) @[required]
}
@[markused]
pub fn (mut resource RepositoryResource) drop() { resource.release(resource.id) }
pub struct RepositoryHandle {
	owner arc.Arc[RepositoryResource]
}
pub fn repository_handle(id u64, release fn (u64)) RepositoryHandle {
	return RepositoryHandle{owner: arc.new(RepositoryResource{id: id, release: release})}
}
pub fn (handle &RepositoryHandle) clone() RepositoryHandle { return RepositoryHandle{owner: handle.owner.clone()} }
pub fn (handle &RepositoryHandle) id() u64 { return handle.owner.get().id }
pub fn (handle &RepositoryHandle) strong_count() int { return handle.owner.strong_count() }

pub struct Changes { pub: deleted int modified int }
pub struct StatusSummary { pub: count int conflict int worktree Changes index Changes }
pub struct RepositorySnapshot { pub: display_name string summary StatusSummary }

pub struct ModalFactory { pub: project_id u64 width_rems f32 = 34 }
pub fn (factory ModalFactory) build(mut host Host) RepositorySelector {
	return new_selector(factory.project_id, factory.width_rems, mut host)
}

// The missing workspace, GitStore, GPUI entity, picker and event services are
// represented by typed operations; source-file filtering and selection stay here.
pub interface Host {
mut:
	register_action(workspace_id u64, action &string)
	workspace_project(workspace_id u64) u64
	toggle_modal(workspace_id u64, factory ModalFactory)
	repositories(project_id u64) []RepositoryHandle
	display_names(project_id u64) map[u64]string
	active_repository(project_id u64) ?u64
	read_repository(repository &RepositoryHandle) RepositorySnapshot
	new_selector_id() u64
	picker_focus_handle(selector_id u64) u64
	notify()
	set_active(repository &RepositoryHandle)
	emit_dismiss(selector_id u64)
}

pub fn register(workspace_id u64, mut host Host) { action := 'git::SelectRepo'; host.register_action(workspace_id, &action) }
pub fn open(workspace_id u64, mut host Host) {
	project := host.workspace_project(workspace_id)
	host.toggle_modal(workspace_id, ModalFactory{project_id: project})
}

struct SelectorLifetime { id u64 }
pub struct RepositorySelector {
	lifetime arc.Arc[SelectorLifetime]
	focus u64
pub:
	width_rems f32
	show_scrollbar bool = true
pub mut:
	delegate RepositorySelectorDelegate
}
pub struct RepositorySelectorDelegate {
	selector arc.Weak[SelectorLifetime]
	entries []RepositoryHandle
	active_repository ?u64
mut:
	filtered []RepositoryHandle
	selected int
	names map[u64]string
}

pub fn new_selector(project_id u64, width f32, mut host Host) RepositorySelector {
	entries := host.repositories(project_id)
	names := host.display_names(project_id)
	sorted := sorted_repositories(&entries, &names, mut host)
	// The sorted list owns cloned entity handles. End the original host list's
	// ownership explicitly after its last borrow (including with -gc none).
	drop_owned(entries)
	active := host.active_repository(project_id)
	selected := active_position(&sorted, active)
	lifetime := arc.new(SelectorLifetime{id: host.new_selector_id()})
	focus := host.picker_focus_handle(lifetime.get().id)
	return RepositorySelector{lifetime: lifetime.clone(), focus: focus, width_rems: width,
		delegate: RepositorySelectorDelegate{selector: lifetime.downgrade(),
			entries: clone_repositories(&sorted), filtered: sorted, names: names,
			active_repository: active, selected: selected}}
}

fn clone_repositories(repositories &[]RepositoryHandle) []RepositoryHandle {
	mut result := []RepositoryHandle{cap: repositories.len}
	for index in 0 .. repositories.len { result << repositories[index].clone() }
	return result
}
fn active_position(repositories &[]RepositoryHandle, active ?u64) int {
	if id := active {
		for index in 0 .. repositories.len { if repositories[index].id() == id { return index } }
	}
	return 0
}

pub fn display_name_of(names &map[u64]string, repository &RepositoryHandle, mut host Host) string {
	if name := names[repository.id()] { return name.clone() }
	return host.read_repository(repository).display_name
}
struct NamedRepository {
	repository RepositoryHandle
	lower_name string
}
fn sorted_repositories(repositories &[]RepositoryHandle, names &map[u64]string, mut host Host) []RepositoryHandle {
	mut named := []NamedRepository{}
	mut order := []int{}
	for index in 0 .. repositories.len {
		repository := repositories[index].clone()
		display := display_name_of(names, &repository, mut host)
		named << NamedRepository{repository: repository, lower_name: unicode_lowercase(&display)}
		drop_owned(display)
		order << index
	}
	// Insertion sort is stable, as Rust's slice::sort_by is. Equal lowercased
	// names retain the GitStore iteration order.
	for i in 1 .. order.len {
		mut j := i
		for j > 0 && named[order[j - 1]].lower_name > named[order[j]].lower_name {
			order[j - 1], order[j] = order[j], order[j - 1]
			j--
		}
	}
	mut result := []RepositoryHandle{cap: named.len}
	for index in order { result << named[index].repository.clone() }
	drop_owned(order)
	return result
}

pub fn (selector &RepositorySelector) focus_handle() u64 { return selector.focus }
pub struct RenderedSelector { pub: key_context string picker_id u64 }
pub fn (selector &RepositorySelector) render() RenderedSelector {
	return RenderedSelector{key_context: 'GitRepositorySelector', picker_id: selector.lifetime.get().id}
}
pub fn name() string { return 'repository selector' }
pub fn (delegate &RepositorySelectorDelegate) match_count() int { return delegate.filtered.len }
pub fn (delegate &RepositorySelectorDelegate) selected_index() int { return delegate.selected }
pub fn (mut delegate RepositorySelectorDelegate) set_selected_index(index int, mut host Host) {
	maximum := if delegate.filtered.len > 0 { delegate.filtered.len - 1 } else { 0 }
	delegate.selected = if index < 0 { 0 } else if index > maximum { maximum } else { index }
	host.notify()
}
pub fn (delegate &RepositorySelectorDelegate) placeholder_text() string { return 'Select a repository...' }
pub fn (delegate &RepositorySelectorDelegate) editor_position() string { return 'end' }

pub struct MatchTask {
	selector arc.Weak[SelectorLifetime]
	all []RepositoryHandle
	names []NamedRepository
	query string
}
pub struct MatchResult {
	selector arc.Weak[SelectorLifetime]
	repositories []RepositoryHandle
}

// The task owns the query, repository clones and captured lowercase names.
// A GPUI executor may run compute off-thread, then apply the result on its UI
// thread. No borrowed caller data crosses that boundary.
pub fn (delegate &RepositorySelectorDelegate) update_matches(query string, mut host Host) MatchTask {
	mut names := []NamedRepository{}
	for index in 0 .. delegate.entries.len {
		display := display_name_of(&delegate.names, &delegate.entries[index], mut host)
		names << NamedRepository{repository: delegate.entries[index].clone(), lower_name: unicode_lowercase(&display)}
		drop_owned(display)
	}
	return MatchTask{selector: delegate.selector.clone(), all: clone_repositories(&delegate.entries), names: names, query: query}
}
pub fn (task MatchTask) compute() MatchResult {
	mut repositories := []RepositoryHandle{}
	if task.query.len == 0 { repositories = clone_repositories(&task.all) }
	else {
		query := unicode_lowercase(&task.query)
		for index in 0 .. task.names.len {
			if task.names[index].lower_name.contains(query) { repositories << task.names[index].repository.clone() }
		}
		drop_owned(query)
	}
	result := MatchResult{selector: task.selector.clone(), repositories: repositories}
	// Completion transfers only the result. Release the task's captured entity
	// handles and query before returning, including heap-promoted borrows.
	drop_owned(task)
	return result
}
pub fn (mut delegate RepositorySelectorDelegate) apply_matches(result MatchResult, mut host Host) bool {
	defer { drop_owned(result) }
	target := result.selector.upgrade() or { return false }
	defer { drop_owned(target) }
	owner := delegate.selector.upgrade() or { return false }
	defer { drop_owned(owner) }
	if target.get().id != owner.get().id { return false }
	sorted := sorted_repositories(&result.repositories, &delegate.names, mut host)
	selected := active_position(&sorted, delegate.active_repository)
	delegate.filtered = sorted
	delegate.set_selected_index(selected, mut host)
	return true
}

pub fn (mut delegate RepositorySelectorDelegate) confirm(_ bool, mut host Host) {
	if delegate.selected < 0 || delegate.selected >= delegate.filtered.len { return }
	host.set_active(&delegate.filtered[delegate.selected])
	delegate.dismissed(mut host)
}
pub fn (delegate &RepositorySelectorDelegate) dismissed(mut host Host) {
	owner := delegate.selector.upgrade() or { return }
	host.emit_dismiss(owner.get().id)
	drop_owned(owner)
}

pub enum StatusKind { tracked unmerged }
pub enum StatusCode { unmodified added modified deleted updated }
pub struct FileStatus {
pub:
	kind StatusKind
	index_status StatusCode
	worktree_status StatusCode
	first_head StatusCode
	second_head StatusCode
}
pub struct ListItem {
pub:
	id int
	inset bool = true
	spacing string = 'sparse'
	selected bool
	label string
	label_single_line bool = true
	label_truncated bool = true
	label_flex f32 = 1
	width_full bool = true
	min_width f32
	gap_rems f32 = 0.25
	active_check bool
	check_size string = 'small'
	check_color string = 'accent'
	end_slot_right_padding_rems f32 = 0.5
	status ?FileStatus
}
pub fn (delegate &RepositorySelectorDelegate) render_match(index int, selected bool, mut host Host) ?ListItem {
	if index < 0 || index >= delegate.filtered.len { return none }
	repo := &delegate.filtered[index]
	display := display_name_of(&delegate.names, repo, mut host)
	snapshot := host.read_repository(repo)
	summary := snapshot.summary
	active := if id := delegate.active_repository { id == repo.id() } else { false }
	mut status := ?FileStatus(none)
	if summary.count > 0 {
		status = if summary.conflict > 0 {
			FileStatus{kind: .unmerged, first_head: .updated, second_head: .updated}
		} else if summary.worktree.deleted > 0 || summary.index.deleted > 0 {
			FileStatus{kind: .tracked, index_status: .deleted, worktree_status: .unmodified}
		} else if summary.worktree.modified > 0 || summary.index.modified > 0 {
			FileStatus{kind: .tracked, index_status: .modified, worktree_status: .unmodified}
		} else {
			FileStatus{kind: .tracked, index_status: .added, worktree_status: .unmodified}
		}
	}
	drop_owned(snapshot)
	return ListItem{id: index, selected: selected, label: display, active_check: active, status: status}
}

pub struct MissingHost {}
fn unavailable() { panic('repository selector GPUI/GitStore host is not connected') }
pub fn (_ MissingHost) register_action(_ u64, _ &string) { unavailable() }
pub fn (_ MissingHost) workspace_project(_ u64) u64 { unavailable(); return 0 }
pub fn (_ MissingHost) toggle_modal(_ u64, _ ModalFactory) { unavailable() }
pub fn (_ MissingHost) repositories(_ u64) []RepositoryHandle { unavailable(); return []RepositoryHandle{} }
pub fn (_ MissingHost) display_names(_ u64) map[u64]string { unavailable(); return map[u64]string{} }
pub fn (_ MissingHost) active_repository(_ u64) ?u64 { unavailable(); return none }
pub fn (_ MissingHost) read_repository(_ &RepositoryHandle) RepositorySnapshot { unavailable(); return RepositorySnapshot{} }
pub fn (_ MissingHost) new_selector_id() u64 { unavailable(); return 0 }
pub fn (_ MissingHost) picker_focus_handle(_ u64) u64 { unavailable(); return 0 }
pub fn (_ MissingHost) notify() { unavailable() }
pub fn (_ MissingHost) set_active(_ &RepositoryHandle) { unavailable() }
pub fn (_ MissingHost) emit_dismiss(_ u64) { unavailable() }
