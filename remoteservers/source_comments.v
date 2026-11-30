// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright Zed Industries, Inc. Original production comments retained verbatim.
module remoteservers

// remote_servers.rs:L395:C001
// // The project is freshly connected and has no worktrees yet, so resolve

// remote_servers.rs:L396:C002
// // `./` and `../` against the remote home directory, never the client's cwd.

// remote_servers.rs:L416:C003
// // Not implemented as a project picker at this time

// remote_servers.rs:L658:C004
// /// Extra text to match against that isn't shown in the primary label.

// remote_servers.rs:L659:C005
// /// When an SSH connection has a nickname, [`display_host`] surfaces the

// remote_servers.rs:L660:C006
// /// nickname and the real host is only shown as a muted aux label, so we

// remote_servers.rs:L661:C007
// /// index the host here to keep it searchable.

// remote_servers.rs:L689:C008
// /// `None` when no filter is active; `Some` carries the fuzzy match results

// remote_servers.rs:L690:C009
// /// (server/project indices plus highlight positions) sorted by score.

// remote_servers.rs:L808:C010
// /// The default mode is backed by [`RemoteServerProjects::default_picker`],

// remote_servers.rs:L809:C011
// /// which is rebuilt from settings independently, so this just selects the

// remote_servers.rs:L810:C012
// /// variant and ignores its arguments.

// remote_servers.rs:L888:C013
// // Settings/ssh-config changes are rare, so re-applying the active query

// remote_servers.rs:L889:C014
// // synchronously here is fine; the per-keystroke path filters off-thread.

// remote_servers.rs:L894:C015
// /// Flattens the current (already-filtered) `DefaultState` into the picker's

// remote_servers.rs:L895:C016
// /// match list. The fuzzy filtering itself runs separately (off-thread on the

// remote_servers.rs:L896:C017
// /// keystroke path, see [`Self::update_matches`]); this only reads

// remote_servers.rs:L897:C018
// /// [`DefaultState::filtered_servers`].

// remote_servers.rs:L1127:C019
// // A fresh, never-set cancel flag: stale runs are abandoned when the

// remote_servers.rs:L1128:C020
// // Picker drops this task on the next keystroke, so out-of-order

// remote_servers.rs:L1129:C021
// // results can't be applied (mirrors `command_palette`).

// remote_servers.rs:L1430:C022
// /// Creates a new RemoteServerProjects modal that opens directly in dev container creation mode.

// remote_servers.rs:L1431:C023
// /// Used when suggesting dev container connection from toast notification.

// remote_servers.rs:L1497:C024
// // The modal is constructed inside a `workspace.update`, so the workspace

// remote_servers.rs:L1498:C025
// // entity can't be read here; start with conservative defaults and refresh

// remote_servers.rs:L1499:C026
// // the real flags via `defer_in` once construction completes.

// remote_servers.rs:L1803:C027
// // can be None if another copy of this modal opened in the meantime

// remote_servers.rs:L1956:C028
// /// Rebuilds the default picker's data from the latest settings/ssh-config

// remote_servers.rs:L1957:C029
// /// and re-applies the current filter query.

// remote_servers.rs:L1989:C030
// /// Opens a saved remote project, mirroring whether a new window should be

// remote_servers.rs:L1990:C031
// /// created based on the modal's `create_new_window` preference and whether

// remote_servers.rs:L1991:C032
// /// the confirm was a secondary (platform-modifier) confirm.

// remote_servers.rs:L2995:C033
// // Setup User Watcher

// remote_servers.rs:L2999:C034
// // We clone 'fs' here because we might need it again for the global watcher.

// remote_servers.rs:L3004:C035
// // Setup Global Watcher

// remote_servers.rs:L3015:C036
// // Combine into a single stream so that only one is parsed at once.

// remote_servers.rs:L3019:C037
// // Keeps the background watchers alive

// remote_servers.rs:L3033:C038
// // Sync to Model
