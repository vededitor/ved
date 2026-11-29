// SPDX-License-Identifier: GPL-3.0-or-later
module workspacepersistence

// Uses the actual production path ordering, timestamp deduplication, enum
// round-trip and migration state. It never fabricates SQLite or filesystem data.
pub fn example_summary() string {
	paths := new_path_list(['/workspace/zeta', '/workspace/alpha'])
	restored_paths := deserialize_path_list(paths.serialize())
	identity := new_path_list(['/workspace/main'])
	older := RecentWorkspace{ workspace_id: WorkspaceId{ value: 4 }, paths: restored_paths.clone(), identity_paths: identity.clone(), timestamp: parse_timestamp('2026-01-01 00:00:00') }
	newer := RecentWorkspace{ workspace_id: WorkspaceId{ value: 5 }, paths: restored_paths.clone(), identity_paths: identity.clone(), timestamp: parse_timestamp('2026-01-02 00:00:00') }
	result := dedupe_recent_workspaces([older, newer])
	json_bounds := window_bounds_to_json(WindowBounds{ state: .maximized, bounds: Bounds{ x: -12.5, y: 40.5, width: 1280.4, height: 800.6 } })
	bounds := window_bounds_from_json(json_bounds)
	return 'workspace persistence: ${workspace_database_migrations().len} migrations; ${restored_paths.paths.len} ordered paths; ${result.len} recent group; newest workspace ${result[0].workspace_id.value}; restored bounds ${bounds.bounds.width}x${bounds.bounds.height}'
}
