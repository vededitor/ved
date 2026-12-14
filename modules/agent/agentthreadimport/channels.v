// SPDX-License-Identifier: GPL-3.0-or-later
module agentthreadimport

pub const channel_threads_query = 'SELECT 1 FROM sidebar_threads LIMIT 1'

// The imported executor runs this owned task on its background pool, matching
// channels_with_threads' returned GPUI task. No UI state is retained strongly.
pub struct ChannelDiscovery implements Owned {
	enabled   bool
	current   ReleaseChannel
	directory string
}

pub fn channels_with_threads(mut host Host) ChannelDiscovery {
	current := host.current_channel() or { return ChannelDiscovery{} }
	return ChannelDiscovery{ enabled: true, current: current, directory: host.database_directory() }
}

fn channel_has_threads(directory &string, channel ReleaseChannel, mut host Host) bool {
	path := host.database_path(directory, channel)
	if !host.path_exists(&path) { return false }
	mut database := host.open_database(&path) or { return false }
	defer { database.drop() }
	return host.database_has_threads(&database, &channel_threads_query) or { false }
}

pub fn (task ChannelDiscovery) run(mut host Host) []string {
	mut result := []string{}
	if !task.enabled { return result }
	for channel in host.all_channels() {
		if channel != task.current && channel != .dev && channel_has_threads(&task.directory, channel, mut host) {
			result << host.channel_display_name(channel)
		}
	}
	return result
}

pub struct CrossChannelImport implements Owned {
	directory string
	current   ReleaseChannel
	existing  map[string]bool
	workspace WeakHandle @[required]
}

pub fn import_threads_from_other_channels(workspace WeakHandle, mut host Host) {
	directory := host.database_directory()
	import_threads_from_other_channels_in(directory, workspace, mut host)
}

pub fn import_threads_from_other_channels_in(directory string, workspace WeakHandle, mut host Host) {
	current := host.current_channel() or { panic('ReleaseChannel global is not initialized') }
	mut existing := map[string]bool{}
	for item in host.metadata_entries() { existing[item.thread_id] = true }
	host.detach_cross_channel(CrossChannelImport{ directory: directory, current: current, existing: existing, workspace: workspace })
}

pub fn (job CrossChannelImport) run(mut host Host) {
	mut imported := []ThreadMetadata{}
	for channel in host.all_channels() {
		if channel == job.current || channel == .dev { continue }
		threads := read_threads_from_channel(&job.directory, channel, mut host) or {
			host.log(.warning, 'Failed to read threads from ${host.channel_dev_name(channel)} channel database: ${err}')
			continue
		}
		for item in &threads { if item.thread_id !in job.existing { imported << item.clone() } }
	}
	count := u64(imported.len)
	host.save_all(imported)
	show_cross_channel_import_toast(&job.workspace, count, mut host)
}

pub fn read_threads_from_channel(directory &string, channel ReleaseChannel, mut host Host) ![]ThreadMetadata {
	path := host.database_path(directory, channel)
	if !host.path_exists(&path) { return []ThreadMetadata{} }
	mut database := host.open_database(&path)!
	defer { database.drop() }
	return host.list_thread_metadata(&database)!
}

pub fn show_cross_channel_import_toast(workspace_weak &WeakHandle, count u64, mut host Host) {
	toast := if count == 0 {
		Toast{ message: 'No new threads found to import.', icon: .info, color: .muted }
	} else {
		Toast{
			message: if count == 1 {
				'Imported 1 thread from other channels.'
			} else {
				'Imported ${count} threads from other channels.'
			}
			icon:    .check
			color:   .success
		}
	}
	mut workspace := workspace_weak.upgrade() or {
		host.log(.error, 'workspace was released')
		return
	}
	defer { workspace.drop() }
	host.show_toast(&workspace, toast) or { host.log(.error, err.msg()) }
}
