// SPDX-License-Identifier: GPL-3.0-or-later
module gitpanel

// Discarding only unstaged changes leaves the index alone, so such an operation
// says nothing about whether the file is staged.
pub fn last_op_keeps_staged_changes(ops &PendingOps) bool {
	return ops.ops.len > 0 && ops.ops.last().git_status == .reverted_unstaged
}

pub fn commit_history_from_response(entries []CommitHistoryEntry, is_loading bool, error_text ?string) CommitHistory {
	if entries.len > 0 { return CommitHistory{ kind: .loaded, entries: entries.clone() } }
	if text := error_text { return CommitHistory{ kind: .error, error: text.clone() } }
	if is_loading { return CommitHistory{ kind: .loading } }
	return CommitHistory{ kind: .loaded }
}

pub fn DiscardTarget.new(entry GitStatusEntry, scope DiscardScope) DiscardTarget {
	return DiscardTarget{ entry: entry.clone(), scope: scope }
}

pub fn (target &DiscardTarget) keeps_staged_changes() bool {
	return target.scope == .unstaged && target.entry.status.staging().has_staged()
}

// A newly added file keeps its staged version when only unstaged changes are
// discarded. Only files with nothing left to restore go to the trash.
pub fn (target &DiscardTarget) is_trashed() bool {
	return target.entry.status.is_created() && !target.keeps_staged_changes()
}

pub fn StageIntent.for_section(section Section) StageIntent {
	return match section {
		.staged { .unstage }
		.unstaged { .stage }
		else { .toggle }
	}
}

// The section decides direction; only the toggle case consults stage status.
pub fn (intent StageIntent) resolve_with(status StageStatus) bool {
	return match intent {
		.stage { true }
		.unstage { false }
		.toggle { status != .staged }
	}
}

pub fn (intent StageIntent) checkbox_state(state ToggleState) ToggleState {
	return match intent {
		.stage { .unselected }
		.unstage { .selected }
		.toggle { state }
	}
}

pub fn (intent StageIntent) label(status StageStatus) string {
	return if intent.resolve_with(status) { 'Stage' } else { 'Unstage' }
}

pub fn (header GitHeaderEntry) contains(entry &GitStatusEntry, repo &Repository) bool {
	is_conflict := repo.had_conflict_on_last_merge_head_change(entry.repo_path)
	return match header.header {
		.conflict { is_conflict }
		.tracked { !entry.status.is_created() }
		.new { entry.status.is_created() }
		// Bulk staging must not silently resolve or un-resolve conflicts.
		.staged { !is_conflict && GitPanel.stage_status_for_entry(entry, repo).has_staged() }
		.unstaged { !is_conflict && GitPanel.stage_status_for_entry(entry, repo).has_unstaged() }
		.branch { false }
	}
}

pub fn (header GitHeaderEntry) title() string {
	return match header.header {
		.conflict { 'Conflicts' }
		.tracked { 'Tracked' }
		.new { 'Untracked' }
		.staged { 'Staged' }
		.unstaged { 'Unstaged' }
		.branch { 'Branch Changes' }
	}
}

pub fn (entry &GitListEntry) status_entry() ?GitStatusEntry {
	if entry.kind in [.status, .tree_status] { return entry.entry.clone() }
	return none
}

pub fn (entry &GitListEntry) directory_entry() ?GitTreeDirEntry {
	if entry.kind == .directory { return entry.directory.clone() }
	return none
}

// Returns the tree indentation depth for this entry.
pub fn (entry &GitListEntry) depth() int {
	return match entry.kind {
		.directory { entry.directory.depth }
		.tree_status { entry.tree_depth }
		else { 0 }
	}
}

pub fn (entry &GitListEntry) is_selectable() bool {
	return entry.kind in [.status, .tree_status, .directory]
}

pub fn (entry &GitListEntry) repo_path() ?string {
	return match entry.kind {
		.status, .tree_status { entry.entry.repo_path.clone() }
		.directory { entry.directory.key.path.clone() }
		else { none }
	}
}

// Feeds rows in display order and tracks coverage by a marked directory.
pub fn (mut coverage MarkedDirectoryCoverage) observe(entry &GitListEntry, marked_directories map[string]bool) bool {
	match entry.kind {
		.header {
			coverage.covering_depth = none
			return false
		}
		.directory {
			if coverage.covers(entry.directory.depth) { return true }
			coverage.covering_depth = if entry.directory.key.id() in marked_directories {
				?int(entry.directory.depth)
			} else {
				none
			}
			return false
		}
		// Flat rows have no directory ancestors.
		.status, .empty_section { return false }
		.tree_status {}
	}
	if coverage.covers(entry.tree_depth) { return true }
	coverage.covering_depth = none
	return false
}

pub fn (coverage &MarkedDirectoryCoverage) covers(depth int) bool {
	if covering_depth := coverage.covering_depth { return depth > covering_depth }
	return false
}

pub fn GitPanelViewMode.from_settings(cx &PanelContext) GitPanelViewMode {
	return GitPanelViewMode{ is_tree: cx.settings.tree_view }
}

// Borrow the state from the view mode, preserving the Rust reference identity.
pub fn (mode &GitPanelViewMode) tree_state() ?&TreeViewState {
	if mode.is_tree { return &mode.state }
	return none
}

pub fn (mut mode GitPanelViewMode) tree_state_mut() ?&TreeViewState {
	if mode.is_tree { return &mode.state }
	return none
}

pub fn (entry &GitStatusEntry) display_name(path_style PathStyle) string {
	name := repo_path_filename(entry.repo_path)
	return if name.len > 0 { name } else { display_repo_path(entry.repo_path, path_style) }
}

pub fn (entry &GitStatusEntry) parent_dir(path_style PathStyle) ?string {
	parent := repo_path_parent(entry.repo_path) or { return none }
	return display_repo_path(parent, path_style)
}

pub fn repo_path_filename(path string) string {
	return path.all_after_last('/')
}

pub fn repo_path_parent(path string) ?string {
	if !path.contains('/') { return none }
	return path.all_before_last('/')
}

pub fn display_repo_path(path string, style PathStyle) string {
	return if style == .windows { path.replace('/', '\\') } else { path.clone() }
}

// Repository display names are disambiguated against every project repository.
pub fn repository_display_name(repository ?Repository, project &Project) string {
	repo := repository or { return '' }
	if name := project.display_names[repo.id] { return name.clone() }
	return repo.display_name.clone()
}

pub fn CommitHistoryEntry.from(commit InitialGraphCommitData) CommitHistoryEntry {
	return CommitHistoryEntry{ sha: commit.sha.clone(), tag_names: commit.tag_names.clone() }
}

// Inspect owning options through a read-only receiver. A direct if-let on an
// owning field of a mutable receiver is an ownership transfer in V.
fn (p &GitPanel) bulk_staging_snapshot() ?BulkStaging {
	if value := p.bulk_staging { return value.clone() }
	return none
}

fn (p &GitPanel) mark_range_gesture_snapshot() ?MarkRangeGesture {
	if value := p.mark_range_gesture { return value.clone() }
	return none
}

fn (p &GitPanel) commit_template_snapshot() ?GitCommitTemplate {
	if value := p.commit_template { return value.clone() }
	return none
}

fn (p &GitPanel) saved_commit_message_snapshot(path string) ?SerializedCommitMessage {
	if value := p.pending_commit_message_restores[path] { return value.clone() }
	return none
}
