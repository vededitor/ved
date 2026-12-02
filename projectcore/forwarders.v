// SPDX-License-Identifier: GPL-3.0-or-later
// Direct project.rs forwarding functions retain their sibling-store boundary.
module projectcore

// project.rs adapted L2236:C095
// Transitions a local test project into the `Collab` client state so that
// end project.rs adapted L2236:C095
// project.rs adapted L2237:C096
// `is_via_collab()` returns `true`. Use only in tests.
// end project.rs adapted L2237:C096
pub fn (project &Project) dap_store() Native { return project.services[Service.dap.str()].clone() }

pub fn (project &Project) bookmark_store() Native {
	return project.services[Service.bookmark.str()].clone()
}

pub fn (project &Project) breakpoint_store() Native {
	return project.services[Service.breakpoint.str()].clone()
}

pub fn (project &Project) lsp_store() Native { return project.services[Service.lsp.str()].clone() }

pub fn (project &Project) worktree_store() Native {
	return project.services[Service.worktree.str()].clone()
}

pub fn (project &Project) context_server_store() Native {
	return project.services[Service.context_server.str()].clone()
}

pub fn (project &Project) languages() Native {
	return project.services[Service.language_registry.str()].clone()
}

pub fn (project &Project) client() Native { return project.services[Service.client.str()].clone() }

pub fn (project &Project) user_store() Native {
	return project.services[Service.user_store.str()].clone()
}

pub fn (project &Project) environment() Native {
	return project.services[Service.environment.str()].clone()
}

pub fn (project &Project) fs() Native { return project.services[Service.filesystem.str()].clone() }

pub fn (project &Project) task_store() Native {
	return project.services[Service.task.str()].clone()
}

pub fn (project &Project) snippets() Native {
	return project.services[Service.snippets.str()].clone()
}

pub fn (project &Project) buffer_store() Native {
	return project.services[Service.buffer.str()].clone()
}

pub fn (project &Project) git_store() Native { return project.services[Service.git.str()].clone() }

pub fn (project &Project) agent_server_store() Native {
	return project.services[Service.agent_server.str()].clone()
}

pub fn (project &Project) remote_client() ?Native {
	if Service.remote.str() in project.services {
		return project.services[Service.remote.str()].clone()
	}
	return none
}

pub fn (project &Project) node_runtime() ?Native {
	if Service.node.str() in project.services {
		return project.services[Service.node.str()].clone()
	}
	return none
}

pub fn (project &Project) toolchain_store() ?Native {
	if Service.toolchain.str() in project.services {
		return project.services[Service.toolchain.str()].clone()
	}
	return none
}

// project.rs adapted L2318:C097
// Returns a future that resolves when all visible worktrees have completed
// end project.rs adapted L2318:C097
// project.rs adapted L2319:C098
// their initial scan.
// end project.rs adapted L2319:C098
pub fn (project &Project) wait_for_initial_scan() ! {
	reply := project.call(.worktree, .wait_for_initial_scan, NativeRequest{})!

	_ = reply
}

pub fn (project &Project) opened_buffers() ![]Buffer {
	reply := project.call(.buffer, .buffers, NativeRequest{})!

	return reply.buffers.clone()
}

pub fn (project &Project) cli_environment() !map[string]string {
	reply := project.call(.environment, .get_cli_environment, NativeRequest{})!

	return reply.environment.clone()
}

pub fn (project &Project) peek_environment_error() !string {
	reply := project.call(.environment, .peek_environment_error, NativeRequest{})!

	return reply.text.clone()
}

pub fn (project &Project) pop_environment_error() ! {
	reply := project.call(.environment, .pop_environment_error, NativeRequest{})!

	_ = reply
}

pub fn (project &Project) disable_worktree_scanner() ! {
	reply := project.call(.worktree, .disable_scanner, NativeRequest{})!

	_ = reply
}

pub fn (project &Project) copy_entry(entry_id u64, path ProjectPath) !NativeReply {
	reply := project.call(.worktree, .copy_entry, NativeRequest{ id: entry_id, path: path })!

	return reply
}

pub fn (project &Project) save_buffer(buffer Buffer) ! {
	reply := project.call(.buffer, .save_buffer, NativeRequest{ buffer: buffer })!

	_ = reply
}

pub fn (project &Project) save_buffer_as(buffer &Buffer, path ProjectPath) ! {
	reply := project.call(.buffer, .save_buffer_as, NativeRequest{ buffer: buffer.clone(), path: path })!

	_ = reply
}

pub fn (project &Project) restart_language_servers_for_buffers(buffers []Buffer, only_restart_servers []string) ! {
	reply := project.call(.lsp, .restart_language_servers_for_buffers, NativeRequest{ buffers: buffers, texts: only_restart_servers })!

	_ = reply
}

pub fn (project &Project) stop_language_servers_for_buffers(buffers []Buffer, also_restart_servers []string) ! {
	reply := project.call(.lsp, .stop_language_servers_for_buffers, NativeRequest{ buffers: buffers, texts: also_restart_servers })!

	_ = reply
}

pub fn (project &Project) cancel_language_server_work_for_buffers(buffers []Buffer) ! {
	reply := project.call(.lsp, .cancel_language_server_work_for_buffers, NativeRequest{ buffers: buffers })!

	_ = reply
}

pub fn (project &Project) cancel_language_server_work(server_id u64, token Text) ! {
	reply := project.call(.lsp, .cancel_language_server_work, NativeRequest{ id: server_id, flag: token.present, text: token.value.clone() })!

	_ = reply
}

pub fn (project &Project) language_server_statuses() ![]LanguageServerStatus {
	reply := project.call(.lsp, .language_server_statuses, NativeRequest{})!

	return reply.language_servers.clone()
}

pub fn (project &Project) last_formatting_failure() !string {
	reply := project.call(.lsp, .last_formatting_failure, NativeRequest{})!

	return reply.text.clone()
}

pub fn (project &Project) reset_last_formatting_failure() ! {
	reply := project.call(.lsp, .reset_last_formatting_failure, NativeRequest{})!

	_ = reply
}

pub fn (project &Project) reload_buffers(buffers []Buffer, push_to_history bool) !Transaction {
	reply := project.call(.buffer, .reload_buffers, NativeRequest{ buffers: buffers, flag: push_to_history })!

	return reply.transaction.clone()
}

pub fn (project &Project) reload_images(images []Native) ! {
	reply := project.call(.image, .reload_images, NativeRequest{ handles: images })!

	_ = reply
}

pub fn (project &Project) format(buffers []Buffer, target string, push_to_history bool, trigger string) !Transaction {
	reply := project.call(.lsp, .format, NativeRequest{ buffers: buffers, text: target, flag: push_to_history, text2: trigger })!

	return reply.transaction.clone()
}

pub fn (project &Project) supports_range_formatting(buffer &Buffer) !bool {
	reply := project.call(.lsp, .supports_range_formatting, NativeRequest{ buffer: buffer.clone() })!

	return reply.flag
}

pub fn (project &Project) edit_prediction_definitions(buffer &Buffer, position Point, include_type_definitions bool) ![]Location {
	reply := project.call(.lsp, .edit_prediction_definitions, NativeRequest{ buffer: buffer.clone(), point: position, flag: include_type_definitions })!

	return reply.locations.clone()
}

pub fn (project &Project) symbols(query &string) ![]Symbol {
	reply := project.call(.lsp, .symbols, NativeRequest{ text: query.clone() })!

	return reply.symbols.clone()
}

pub fn (project &Project) hover(buffer &Buffer, position Point) ![]Hover {
	reply := project.call(.lsp, .hover, NativeRequest{ buffer: buffer.clone(), point: position })!

	return reply.hovers.clone()
}

pub fn (project &Project) linked_edits(buffer &Buffer, position int) ![]Span {
	reply := project.call(.lsp, .linked_edits, NativeRequest{ buffer: buffer.clone(), number: position })!

	return reply.ranges.clone()
}

pub fn (project &Project) completions(buffer &Buffer, position int, context string) ![]CompletionResponse {
	anchor := project.call(.buffer, .anchor_after, NativeRequest{ buffer: buffer.clone(), number: position })!
	reply := project.call(.lsp, .completions, NativeRequest{ buffer: buffer.clone(), id: anchor.id, payload: context })!

	return reply.completions.clone()
}

pub fn (project &Project) code_actions(buffer &Buffer, range Span, kinds OptionalStrings) !CodeActionsResponse {
	start := project.call(.buffer, .anchor_before, NativeRequest{ buffer: buffer.clone(), number: range.start })!
	end := project.call(.buffer, .anchor_before, NativeRequest{ buffer: buffer.clone(), number: range.end })!
	reply := project.call(.lsp, .code_actions, NativeRequest{ buffer: buffer.clone(), id: start.id, id2: end.id, texts: kinds.values.clone(), flag: kinds.present })!

	return CodeActionsResponse{ present: reply.present, values: reply.code_actions.clone() }
}

pub fn (project &Project) apply_code_action(buffer Buffer, action CodeAction, push_to_history bool) !Transaction {
	reply := project.call(.lsp, .apply_code_action, NativeRequest{ buffer: buffer, code_action: [action], flag: push_to_history })!

	return reply.transaction.clone()
}

pub fn (project &Project) apply_code_action_kind(buffers []Buffer, kind string, push_to_history bool) !Transaction {
	reply := project.call(.lsp, .apply_code_action_kind, NativeRequest{ buffers: buffers, text: kind, flag: push_to_history })!

	return reply.transaction.clone()
}

pub fn (project &Project) on_type_format(buffer Buffer, position Point, trigger string, push_to_history bool) !NativeReply {
	reply := project.call(.lsp, .on_type_format, NativeRequest{ buffer: buffer, point: position, text: trigger, flag: push_to_history })!

	return reply
}

// project.rs adapted L5025:C139
// Move a worktree to a new position in the worktree order.
// end project.rs adapted L5025:C139
// project.rs adapted L5026:C140
// Source paragraph separator.
// end project.rs adapted L5026:C140
// project.rs adapted L5027:C141
// The worktree will moved to the opposite side of the destination worktree.
// end project.rs adapted L5027:C141
// project.rs adapted L5028:C142
// Source paragraph separator.
// end project.rs adapted L5028:C142
// project.rs adapted L5029:C143
// # Example
// end project.rs adapted L5029:C143
// project.rs adapted L5030:C144
// Source paragraph separator.
// end project.rs adapted L5030:C144
// project.rs adapted L5031:C145
// Given the worktree order `[11, 22, 33]` and a call to move worktree `22` to `33`,
// end project.rs adapted L5031:C145
// project.rs adapted L5032:C146
// worktree_order will be updated to produce the indexes `[11, 33, 22]`.
// end project.rs adapted L5032:C146
// project.rs adapted L5033:C147
// Source paragraph separator.
// end project.rs adapted L5033:C147
// project.rs adapted L5034:C148
// Given the worktree order `[11, 22, 33]` and a call to move worktree `22` to `11`,
// end project.rs adapted L5034:C148
// project.rs adapted L5035:C149
// worktree_order will be updated to produce the indexes `[22, 11, 33]`.
// end project.rs adapted L5035:C149
// project.rs adapted L5036:C150
// Source paragraph separator.
// end project.rs adapted L5036:C150
// project.rs adapted L5037:C151
// # Errors
// end project.rs adapted L5037:C151
// project.rs adapted L5038:C152
// Source paragraph separator.
// end project.rs adapted L5038:C152
// project.rs adapted L5039:C153
// An error will be returned if the worktree or destination worktree are not found.
// end project.rs adapted L5039:C153
pub fn (project &Project) move_worktree(source u64, destination u64) ! {
	reply := project.call(.worktree, .move_worktree, NativeRequest{ id: source, id2: destination })!

	_ = reply
}

pub fn (project &Project) remove_worktree(id_to_remove u64) ! {
	reply := project.call(.worktree, .remove_worktree, NativeRequest{ id: id_to_remove })!

	_ = reply
}

pub fn (project &Project) add_worktree(worktree &Worktree) ! {
	reply := project.call(.worktree, .add, NativeRequest{ worktrees: [worktree.clone()] })!

	_ = reply
}

pub fn (project &Project) language_servers_running_disk_based_diagnostics() ![]u64 {
	reply := project.call(.lsp, .language_servers_running_disk_based_diagnostics, NativeRequest{})!

	return reply.ids.clone()
}

// project.rs adapted L1190:C079
// An LSP diagnostics associated with a certain language server.
// end project.rs adapted L1190:C079
// project.rs adapted L1196:C080
// The id of the language server that produced diagnostics.
// end project.rs adapted L1196:C080
// project.rs adapted L1198:C081
// URI of the resource,
// end project.rs adapted L1198:C081
// project.rs adapted L1200:C082
// The ID provided by the dynamic registration that produced diagnostics.
// end project.rs adapted L1200:C082
// project.rs adapted L1202:C083
// The diagnostics produced by this language server.
// end project.rs adapted L1202:C083
// project.rs adapted L1210:C084
// An ID the current pulled batch for this file.
// end project.rs adapted L1210:C084
pub fn (project &Project) diagnostic_summary(include_ignored bool) !DiagnosticSummary {
	reply := project.call(.lsp, .diagnostic_summary, NativeRequest{ flag: include_ignored })!

	return reply.diagnostic_summary
}

// project.rs adapted L5515:C169
// Returns a summary of the diagnostics for the provided project path only.
// end project.rs adapted L5515:C169
pub fn (project &Project) diagnostic_summary_for_path(path &ProjectPath) !DiagnosticSummary {
	reply := project.call(.lsp, .diagnostic_summary_for_path, NativeRequest{ path: path.clone() })!

	return reply.diagnostic_summary
}

pub fn (project &Project) diagnostic_summaries(include_ignored bool) ![]DiagnosticEntry {
	reply := project.call(.lsp, .diagnostic_summaries, NativeRequest{ flag: include_ignored })!

	return reply.diagnostics.clone()
}

pub fn (project &Project) blame_buffer(buffer &Buffer, version Text) !NativeReply {
	reply := project.call(.git, .blame_buffer, NativeRequest{ buffer: buffer.clone(), flag: version.present, text: version.value.clone() })!

	return reply
}

pub fn (project &Project) get_permalink_to_line(buffer &Buffer, selection Span) !string {
	reply := project.call(.git, .get_permalink_to_line, NativeRequest{ buffer: buffer.clone(), range: selection })!

	return reply.text.clone()
}

pub fn (project &Project) get_file_permalink(path &ProjectPath) !string {
	reply := project.call(.git, .get_file_permalink, NativeRequest{ path: path.clone() })!

	return reply.text.clone()
}

pub fn (project &Project) git_init(path string, fallback_branch_name string) ! {
	reply := project.call(.git, .git_init, NativeRequest{ text: path, text2: fallback_branch_name })!

	_ = reply
}

pub fn (project &Project) git_config(path string, args []string) !string {
	reply := project.call(.git, .git_config, NativeRequest{ text: path, texts: args })!

	return reply.text.clone()
}

pub fn (project &Project) active_repository() !NativeReply {
	reply := project.call(.git, .active_repository, NativeRequest{})!

	return reply
}

pub fn (project &Project) repositories() !NativeReply {
	reply := project.call(.git, .repositories, NativeRequest{})!

	return reply
}

pub fn (project &Project) status_for_buffer_id(buffer_id u64) !NativeReply {
	reply := project.call(.git, .status_for_buffer_id, NativeRequest{ id: buffer_id })!

	return reply
}

pub fn (project &Project) project_path_git_status(path &ProjectPath) !NativeReply {
	reply := project.call(.git, .project_path_git_status, NativeRequest{ path: path.clone() })!

	return reply
}

pub fn (project &Project) worktree_metadata_protos() ![]Worktree {
	reply := project.call(.worktree, .worktree_metadata_protos, NativeRequest{})!

	return reply.worktrees.clone()
}

pub fn (project &Project) git_worktree_paths() !WorktreePaths {
	reply := project.call(.worktree, .git_paths, NativeRequest{})!

	return reply.worktree_paths.clone()
}
