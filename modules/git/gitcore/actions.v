// SPDX-License-Identifier: GPL-3.0-or-later
module gitcore

pub const dot_git = '.git'
pub const gitignore = '.gitignore'
pub const fsmonitor_daemon = 'fsmonitor--daemon'
pub const lfs_dir = 'lfs'
pub const objects_dir = 'objects'
pub const refs_dir = 'refs'
pub const reftable_dir = 'reftable'
pub const hooks_dir = 'hooks'
pub const logs_dir = 'logs'
pub const logs_ref_stash = 'logs/refs/stash'
pub const rebase_merge_dir = 'rebase-merge'
pub const rebase_apply_dir = 'rebase-apply'
pub const sequencer_dir = 'sequencer'
pub const commit_message = 'COMMIT_EDITMSG'
pub const fetch_head = 'FETCH_HEAD'
pub const orig_head = 'ORIG_HEAD'
pub const bisect_log = 'BISECT_LOG'
pub const gc_pid = 'gc.pid'
pub const info_dir = 'info'
pub const repo_exclude = 'info/exclude'

// UI2 action identifiers retain every source action and deprecated alias.
pub enum Action {
	toggle_staged
	stage_range
	stage_and_next
	unstage_and_next
	restore
	restore_and_next
	blame
	file_history
	open_file_permalink
	copy_file_permalink
	view_file
	stage_file
	unstage_file
	stage_section
	unstage_section
	stage_all
	unstage_all
	stash_all
	stash_tracked
	stash_staged
	stash_pop
	stash_apply
	restore_tracked_files
	trash_untracked_files
	uncommit
	push
	push_to
	force_push
	pull
	pull_rebase
	fetch
	fetch_from
	commit
	skip_hooks
	amend
	signoff
	cancel
	expand_commit_editor
	toggle_fill_commit_editor
	toggle_commit_editor
	generate_commit_message
	init
	open_modified_files
	open_file_diff
	clone
	view_commit
	add_to_gitignore
	add_to_git_info_exclude
	copy_branch_name
	create_tag_at_head
}
pub fn (action Action) name() string {
	return match action {
		.toggle_staged { 'git::ToggleStaged' }
		.stage_range { 'git::StageRange' }
		.stage_and_next { 'git::StageAndNext' }
		.unstage_and_next { 'git::UnstageAndNext' }
		.restore { 'git::Restore' }
		.restore_and_next { 'git::RestoreAndNext' }
		.blame { 'git::Blame' }
		.file_history { 'git::FileHistory' }
		.open_file_permalink { 'git::OpenFilePermalink' }
		.copy_file_permalink { 'git::CopyFilePermalink' }
		.view_file { 'git::ViewFile' }
		.stage_file { 'git::StageFile' }
		.unstage_file { 'git::UnstageFile' }
		.stage_section { 'git::StageSection' }
		.unstage_section { 'git::UnstageSection' }
		.stage_all { 'git::StageAll' }
		.unstage_all { 'git::UnstageAll' }
		.stash_all { 'git::StashAll' }
		.stash_tracked { 'git::StashTracked' }
		.stash_staged { 'git::StashStaged' }
		.stash_pop { 'git::StashPop' }
		.stash_apply { 'git::StashApply' }
		.restore_tracked_files { 'git::RestoreTrackedFiles' }
		.trash_untracked_files { 'git::TrashUntrackedFiles' }
		.uncommit { 'git::Uncommit' }
		.push { 'git::Push' }
		.push_to { 'git::PushTo' }
		.force_push { 'git::ForcePush' }
		.pull { 'git::Pull' }
		.pull_rebase { 'git::PullRebase' }
		.fetch { 'git::Fetch' }
		.fetch_from { 'git::FetchFrom' }
		.commit { 'git::Commit' }
		.skip_hooks { 'git::SkipHooks' }
		.amend { 'git::Amend' }
		.signoff { 'git::Signoff' }
		.cancel { 'git::Cancel' }
		.expand_commit_editor { 'git::ExpandCommitEditor' }
		.toggle_fill_commit_editor { 'git::ToggleFillCommitEditor' }
		.toggle_commit_editor { 'git::ToggleCommitEditor' }
		.generate_commit_message { 'git::GenerateCommitMessage' }
		.init { 'git::Init' }
		.open_modified_files { 'git::OpenModifiedFiles' }
		.open_file_diff { 'git::OpenFileDiff' }
		.clone { 'git::Clone' }
		.view_commit { 'git::ViewCommit' }
		.add_to_gitignore { 'git::AddToGitignore' }
		.add_to_git_info_exclude { 'git::AddToGitInfoExclude' }
		.copy_branch_name { 'git::CopyBranchName' }
		.create_tag_at_head { 'git::CreateTagAtHead' }
	}
}
pub fn (action Action) deprecated_aliases() []string {
	return match action {
		.restore { ['editor::RevertSelectedHunks'] }
		.blame { ['editor::ToggleGitBlame'] }
		else { []string{} }
	}
}
pub struct RenameBranch {
pub:
	branch ?string
}
pub struct RestoreFile {
pub:
	skip_prompt bool
}
pub fn restore_file_aliases() []string { return ['editor::RevertFile'] }

// A UI2 host binds these metadata-only actions to the translated handlers.
pub interface Ui2Actions {
mut:
	register(action Action, name &string, aliases &[]string)
}
pub fn register_actions(mut host Ui2Actions) {
	for action in all_actions() {
		name := action.name()
		aliases := action.deprecated_aliases()
		host.register(action, &name, &aliases)
	}
}
pub fn all_actions() []Action {
	return [Action.toggle_staged, Action.stage_range, Action.stage_and_next, Action.unstage_and_next, Action.restore, Action.restore_and_next, Action.blame, Action.file_history, Action.open_file_permalink, Action.copy_file_permalink, Action.view_file, Action.stage_file, Action.unstage_file, Action.stage_section, Action.unstage_section, Action.stage_all, Action.unstage_all, Action.stash_all, Action.stash_tracked, Action.stash_staged, Action.stash_pop, Action.stash_apply, Action.restore_tracked_files, Action.trash_untracked_files, Action.uncommit, Action.push, Action.push_to, Action.force_push, Action.pull, Action.pull_rebase, Action.fetch, Action.fetch_from, Action.commit, Action.skip_hooks, Action.amend, Action.signoff, Action.cancel, Action.expand_commit_editor, Action.toggle_fill_commit_editor, Action.toggle_commit_editor, Action.generate_commit_message, Action.init, Action.open_modified_files, Action.open_file_diff, Action.clone, Action.view_commit, Action.add_to_gitignore, Action.add_to_git_info_exclude, Action.copy_branch_name, Action.create_tag_at_head]
}
