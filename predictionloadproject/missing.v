// SPDX-License-Identifier: GPL-3.0-or-later
module predictionloadproject

import sync.arc
pub struct MissingHost {}
pub fn (mut host MissingHost) start_load_project() !arc.Arc[Resource] { return error('predictionloadproject: ui2/native start_load_project adapter is not connected') }
pub fn (mut host MissingHost) set_substatus(_ &Resource, _ &string) ! { return error('predictionloadproject: ui2/native set_substatus adapter is not connected') }
pub fn (mut host MissingHost) clear_substatus(_ &Resource) ! { return error('predictionloadproject: ui2/native clear_substatus adapter is not connected') }
pub fn (mut host MissingHost) set_language_info(_ &Resource, _ &string) ! { return error('predictionloadproject: ui2/native set_language_info adapter is not connected') }
pub fn (mut host MissingHost) try_store() ?arc.Arc[Resource] { panic('predictionloadproject: ui2/native try_store adapter is not connected') }
pub fn (mut host MissingHost) repo_name(_ &Example) !RepoName { return error('predictionloadproject: ui2/native repo_name adapter is not connected') }
pub fn (mut host MissingHost) repo_path_for_url(_ &string) !string { return error('predictionloadproject: ui2/native repo_path_for_url adapter is not connected') }
pub fn (mut host MissingHost) lock_repo(_ &string) !RepoLock { return error('predictionloadproject: ui2/native lock_repo adapter is not connected') }
pub fn (mut host MissingHost) remove_file(_ &string) ! { return error('predictionloadproject: ui2/native remove_file adapter is not connected') }
pub fn (mut host MissingHost) remove_dir_all(_ &string) ! { return error('predictionloadproject: ui2/native remove_dir_all adapter is not connected') }
pub fn (mut host MissingHost) create_dir_all(_ &string) ! { return error('predictionloadproject: ui2/native create_dir_all adapter is not connected') }
pub fn (mut host MissingHost) is_dir(_ &string) bool { panic('predictionloadproject: ui2/native is_dir adapter is not connected') }
pub fn (mut host MissingHost) run_git(_ &string, _ &[]string) !string { return error('predictionloadproject: ui2/native run_git adapter is not connected') }
pub fn (mut host MissingHost) fetch_if_needed(_ &string, _ &string) !string { return error('predictionloadproject: ui2/native fetch_if_needed adapter is not connected') }
pub fn (mut host MissingHost) strip_diff_path_prefix(_ &string, _ &string) !string { return error('predictionloadproject: ui2/native strip_diff_path_prefix adapter is not connected') }
pub fn (mut host MissingHost) spawn_git_apply(_ &string) !arc.Arc[Resource] { return error('predictionloadproject: ui2/native spawn_git_apply adapter is not connected') }
pub fn (mut host MissingHost) take_stdin(_ &Resource) ?arc.Arc[Resource] { panic('predictionloadproject: ui2/native take_stdin adapter is not connected') }
pub fn (mut host MissingHost) write_all(_ &Resource, _ &string) ! { return error('predictionloadproject: ui2/native write_all adapter is not connected') }
pub fn (mut host MissingHost) close_stdin(_ &Resource) ! { return error('predictionloadproject: ui2/native close_stdin adapter is not connected') }
pub fn (mut host MissingHost) process_output(_ &Resource) !ProcessOutput { return error('predictionloadproject: ui2/native process_output adapter is not connected') }
pub fn (mut host MissingHost) new_local_project(_ &Resource, _ LocalProjectFlags) !arc.Arc[Resource] { return error('predictionloadproject: ui2/native new_local_project adapter is not connected') }
pub fn (mut host MissingHost) disable_worktree_scanner(_ &Resource) ! { return error('predictionloadproject: ui2/native disable_worktree_scanner adapter is not connected') }
pub fn (mut host MissingHost) create_worktree(_ &Resource, _ &string, _ bool) ! { return error('predictionloadproject: ui2/native create_worktree adapter is not connected') }
pub fn (mut host MissingHost) subscribe_buffer_added(_ &Resource, subscription BufferAddedSubscription) !arc.Arc[Resource] { return missing_subscription(subscription)! }
pub fn (mut host MissingHost) detach_subscription(_ &Resource) ! { return error('predictionloadproject: ui2/native detach_subscription adapter is not connected') }
pub fn (mut host MissingHost) register_buffer(_ &Resource, _ &Resource, _ &Resource) ! { return error('predictionloadproject: ui2/native register_buffer adapter is not connected') }
pub fn (mut host MissingHost) apply_diff(_ &string, _ &Resource) !OpenedBuffers { return error('predictionloadproject: ui2/native apply_diff adapter is not connected') }
pub fn (mut host MissingHost) buffer_file_path(_ &Resource) ?ProjectPath { panic('predictionloadproject: ui2/native buffer_file_path adapter is not connected') }
pub fn (mut host MissingHost) set_recent_paths(_ &Resource, _ &Resource, _ &[]ProjectPath) ! { return error('predictionloadproject: ui2/native set_recent_paths adapter is not connected') }
pub fn (mut host MissingHost) load_language_for_file_path(_ &Resource, _ &string) ! { return error('predictionloadproject: ui2/native load_language_for_file_path adapter is not connected') }
pub fn (mut host MissingHost) first_worktree(_ &Resource) ?arc.Arc[Resource] { panic('predictionloadproject: ui2/native first_worktree adapter is not connected') }
pub fn (mut host MissingHost) refresh_worktree_entries(_ &Resource, _ &string) ! { return error('predictionloadproject: ui2/native refresh_worktree_entries adapter is not connected') }
pub fn (mut host MissingHost) find_project_path(_ &Resource, _ &string) ?ProjectPath { panic('predictionloadproject: ui2/native find_project_path adapter is not connected') }
pub fn (mut host MissingHost) open_buffer(_ &Resource, _ &ProjectPath) !arc.Arc[Resource] { return error('predictionloadproject: ui2/native open_buffer adapter is not connected') }
pub fn (mut host MissingHost) cursor_excerpt(_ &Spec) !CursorExcerpt { return error('predictionloadproject: ui2/native cursor_excerpt adapter is not connected') }
pub fn (mut host MissingHost) buffer_text(_ &Resource) !string { return error('predictionloadproject: ui2/native buffer_text adapter is not connected') }
pub fn (mut host MissingHost) anchor_after(_ &Resource, _ int) !Anchor { return error('predictionloadproject: ui2/native anchor_after adapter is not connected') }
pub fn (mut host MissingHost) parsing_idle(_ &Resource) ! { return error('predictionloadproject: ui2/native parsing_idle adapter is not connected') }
pub fn (mut host MissingHost) edit_history(_ &Resource, _ &Resource) ![]arc.Arc[Resource] { return error('predictionloadproject: ui2/native edit_history adapter is not connected') }
pub fn (mut host MissingHost) snapshot(_ &Resource) !Snapshot { return error('predictionloadproject: ui2/native snapshot adapter is not connected') }
pub fn (mut host MissingHost) cursor_offset(_ &Snapshot, _ Anchor) !int { return error('predictionloadproject: ui2/native cursor_offset adapter is not connected') }
pub fn (mut host MissingHost) compute_cursor_excerpt(_ &Snapshot, _ int) !Excerpt { return error('predictionloadproject: ui2/native compute_cursor_excerpt adapter is not connected') }
pub fn (mut host MissingHost) compute_syntax_ranges(_ &Snapshot, _ int, _ ByteRange) !SyntaxRanges { return error('predictionloadproject: ui2/native compute_syntax_ranges adapter is not connected') }
pub fn (mut host MissingHost) compute_legacy_excerpt_ranges(_ &string, _ int, _ &SyntaxRanges) ![]ByteRange { return error('predictionloadproject: ui2/native compute_legacy_excerpt_ranges adapter is not connected') }
fn missing_subscription(subscription BufferAddedSubscription) !arc.Arc[Resource] { _ = &subscription; return error('predictionloadproject: ui2 subscription adapter is not connected') }

pub fn (mut host MissingHost) path_without_first_component(_ &string) !string { return error('predictionloadproject: native path-components adapter is not connected') }
