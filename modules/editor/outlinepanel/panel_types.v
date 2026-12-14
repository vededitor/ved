// SPDX-License-Identifier: GPL-3.0-or-later
module outlinepanel

pub struct ScrollHandle implements IClone {
pub mut:
	id              u64
	requested_index ?int
	strategy        string
	strict          bool
}

pub struct MenuAction implements IClone {
pub mut:
	label        string
	native_label string
	action       string
	separator    bool
}

pub struct ContextMenuState implements IClone {
pub mut:
	menu_id      u64
	focus_handle u64
	position     UiPoint
	subscription u64
	items        []MenuAction
}

pub struct ActiveItem {
pub mut:
	item_id                    u64
	editor_id                  u64
	item_alive                 bool = true
	editor_alive               bool = true
	buffer_search_subscription u64
	editor_subscription        u64
}

pub struct SerializedOutlinePanel {
pub mut:
	active ?bool
}

pub struct KeyValueRead implements IClone {
pub mut:
	value ?string
}

pub struct KeyValueWrite implements IClone {
pub mut:
	key   string
	value string
}

pub struct PanelLoadOperation implements IClone {
pub mut:
	id        u64
	workspace WorkspaceSnapshot
	waiting   ?u64
	complete  bool
	result    ?OutlinePanel
	failure   ?string
}

pub struct RootOperation implements IClone {
pub mut:
	id                   u64
	kind                 string
	waiting              ?u64
	complete             bool
	failure              ?string
	editor_id            u64
	item_id              u64
	entry                ?PanelEntry
	anchor               Anchor
	change_selection     bool
	change_focus         bool
	scroll_to_buffer     ?u64
	buffers              map[u64]bool
	fold                 bool
	scroll_to_selection  bool
	active               bool
	key                  string
	text                 string
	after_action         string
	after_action_payload string
	snapshot_singleton   bool
}

pub struct OutlinePanel implements IClone {
pub mut:
	id                                        u64
	alive                                     bool = true
	fs_id                                     u64
	project_id                                u64
	workspace_id                              u64
	active                                    bool
	pinned                                    bool
	scroll_handle                             ScrollHandle
	rendered_entries_len                      int
	context_menu                              ?ContextMenuState
	focus_handle                              u64
	pending_serialization                     ?u64
	fs_entries                                []FsEntry
	fs_children_count                         map[u64]map[string]FsChildren
	collapsed_entries                         map[string]CollapsedEntry
	unfolded_dirs                             map[u64][]string
	selection                                 SelectedEntry
	active_item_state                         ?ActiveItem
	subscriptions                             []u64
	new_entries_for_fs_update                 map[u64]bool
	fs_entries_update_task                    ?u64
	fs_entries_update_pending                 bool
	cached_entries_update_task                ?u64
	cached_entries_update_pending             ?CachedEntriesUpdate
	reveal_selection_task                     ?u64
	lsp_outline_refresh_task                  ?u64
	outline_fetch_tasks                       map[u64]u64
	buffers                                   map[u64]BufferOutlines
	cached_entries                            []CachedEntry
	filter_editor                             u64
	mode                                      ItemsDisplayMode
	max_width_item_index                      ?int
	preserve_selection_on_buffer_fold_toggles map[u64]bool
	pending_default_expansion_depth           ?int
	default_depth_applied_buffers             map[u64]bool
	outline_children_cache                    map[u64]map[string]bool
	hide_symbols_override                     ?bool
	contents                                  ContentsRuntime
	root_operations                           map[u64]RootOperation
	observed_settings                         OutlinePanelSettings
	observed_theme_key                        string
	observed_document_symbols                 map[u64]string
}

pub fn (panel &OutlinePanel) buffer_outlines(id u64) ?BufferOutlines {
	if value := panel.buffers[id] { return value.clone() }
	return none
}

pub fn (panel &OutlinePanel) is_collapsed(entry CollapsedEntry) bool {
	return entry.key() in panel.collapsed_entries
}

pub fn (panel &OutlinePanel) root_operation(id u64) ?RootOperation {
	if value := panel.root_operations[id] { return value.clone() }
	return none
}

pub fn (panel &OutlinePanel) active_state() ?ActiveItem {
	return panel.active_item_state
}

pub fn (panel &OutlinePanel) context_menu_snapshot() ?ContextMenuState {
	if value := panel.context_menu { return value.clone() }
	return none
}

pub fn (mut panel OutlinePanel) cancel_root_task(id ?u64, mut cx OutlineContext) {
	operation_id := id or { return }
	if operation := panel.root_operation(operation_id) {
		if !operation.complete {
			if waiting := operation.waiting {
				cx.emit(HostEffect{ kind: 'task.cancel', id: waiting })
			}
		}
	}
	panel.root_operations.delete(operation_id)
}

pub fn (mut panel OutlinePanel) insert_collapsed(entry CollapsedEntry) bool {
	key := entry.key()
	if key in panel.collapsed_entries { return false }
	panel.collapsed_entries[key] = entry.clone()
	return true
}

pub fn (mut panel OutlinePanel) remove_collapsed(entry CollapsedEntry) bool {
	key := entry.key()
	if key !in panel.collapsed_entries { return false }
	panel.collapsed_entries.delete(key)
	return true
}
