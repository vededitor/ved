// SPDX-License-Identifier: GPL-3.0-or-later
module agentthreadimport

// Required imported GPUI, ACP, project, release-channel and database primitives.
// Native futures own their operations; poll installs a wake before pending.
// The scheduler owns each concrete V job until completion or cancellation.
pub interface Host {
mut:
	onboarding_dismissed(key &string) bool
	set_onboarding_dismissed(key &string, value bool)
	current_channel() ?ReleaseChannel
	all_channels() []ReleaseChannel
	channel_display_name(channel ReleaseChannel) string
	channel_dev_name(channel ReleaseChannel) string
	database_directory() string
	database_path(directory &string, channel ReleaseChannel) string
	path_exists(path &string) bool
	open_database(path &string) !Handle
	database_has_threads(database &Handle, query &string) !bool
	list_thread_metadata(database &Handle) ![]ThreadMetadata
	external_agents(server_store &Handle) []string
	server_display_name(server_store &Handle, agent_id &string) ?string
	server_icon(server_store &Handle, agent_id &string) ?string
	registry_agent(registry_store &Handle, agent_id &string) ?RegistryAgent
	lowercase(value &string) string
	new_focus_handle() Handle
	workspace_infos(multi_workspace &Handle) []WorkspaceInfo
	remote_connection_options(store &Handle) []Handle
	agent_server(agent_id &string) Handle
	request_connection(store &Handle, agent_id &string, server Handle) ConnectionFuture
	session_list(connection &Handle) []Handle
	list_sessions(list &Handle, request SessionListRequest) SessionPageFuture
	metadata_entries() []ThreadMetadata
	new_thread_id() string
	now_utc() Timestamp
	worktree_paths(folder_paths &FolderPaths) WorktreePaths
	save_all(threads []ThreadMetadata)
	defer_fetch(job DeferredFetch)
	detach_agent_fetch(job AgentFetchDelivery)
	detach_cross_channel(job CrossChannelImport)
	notify()
	emit_dismiss()
	focus(handle &Handle)
	secondary_confirm_binding() []Handle
	show_toast(workspace &Handle, toast Toast) !
	log(level LogLevel, message string)
}
