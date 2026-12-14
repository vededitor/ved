// SPDX-License-Identifier: GPL-3.0-or-later
module workspacepersistence

// Rust: persistence.rs:1150
pub fn (mut db WorkspaceDb) workspace_for_roots(worktree_roots []string) ?SerializedWorkspace {
	return db.workspace_for_roots_internal(worktree_roots, none)
}

// Rust: persistence.rs:1160
pub fn (mut db WorkspaceDb) has_workspace_for_roots(worktree_roots []string) bool {
	return db.workspace_for_roots(worktree_roots) != none
}

// Rust: persistence.rs:1164
pub fn (mut db WorkspaceDb) remote_workspace_for_roots(worktree_roots []string, remote_connection_id u64) ?SerializedWorkspace {
	return db.workspace_for_roots_internal(worktree_roots, remote_connection_id)
}

// Rust: persistence.rs:1172
pub fn (mut db WorkspaceDb) workspace_for_roots_internal(worktree_roots []string, remote_connection_id ?u64) ?SerializedWorkspace {
	root_paths := new_path_list(worktree_roots)
	if root_paths.is_empty() && remote_connection_id == none { return none }
	mut remote_binding := SqlValue(SqlNull{})
	if id := remote_connection_id { remote_binding = sql_int(i64(i32(id))) }
	result := db.connection.select_one(sql_1210(), [
		sql_text(root_paths.serialize().paths),
		remote_binding,
	]) or {
		db.log('No workspaces found: ${err.msg()}')
		return none
	}
	row := result.value or { return none }
	id_value := row.integer(0) or {
		db.log(err.msg())
		return none
	}
	return db.workspace_from_row(row, WorkspaceId{ value: id_value }, true, remote_connection_id) or {
		db.log(err.msg())
		return none
	}
}

// Rust: persistence.rs:1292
pub fn (mut db WorkspaceDb) workspace_for_id(workspace_id WorkspaceId) ?SerializedWorkspace {
	result := db.connection.select_one(sql_1318(), [sql_int(workspace_id.value)]) or {
		db.log('No workspace found for id: ${err.msg()}')
		return none
	}
	row := result.value or { return none }
	mut remote_id := ?u64(none)
	column := row.optional_integer(21) or {
		db.log(err.msg())
		return none
	}
	if id := column.value { remote_id = u64(i64(i32(id))) }
	return db.workspace_from_row(row, workspace_id, false, remote_id) or {
		db.log(err.msg())
		return none
	}
}

fn (mut db WorkspaceDb) workspace_from_row(row &SqlRow, id WorkspaceId, includes_id bool, remote_id ?u64) !SerializedWorkspace {
	start := if includes_id { 1 } else { 0 }
	columns, _ := path_list_column(row, start)!
	paths := deserialize_path_list(columns.value)
	identity_paths := optional_path_list_column(row, start + 2)!.value
	bounds := optional_window_bounds_column(row, start + 4)!.value
	display := uuid_column(row, start + 9)!.value
	centered := row.optional_bool(start + 10)!.value or { false }
	docks := docks_column(row, start + 11)!
	window_id := row.optional_u64(start + 20)!.value
	style_text := row.optional_text(22)!.value
	mut style := local_path_style()
	if text := style_text {
		if value := deserialize_path_style(text) { style = value }
	}
	mut remote := ?RemoteConnectionOptions(none)
	if remote_connection_id := remote_id {
		if options := db.remote_connection(remote_connection_id) {
			remote = options
		} else {
			db.log('Get remote connection: ${err.msg()}')
		}
	}
	center := db.get_center_pane_group(id) or { return error('Getting center group: ${err.msg()}') }
	return SerializedWorkspace{ id: id, location: SerializedWorkspaceLocation{ remote: remote }, paths: paths, identity_paths: identity_paths, center_group: center, window_bounds: bounds, centered_layout: centered, display: display, docks: docks, session_id: none, bookmarks: db.bookmarks(id), breakpoints: db.breakpoints(id), window_id: window_id, user_toolchains: db.user_toolchains(id, remote_id), recent_navigation_history: db.recent_navigation_history(id), path_style: style }
}

// Rust: persistence.rs:1393
pub fn (mut db WorkspaceDb) recent_navigation_history(workspace_id WorkspaceId) []string {
	rows := db.connection.select(sql_1394(), [sql_int(workspace_id.value)]) or {
		db.log('Loading recent navigation history: ${err.msg()}')
		return []string{}
	}
	mut result := []string{}
	for row in rows {
		value := row.value(0) or {
			db.log(err.msg())
			return []string{}
		}
		if value is []u8 {
			result << value.bytestr()
		} else if value is string {
			result << value.clone()
		} else {
			db.log('Loading recent navigation history: path is not a native path blob')
			return []string{}
		}
	}
	return result
}

// Rust: persistence.rs:1406
pub fn (mut db WorkspaceDb) bookmarks(workspace_id WorkspaceId) map[string][]Bookmark {
	rows := db.connection.select(sql_1408(), [sql_int(workspace_id.value)]) or {
		db.log('Failed to load bookmarks: ${err.msg()}')
		return map[string][]Bookmark{}
	}
	mut result := map[string][]Bookmark{}
	if rows.len == 0 { db.log('Bookmarks are empty after querying database for them') }
	for row in rows {
		path := row.path(0) or {
			db.log('Failed to load bookmarks: ${err.msg()}')
			return map[string][]Bookmark{}
		}
		bookmark, _ := bookmark_column(row, 1) or {
			db.log('Failed to load bookmarks: ${err.msg()}')
			return map[string][]Bookmark{}
		}
		result[path] << bookmark
	}
	return result
}

// Rust: persistence.rs:1441
pub fn (mut db WorkspaceDb) breakpoints(workspace_id WorkspaceId) map[string][]SourceBreakpoint {
	rows := db.connection.select(sql_1443(), [sql_int(workspace_id.value)]) or {
		db.log('Breakpoints query failed with msg: ${err.msg()}')
		return map[string][]SourceBreakpoint{}
	}
	mut result := map[string][]SourceBreakpoint{}
	if rows.len == 0 { db.log('Breakpoints are empty after querying database for them') }
	for row in rows {
		path := row.path(0) or {
			db.log(err.msg())
			return map[string][]SourceBreakpoint{}
		}
		breakpoint, _ := breakpoint_column(row, 1) or {
			db.log(err.msg())
			return map[string][]SourceBreakpoint{}
		}
		result[path] << SourceBreakpoint{ row: breakpoint.position, path: path.clone(), message: breakpoint.message, condition: breakpoint.condition, hit_condition: breakpoint.hit_condition, state: breakpoint.state }
	}
	mut keys := result.keys()
	keys.sort()
	for path in keys {
		db.log('Got ${result[path].len} breakpoints from database at path: ${path}')
	}
	return result
}

// Rust: persistence.rs:1487
pub fn (mut db WorkspaceDb) user_toolchains(workspace_id WorkspaceId, remote_connection_id ?u64) []ScopedToolchains {
	rows := db.connection.select(sql_1495(), [sql_optional_u64(remote_connection_id),
		sql_int(workspace_id.value)]) or { return []ScopedToolchains{} }
	mut groups := map[string]ScopedToolchains{}
	for row in rows {
		// Row decoding is all-or-nothing at the query boundary, as in sqlez.
		row_workspace := row.integer(0) or { return []ScopedToolchains{} }
		root := row.text(1) or { return []ScopedToolchains{} }
		relative := row.text(2) or { return []ScopedToolchains{} }
		language := row.text(3) or { return []ScopedToolchains{} }
		name := row.text(4) or { return []ScopedToolchains{} }
		path := row.text(5) or { return []ScopedToolchains{} }
		raw := row.text(6) or { return []ScopedToolchains{} }
		mut scope := ToolchainScope{ kind: .global }
		if row_workspace == 0 {
			$if debug {
				assert root == ''
				assert relative == ''
			}
		} else {
			$if debug {
				assert row_workspace == workspace_id.value
				assert (root == '') == (relative == '')
			}
			parsed_relative := relative_unix_path(relative) or {
				db.log(err.msg())
				continue
			}
			scope = if root != '' && relative != '' {
				ToolchainScope{ kind: .subproject, worktree_root_path: root, relative_worktree_path: parsed_relative }
			} else {
				ToolchainScope{ kind: .project }
			}
		}
		json := canonical_json(raw) or { continue }
		toolchain := Toolchain{ name: name, path: path, language_name: language, as_json: json }
		key := '${int(scope.kind)}:${scope.worktree_root_path.len}:${scope.worktree_root_path}${scope.relative_worktree_path}'
		existing := groups[key] or { ScopedToolchains{ scope: scope.clone() } }
		mut tools := existing.toolchains.clone()
		if toolchain !in tools { tools << toolchain }
		groups[key] = ScopedToolchains{ scope: scope, toolchains: tools }
	}
	mut result := groups.values()
	result.sort_with_compare(fn (a &ScopedToolchains, b &ScopedToolchains) int {
		if int(a.scope.kind) != int(b.scope.kind) { return int(a.scope.kind) - int(b.scope.kind) }
		if a.scope.worktree_root_path != b.scope.worktree_root_path {
			return if a.scope.worktree_root_path < b.scope.worktree_root_path { -1 } else { 1 }
		}
		return if a.scope.relative_worktree_path < b.scope.relative_worktree_path {
			-1
		} else if a.scope.relative_worktree_path > b.scope.relative_worktree_path {
			1
		} else {
			0
		}
	})
	return result
}

// Rust: persistence.rs:1893
pub fn (db &WorkspaceDb) recent_workspaces() ![]RecentWorkspaceRow {
	rows := db.recent_workspaces_query()!
	mut result := []RecentWorkspaceRow{}
	for row in rows {
		id := WorkspaceId{ value: row.integer(0)! }
		columns, _ := path_list_column(row, 1)!
		identity := optional_path_list_column(row, 3)!.value
		remote_id := row.optional_u64(5)!.value
		session_id := row.optional_text(6)!.value
		style_text := row.optional_text(7)!.value
		mut style := ?PathStyle(none)
		if text := style_text { style = deserialize_path_style(text) }
		timestamp := parse_timestamp(row.text(8)!)
		result << RecentWorkspaceRow{ id: id, paths: deserialize_path_list(columns.value), identity_paths: identity, remote_connection_id: remote_id, session_id: session_id, path_style: style, timestamp: timestamp }
	}
	return result
}

// Rust: persistence.rs:1934
pub fn (db &WorkspaceDb) recent_workspaces_query() ![]SqlRow {
	return db.connection.select(query_sql_recent_workspaces_query(), []SqlValue{})!
}

// Rust: persistence.rs:1944
pub fn (db &WorkspaceDb) session_workspaces(session_id string) ![]SessionWorkspaceRow {
	rows := db.session_workspaces_query(session_id)!
	mut result := []SessionWorkspaceRow{}
	for row in rows {
		id := WorkspaceId{ value: row.integer(0)! }
		columns, _ := path_list_column(row, 1)!
		result << SessionWorkspaceRow{ id: id, paths: deserialize_path_list(columns.value), window_id: row.optional_u64(3)!.value, remote_connection_id: row.optional_u64(4)!.value }
	}
	return result
}

// Rust: persistence.rs:1972
pub fn (db &WorkspaceDb) session_workspaces_query(session_id string) ![]SqlRow {
	return db.connection.select(query_sql_session_workspaces_query(), [sql_text(session_id)])!
}

// Rust: persistence.rs:1981
pub fn (db &WorkspaceDb) breakpoints_for_file(workspace_id WorkspaceId, file_path string) ![]Breakpoint {
	rows := db.connection.select(query_sql_breakpoints_for_file(), [
		sql_int(workspace_id.value),
		sql_path(file_path),
	])!
	mut result := []Breakpoint{}
	for row in rows {
		breakpoint, _ := breakpoint_column(row, 0)!
		result << breakpoint
	}
	return result
}

// Rust: persistence.rs:1989
pub fn (db &WorkspaceDb) clear_breakpoints(file_path string) ! {
	db.connection.execute(query_sql_clear_breakpoints(), [sql_path(file_path)])!
}

// Rust: persistence.rs:2333
pub fn (db &WorkspaceDb) get_center_pane_group(workspace_id WorkspaceId) !SerializedPaneGroup {
	groups := db.get_pane_group(workspace_id, none)!
	if groups.len > 0 { return groups[0].clone() }
	return SerializedPaneGroup{ pane: SerializedPane{ active: true } }
}

// Rust: persistence.rs:2347
pub fn (db &WorkspaceDb) get_pane_group(workspace_id WorkspaceId, group_id ?i64) ![]SerializedPaneGroup {
	rows := db.connection.select(sql_2361(), [sql_optional_i64(group_id), sql_int(workspace_id.value)])!
	mut result := []SerializedPaneGroup{}
	for row in rows {
		child_group := row.optional_integer(0)!.value
		axis_value := row.value(1)!
		mut axis := ?SerializedAxis(none)
		if axis_value !is SqlNull {
			parsed, _ := serialized_axis_column(row, 1)!
			axis = parsed
		}
		pane_id := row.optional_integer(2)!.value
		active := row.optional_bool(3)!.value
		pinned := row.optional_u64(4)!.value
		flex_text := row.optional_text(5)!.value
		if id := child_group {
			if direction := axis {
				mut flexes := ?[]f32(none)
				if text := flex_text { flexes = decode_flexes(text)! }
				children := db.get_pane_group(workspace_id, id)!
				if children.len > 0 {
					result << SerializedPaneGroup{ is_group: true, axis: direction, flexes: flexes, children: children }
				}
				continue
			}
		}
		id := pane_id or { return error('Pane Group Child was neither a pane group or a pane') }
		is_active := active or { return error('Pane Group Child was neither a pane group or a pane') }
		pinned_count := pinned or { return error('Pane Group Child was neither a pane group or a pane') }
		items := db.get_items(id)!
		if items.len > 0 {
			result << SerializedPaneGroup{ pane: SerializedPane{ items: items, active: is_active, pinned_count: pinned_count } }
		}
	}
	return result
}

// Rust: persistence.rs:2499
pub fn (db &WorkspaceDb) get_items(pane_id i64) ![]SerializedItem {
	rows := db.connection.select(sql_2500(), [sql_int(pane_id)])!
	mut result := []SerializedItem{}
	for row in rows {
		result << SerializedItem{ kind: row.text(0)!, item_id: u64(row.integer(1)!), active: row.boolean(2)!, preview: row.boolean(3)! }
	}
	return result
}

// Rust: persistence.rs:2555
pub fn (db &WorkspaceDb) native_window_state(workspace_id WorkspaceId) !OptionalValue[NativeWindowState] {
	result := db.connection.select_one(query_sql_native_window_state(), [sql_int(workspace_id.value)])!
	row := result.value or { return OptionalValue[NativeWindowState]{} }
	return OptionalValue[NativeWindowState]{ value: NativeWindowState{ display: uuid_column(row, 0)!.value, state: row.optional_blob(1)!.value } }
}
