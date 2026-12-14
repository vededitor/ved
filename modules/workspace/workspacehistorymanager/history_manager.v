// Port of crates/workspace/src/history_manager.rs (rank 1332).
module workspacehistorymanager

pub struct HistoryManagerEntry {
pub:
	id i64
	path []string
}

pub struct RecentWorkspace {
pub:
	id i64
	local bool
	ordered_paths []string
}

// V UI application's global state, native jump-list and workspace DB adapter.
// Native work runs through this host rather than Rust GPUI.
pub interface HistoryHost {
mut:
	recent_project_workspaces() ![]RecentWorkspace
	compact_path(path &string) string
	update_jump_list(action_label &string, entries &[][]string) ![][]string
	delete_workspace_by_id(id i64) !
	log_error(message string)
}

pub struct HistoryManager {
mut:
	// The history of workspaces that have been opened in the past, in reverse order.
	// The most recent workspace is at the end of the array.
	history []HistoryManagerEntry
}

// The application owns one instance. Its V UI callbacks borrow this state.
pub struct AppHistory {
pub mut:
	manager HistoryManager
}

pub fn new() HistoryManager {
	return HistoryManager{}
}

pub fn new_entry(id i64, paths &[]string, mut host HistoryHost) HistoryManagerEntry {
	mut compact := []string{cap: paths.len}
	for i in 0 .. paths.len { compact << host.compact_path(&paths[i]) }
	return HistoryManagerEntry{id: id, path: compact}
}

pub fn init(mut app AppHistory, mut host HistoryHost) {
	app.manager = new()
	app.manager.load(mut host)
}

pub fn (mut manager HistoryManager) load(mut host HistoryHost) {
	recent := host.recent_project_workspaces() or { []RecentWorkspace{} }
	mut result := []HistoryManagerEntry{}
	for i := recent.len - 1; i >= 0; i-- {
		if recent[i].local {
			result << new_entry(recent[i].id, &recent[i].ordered_paths, mut host)
		}
	}
	manager.history = result
	manager.update_jump_list(mut host)
}

pub fn (manager &HistoryManager) entries() []HistoryManagerEntry {
	mut entries := []HistoryManagerEntry{cap: manager.history.len}
	for i in 0 .. manager.history.len {
		entries << HistoryManagerEntry{id: manager.history[i].id, path: manager.history[i].path.clone()}
	}
	return entries
}

pub fn (mut manager HistoryManager) update_history(id i64, entry HistoryManagerEntry, mut host HistoryHost) {
	for i in 0 .. manager.history.len {
		if manager.history[i].id == id {
			manager.history.delete(i)
			break
		}
	}
	manager.history << entry
	manager.update_jump_list(mut host)
}

pub fn (mut manager HistoryManager) delete_history(id i64, mut host HistoryHost) {
	for i in 0 .. manager.history.len {
		if manager.history[i].id == id {
			manager.history.delete(i)
			manager.update_jump_list(mut host)
			return
		}
	}
}

fn contains_path(paths &[][]string, candidate &[]string) bool {
	for i in 0 .. paths.len {
		if paths[i] == *candidate { return true }
	}
	return false
}

fn (mut manager HistoryManager) update_jump_list(mut host HistoryHost) {
	mut entries := [][]string{cap: manager.history.len}
	for i := manager.history.len - 1; i >= 0; i-- {
		entries << manager.history[i].path.clone()
	}
	removed := host.update_jump_list('New Window', &entries) or {
		host.log_error(err.msg())
		return
	}
	if removed.len == 0 { return }
	mut deleted := []i64{}
	for i := manager.history.len - 1; i >= 0; i-- {
		if contains_path(&removed, &manager.history[i].path) {
			deleted << manager.history[i].id
			manager.history.delete(i)
		}
	}
	for id in deleted {
		host.delete_workspace_by_id(id) or { host.log_error(err.msg()) }
	}
}
