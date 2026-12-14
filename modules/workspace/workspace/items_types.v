// SPDX-License-Identifier: GPL-3.0-or-later
module workspace

// Typed snapshots of the unported item, pane, dock, project, and filesystem
// modules. Workspace owns these values; entity identity is carried by IDs.
pub enum DockPosition {
	left
	bottom
	right
}

pub enum SplitDirection {
	left
	right
	up
	down
}

pub enum PaneAxis {
	horizontal
	vertical
}

pub enum NavigationMode {
	normal
	going_back
	going_forward
	reopening_closed_item
}

pub enum TagNavigationMode {
	previous
	next
}

pub enum PathChangeKind {
	added
	updated
	removed
}

pub enum SaveIntent {
	save
	save_all
	save_as
	close
	skip
	format_and_save
	save_without_format
}

pub enum CloseIntent {
	close_window
	replace_window
	quit
}

pub struct ProjectPath implements IClone {
pub mut:
	worktree_id u64
	path        string
}

pub fn (path &ProjectPath) key() string { return '${path.worktree_id}:${path.path}' }

pub struct Item implements IClone {
pub mut:
	id                               u64
	kind                             string
	wrapped_kind                     string
	wrapped_id                       u64
	focus_id                         u64
	project_path                     ?ProjectPath
	single_file_path                 ?ProjectPath
	entry_ids                        []u64
	singleton                        bool = true
	dirty                            bool
	conflict                         bool
	can_save                         bool = true
	can_split                        bool = true
	serializable                     bool
	hot_exit_serialization_available bool = true
	deleted                          bool
	pinned                           bool
	preview                          bool
	title                            string
	navigation_data                  string
	scroll_position                  f64
	followable                       bool
	view_id                          ?ViewId
	leader_id                        ?CollaboratorId
	remote_view_id                   ?ViewId
	follow_project_scoped            bool
	selection_state                  string
	agent_compatible                 bool
	autosave                         string
	editable                         bool = true
	dedup_existing_id                ?u64
	dedup_replace                    bool
	model_ids                        []u64
	state_proto_available            bool = true
}

pub struct ActivationEntry implements IClone {
pub mut:
	entity_id u64
	timestamp u64
}

pub struct NavigationEntry implements IClone {
pub mut:
	item_id      u64
	project_path ?ProjectPath
	abs_path     ?string
	timestamp    u64
	data         ?string
	is_preview   bool
	tag          string
}

pub struct NavigationPath implements IClone {
pub mut:
	project_path ProjectPath
	abs_path     ?string
	timestamp    u64
}

pub struct Pane implements IClone {
pub mut:
	id                   u64
	focus_id             u64
	items                []Item
	active_item_id       u64
	activation_history   []ActivationEntry
	navigation_history   []NavigationEntry
	forward_history      []NavigationEntry
	closed_history       []NavigationEntry
	zoomed               bool
	pinned_count         int
	can_split            bool = true
	toolbar_id           u64
	bounds               Bounds
	history_mode         NavigationMode
	alternate_item_ids   []u64
	display_welcome_page bool
}

pub fn (pane &Pane) active_item() ?Item {
	for item in pane.items { if item.id == pane.active_item_id { return item.clone() } }
	return none
}

pub fn (pane &Pane) item_index(item_id u64) ?int {
	for index, item in pane.items { if item.id == item_id { return index } }
	return none
}

pub fn (pane &Pane) contains_focus(focus_id u64) bool {
	if pane.focus_id == focus_id { return true }
	for item in pane.items { if item.focus_id == focus_id { return true } }
	return false
}

pub fn (pane &Pane) has_focus(window &Window) bool {
	if window.contains_focus(pane.focus_id) { return true }
	for item in pane.items { if window.contains_focus(item.focus_id) { return true } }
	return false
}

pub struct PanelSizeState implements IClone {
pub mut:
	size ?f64
	flex ?f64
}

pub struct Panel implements IClone {
pub mut:
	id                  u64
	name                string
	key                 string
	kind                string
	position            DockPosition
	focus_id            u64
	activation_focus_id u64
	pane_id             u64
	enabled             bool = true
	zoomed              bool
	flexible            bool
	default_size        f64 = 240
	size_state          PanelSizeState
	min_size            ?f64
	remote_id           ?u64
}

pub struct Dock implements IClone {
pub mut:
	id                u64
	position          DockPosition
	open              bool
	panels            []Panel
	active_panel_id   u64
	focus_id          u64
	size              ?f64
	restoring         bool
	resize_all_panels bool
}

pub fn (dock &Dock) active_panel() ?Panel {
	for panel in dock.panels { if panel.id == dock.active_panel_id { return panel.clone() } }
	return none
}

pub fn (dock &Dock) contains_focus(focus_id u64) bool {
	if dock.focus_id == focus_id { return true }
	for panel in dock.panels {
		if panel.focus_id == focus_id || panel.activation_focus_id == focus_id { return true }
	}
	return false
}

pub fn (dock &Dock) has_focus(window &Window) bool {
	if window.contains_focus(dock.focus_id) { return true }
	for panel in dock.panels {
		if window.contains_focus(panel.focus_id) || window.contains_focus(panel.activation_focus_id) {
			return true
		}
	}
	return false
}

pub struct WorktreeEntry implements IClone {
pub mut:
	id       u64
	path     string
	is_dir   bool
	unloaded bool
}

pub struct Worktree implements IClone {
pub mut:
	id              u64
	abs_path        string
	root_name       string
	visible         bool = true
	local           bool = true
	entries         []WorktreeEntry
	excluded_paths  []string
	read_only_paths []string
	scan_complete   bool
	branch          string
}

pub fn (tree &Worktree) entry_for_path(path &string) ?WorktreeEntry {
	for entry in tree.entries { if entry.path == *path { return entry.clone() } }
	return none
}

pub fn (tree &Worktree) entry_for_id(id u64) ?WorktreeEntry {
	for entry in tree.entries { if entry.id == id { return entry.clone() } }
	return none
}

pub struct PathMetadata implements IClone {
pub mut:
	exists bool
	is_dir bool
	error  string
}

pub struct LoadedProjectItem implements IClone {
pub mut:
	entry_id ?u64
	item     Item
	error    string
}

pub struct Project implements IClone {
pub mut:
	id                     u64
	local                  bool = true
	via_collab             bool
	via_remote_server      bool
	via_wsl                bool
	host_interop           bool
	read_only              bool
	disconnected           bool
	shared                 bool
	remote_id              ?u64
	worktrees              []Worktree
	active_entry_id        ?u64
	open_buffer_deleted    map[string]bool
	cli_environment        map[string]string
	metadata               map[string]PathMetadata
	path_loads             map[string]LoadedProjectItem
	collaborators          []u64
	active_project_path    ?ProjectPath
	active_repository_path ?ProjectPath
	remote_name            string
	remote_host            string
	branch                 ?string
	agent_location         AgentLocation
	remote_connection      ?RemoteConnectionOptions
	path_style             string
	user_toolchains        map[string][]Toolchain
	bookmarks              []SavedRow
	breakpoints            []SavedRow
}

pub fn (project &Project) worktree_for_id(id u64) ?Worktree {
	for tree in project.worktrees { if tree.id == id { return tree.clone() } }
	return none
}

pub fn (project &Project) absolute_path(path &ProjectPath) ?string {
	for tree in project.worktrees {
		if tree.id == path.worktree_id { return path_join(tree.abs_path, path.path) }
	}
	return none
}

pub fn (project &Project) project_path_for_absolute_path(path &string) ?ProjectPath {
	mut result := ?ProjectPath(none)
	mut longest := -1
	for tree in project.worktrees {
		if relative := strip_path_prefix(path, tree.abs_path) {
			if tree.abs_path.len > longest {
				result = ProjectPath{ worktree_id: tree.id, path: relative }
				longest = tree.abs_path.len
			}
		}
	}
	return result
}

pub struct PaneSplit implements IClone {
pub mut:
	origin_id u64
	pane_id   u64
	direction SplitDirection
}

pub struct PaneGroup implements IClone {
pub mut:
	pane_ids              []u64
	splits                []PaneSplit
	flexes                map[u64]f64
	directional_neighbors map[string]u64
}

pub fn (mut group PaneGroup) split(origin_id u64, pane_id u64, direction SplitDirection) {
	index := group.pane_ids.index(origin_id)
	if index < 0 {
		group.pane_ids << pane_id
	} else {
		offset := if direction in [.left, .up] { 0 } else { 1 }
		group.pane_ids.insert(index + offset, pane_id)
	}
	group.splits << PaneSplit{ origin_id: origin_id, pane_id: pane_id, direction: direction }
}

pub fn (mut group PaneGroup) remove(pane_id u64) bool {
	index := group.pane_ids.index(pane_id)
	if index < 0 || group.pane_ids.len <= 1 { return false }
	group.pane_ids.delete(index)
	group.splits = group.splits.filter(it.pane_id != pane_id && it.origin_id != pane_id)
	group.flexes.delete(pane_id)
	return true
}

pub struct PathChange implements IClone {
pub mut:
	path     string
	entry_id u64
	kind     PathChangeKind
}

pub struct PathPromptOptions implements IClone {
pub mut:
	files       bool
	directories bool
	multiple    bool
	prompt      ?string
}

pub struct PendingPathPrompt implements IClone {
pub mut:
	id                 u64
	new_path           bool
	local              bool
	mode               OpenPathPromptMode
	options            PathPromptOptions
	suggested_name     ?string
	using_system       bool
	completed          bool
	paths              []string
	open_in_new_window bool
	cancelled          bool
}

pub struct PathOpenResult implements IClone {
pub mut:
	path      string
	item      ?Item
	error     string
	pending   bool
	directory bool
}

pub struct PendingOpen implements IClone {
pub mut:
	path            ProjectPath
	pane_id         u64
	focus_item      bool
	allow_preview   bool
	activate        bool
	reveal_if_open  bool
	split           bool
	direction       SplitDirection = .right
	navigation      ?NavigationEntry
	navigation_mode NavigationMode
	fallback_url    string
}

pub struct PendingClose implements IClone {
pub mut:
	id                   u64
	intent               CloseIntent
	save_last_workspace  bool
	allow_hot_exit       bool
	awaiting_call_prompt bool
	awaiting_save        bool
	completed            bool
	allowed              bool
	save_operation_id    u64
}

pub struct PendingSave implements IClone {
pub mut:
	id                     u64
	intent                 SaveIntent
	allow_hot_exit         bool
	item_ids               []u64
	index                  int
	completed              bool
	allowed                bool = true
	prompting              bool
	answer                 ?int
	serialize_ids          []u64
	serializing            bool
	awaiting_item          bool
	error                  string
	serialized_order       []u64
	serialization_failures map[u64]bool
}

pub struct ItemOperationState implements IClone {
pub mut:
	use_system_path_prompts   bool = true
	close_panel_on_toggle     bool
	reveal_if_open            bool
	on_new_window_readme      bool
	hot_exit                  bool
	autosave_on_focus_change  bool
	prompt_on_dirty           bool = true
	home_dir                  string
	prompts                   map[u64]PendingPathPrompt
	opens                     []PendingOpen
	closes                    map[u64]PendingClose
	saves                     map[u64]PendingSave
	keystroke_dispatched      []string
	keystroke_queue           []string
	keystroke_task_id         u64
	keystroke_count           int
	workspace_count           int = 1
	remaining_workspaces      int
	closing_last_window_quits bool
	call_in_room              bool
	call_sharing_project      bool
	video_peer_ids            []u64
	local_sharing_screen      bool
	readme_pending            bool
	readme_candidates         []ProjectPath
	readme_index              int
	readme_pane_id            u64
	new_path_prompt_id        u64
	open_path_prompt_id       u64
	terminal_provider_id      u64
	debugger_provider_id      u64
	dev_container_task_id     u64
	key_mappings              map[string]string
	invalid_keystrokes        []string
	open_batches              map[u64]PendingOpenBatch
	item_closes               map[u64]PendingItemClose
	split_clones              map[u64]PendingSplitClone
	activate_on_close         string = 'history'
	navigation_fallbacks      []PendingNavigationFallback
}

pub struct PendingNavigationFallback implements IClone {
pub mut:
	pane_id       u64
	entry         NavigationEntry
	mode          NavigationMode
	absolute_path string
	project_error string
}

pub struct PendingItemClose implements IClone {
pub mut:
	id       u64
	pane_id  u64
	item_ids []u64
	intent   SaveIntent
}

pub struct PendingSplitClone implements IClone {
pub mut:
	id        u64
	pane_id   u64
	direction SplitDirection
}

pub struct PendingOpenBatch implements IClone {
pub mut:
	id        u64
	paths     []string
	options   OpenOptions
	pane_id   ?u64
	results   []PathOpenResult
	completed bool
}

pub enum PaneEventKind {
	add_item
	split
	join_into_next
	join_all
	remove
	activate_item
	user_saved_item
	change_item_title
	removed_item
	focus
	zoom_in
	zoom_out
	item_pinned
	item_unpinned
}

pub enum PaneSplitMode {
	clone_pane
	empty_pane
	move_pane
}

pub struct PaneEvent implements IClone {
pub mut:
	kind          PaneEventKind
	item          Item
	direction     SplitDirection
	split_mode    PaneSplitMode
	focus_on_pane ?u64
	local         bool
	focus_changed bool
	save_intent   SaveIntent
}

pub fn path_join(base string, suffix string) string {
	if suffix == '' { return base.clone() }
	if base == '' { return suffix.clone() }
	return base.trim_right('/\\') + '/' + suffix.trim_left('/\\')
}

pub fn strip_path_prefix(path string, prefix string) ?string {
	if path == prefix { return '' }
	base := prefix.trim_right('/\\')
	if path.starts_with(base + '/') || path.starts_with(base + '\\') {
		return path[base.len + 1..].clone()
	}
	return none
}

fn path_under(path string, prefix string) bool {
	if _ := strip_path_prefix(path, prefix) { return true }
	return false
}
