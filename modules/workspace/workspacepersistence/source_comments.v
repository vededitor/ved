// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright Zed Industries, Inc. Original production comments verbatim.
module workspacepersistence

// persistence.rs:L59:C001
// // https://www.sqlite.org/limits.html

// persistence.rs:L60:C002
// // > <..> the maximum value of a host parameter number is SQLITE_MAX_VARIABLE_NUMBER,

// persistence.rs:L61:C003
// // > which defaults to <..> 32766 for SQLite versions after 3.32.0.

// persistence.rs:L359:C004
// // If the persisted active workspace can't be matched (e.g. its

// persistence.rs:L360:C005
// // pointer was lost or its row was pruned), fall back to the

// persistence.rs:L361:C006
// // first workspace that actually has paths rather than blindly

// persistence.rs:L362:C007
// // taking index 0, so a stray scratch/empty workspace isn't

// persistence.rs:L363:C008
// // restored as the focused window. Only if none have paths do we

// persistence.rs:L364:C009
// // fall back to the first entry.

// persistence.rs:L402:C010
// // row, label

// persistence.rs:L440:C011
// /// Wrapper for DB type of a breakpoint

// persistence.rs:L475:C012
// // Position, log message, condition message, and hit condition message

// persistence.rs:L565:C013
// // Deprecated. Preserving so users can downgrade Zed.

// persistence.rs:L566:C014
// // Deprecated. Preserving so users can downgrade Zed.

// persistence.rs:L567:C015
// // Deprecated.  Preserving so users can downgrade Zed.

// persistence.rs:L568:C016
// // Boolean

// persistence.rs:L576:C017
// // NULL indicates that this is a root node

// persistence.rs:L577:C018
// // NULL indicates that this is a root node

// persistence.rs:L578:C019
// // Enum: 'Vertical' / 'Horizontal'

// persistence.rs:L588:C020
// // Boolean

// persistence.rs:L596:C021
// // NULL means that this is a root pane

// persistence.rs:L597:C022
// // NULL means that this is a root pane

// persistence.rs:L604:C023
// // This is the item's view id, so this is not unique

// persistence.rs:L626:C024
// // Drop foreign key constraint from workspaces.dock_pane to panes table.

// persistence.rs:L631:C025
// // Deprecated. Preserving so users can downgrade Zed.

// persistence.rs:L632:C026
// // Deprecated. Preserving so users can downgrade Zed.

// persistence.rs:L633:C027
// // Deprecated.  Preserving so users can downgrade Zed.

// persistence.rs:L634:C028
// // Boolean

// persistence.rs:L647:C029
// // Add panels related information

// persistence.rs:L649:C030
// //bool

// persistence.rs:L651:C031
// //bool

// persistence.rs:L653:C032
// //bool

// persistence.rs:L656:C033
// // Add panel zoom persistence

// persistence.rs:L658:C034
// //bool

// persistence.rs:L659:C035
// //bool

// persistence.rs:L660:C036
// //bool

// persistence.rs:L662:C037
// // Add pane group flex data

// persistence.rs:L666:C038
// // Add fullscreen field to workspace

// persistence.rs:L667:C039
// // Deprecated, `WindowBounds` holds the fullscreen state now.

// persistence.rs:L668:C040
// // Preserving so users can downgrade Zed.

// persistence.rs:L670:C041
// //bool

// persistence.rs:L672:C042
// // Add preview field to items

// persistence.rs:L674:C043
// //bool

// persistence.rs:L676:C044
// // Add centered_layout field to workspace

// persistence.rs:L678:C045
// //bool

// persistence.rs:L888:C046
// // Fix any data from when workspaces.paths were briefly encoded as JSON arrays

// persistence.rs:L1022:C047
// // The `instr(paths, '\n') = 0` part allows us to find all

// persistence.rs:L1023:C048
// // workspaces that have a single worktree, as `\n` is used as a

// persistence.rs:L1024:C049
// // separator when serializing the workspace paths, so if no `\n` is

// persistence.rs:L1025:C050
// // found, we know we have a single worktree.

// persistence.rs:L1042:C051
// // The `instr(paths, '\n') = 0` part allows us to find all

// persistence.rs:L1043:C052
// // workspaces that have a single worktree, as `\n` is used as a

// persistence.rs:L1044:C053
// // separator when serializing the workspace paths, so if no `\n` is

// persistence.rs:L1045:C054
// // found, we know we have a single worktree.

// persistence.rs:L1139:C055
// // Allow recovering from bad migration that was initially shipped to nightly

// persistence.rs:L1140:C056
// // when introducing the ssh_connections table.

// persistence.rs:L1150:C057
// /// Returns a serialized workspace for the given worktree_roots. If the passed array

// persistence.rs:L1151:C058
// /// is empty, the most recent workspace is returned instead. If no workspace for the

// persistence.rs:L1152:C059
// /// passed roots is stored, returns none.

// persistence.rs:L1177:C060
// // paths are sorted before db interactions to ensure that the order of the paths

// persistence.rs:L1178:C061
// // doesn't affect the workspace selection for existing workspaces

// persistence.rs:L1181:C062
// // Empty workspaces cannot be matched by paths (all empty workspaces have paths = "").

// persistence.rs:L1182:C063
// // They should only be restored via workspace_for_id during session restoration.

// persistence.rs:L1187:C064
// // Note that we re-assign the workspace_id here in case it's empty

// persistence.rs:L1188:C065
// // and we've grabbed the most recent workspace

// persistence.rs:L1292:C066
// /// Returns the workspace with the given ID, loading all associated data.

// persistence.rs:L1518:C067
// // INTEGER's that are primary keys (like workspace ids, remote connection ids and such) start at 1, so we're safe to

// persistence.rs:L1577:C068
// // Clear out panes and pane_groups

// persistence.rs:L1654:C069
// // Clear out old workspaces with the same paths.

// persistence.rs:L1655:C070
// // Skip this for empty workspaces - they are identified by workspace_id, not paths.

// persistence.rs:L1656:C071
// // Multiple empty workspaces with different content should coexist.

// persistence.rs:L1673:C072
// // Upsert

// persistence.rs:L1748:C073
// // Save center pane group

// persistence.rs:L2108:C074
// // Returns the raw recent workspace history. Scratch workspaces (no paths) are filtered

// persistence.rs:L2109:C075
// // out because they are restored separately by `last_session_workspace_locations`.

// persistence.rs:L2161:C076
// // Returns the recent project workspaces suitable for recent-project UIs.

// persistence.rs:L2162:C077
// // Entries are deduplicated by git worktree identity, but preserve the original

// persistence.rs:L2163:C078
// // serialized paths for reopening.

// persistence.rs:L2222:C079
// // Deletes workspace rows that can no longer be restored from. Remote workspaces whose

// persistence.rs:L2223:C080
// // connection was removed, and (on Windows) workspaces pointing at WSL paths, are cleaned

// persistence.rs:L2224:C081
// // up immediately. Local workspaces with no valid paths on disk are kept for seven days

// persistence.rs:L2225:C082
// // after going stale. Workspaces belonging to the current session or the last session are

// persistence.rs:L2226:C083
// // always preserved so that an in-progress restore can rehydrate them.

// persistence.rs:L2252:C084
// // Delete the workspace if any of the paths are WSL paths. If a

// persistence.rs:L2253:C085
// // local workspace points to WSL, attempting to read its metadata

// persistence.rs:L2254:C086
// // will wait for the WSL VM and file server to boot up. This can

// persistence.rs:L2255:C087
// // block for many seconds. Supported scenarios use remote

// persistence.rs:L2256:C088
// // workspaces.

// persistence.rs:L2282:C089
// // Returns the locations of the workspaces that were still opened when the last

// persistence.rs:L2283:C090
// // session was closed (i.e. when Zed was quit).

// persistence.rs:L2284:C091
// // If `last_session_window_order` is provided, the returned locations are ordered

// persistence.rs:L2285:C092
// // according to that.

// persistence.rs:L2413:C093
// // Filter out panes and pane groups which don't have any children or items

// persistence.rs:L2770:C094
// // The write is queued by this call and runs even if the returned future is dropped.

// persistence.rs:L2908:C095
// /// Local workspaces always use this machine's path style, so the persisted value is only

// persistence.rs:L2909:C096
// /// consulted for remote workspaces. Remote rows saved before `path_style` was persisted

// persistence.rs:L2910:C097
// /// have no value and fall back to the local style.
