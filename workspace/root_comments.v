// SPDX-License-Identifier: GPL-3.0-or-later
module workspace

// Production commentary for collaboration, window state, rendering and helpers.
// Source-indexed preservation complements the explanations next to V logic.
// workspace.rs:6841
// if they are active in another project, follow there.
// workspace.rs:6859
// if you're already following, find the right pane and focus it.
// workspace.rs:6866
// Otherwise, follow.
// workspace.rs:6920
// Infer the active repository only from singleton items.
// workspace.rs:6921
// A multibuffer's active path represents the cursor's location within
// workspace.rs:6922
// an aggregate view, so we assume it's not the user's intent to switch
// workspace.rs:6923
// repositories.
// workspace.rs:6952
// Whether this workspace may write the platform window's title and edited
// workspace.rs:6953
// indicator.
// workspace.rs:6954
//
// workspace.rs:6955
// In a multi-workspace window several workspaces share one platform
// workspace.rs:6956
// window, so only the active one is allowed to write that chrome —
// workspace.rs:6957
// otherwise a background workspace's project/item events would clobber the
// workspace.rs:6958
// active workspace's title. `MultiWorkspace` publishes the active
// workspace.rs:6959
// workspace's id into the shared `active_workspace_id` cell, which we
// workspace.rs:6960
// simply compare against our own id. A workspace with no shared cell (e.g.
// workspace.rs:6961
// a plain test window) owns its window unconditionally.
// workspace.rs:6976
// Whether the active window-title template references `${branch}`, and so
// workspace.rs:6977
// can be affected by Git repository events.
// workspace.rs:7001
// Keep the normal title when a custom template resolves entirely to
// workspace.rs:7002
// empty or unknown placeholders.
// workspace.rs:7138
// Re-applies this workspace's title and edited indicator to the platform
// workspace.rs:7139
// window, bypassing the change-detection caches.
// workspace.rs:7140
//
// workspace.rs:7141
// Several workspaces can share a single platform window (a multi-workspace
// workspace.rs:7142
// window). The `last_window_title`/`window_edited` caches assume the
// workspace.rs:7143
// window's title and edited state reflect *this* workspace, but after the
// workspace.rs:7144
// active workspace changes those values may have been set by a different
// workspace.rs:7145
// workspace. Clearing the caches forces the values to be re-applied so the
// workspace.rs:7146
// window reflects the newly-active workspace.
// workspace.rs:7147
//
// workspace.rs:7148
// This is only ever invoked for the workspace that just became active, so
// workspace.rs:7149
// it writes directly rather than going through `update_window_title` /
// workspace.rs:7150
// `update_window_edited`, whose change-detection caches would otherwise
// workspace.rs:7151
// suppress the write when this workspace's computed title/edited state
// workspace.rs:7152
// matches what *it* last set (even though the shared window currently
// workspace.rs:7153
// shows a different workspace's state).
// workspace.rs:7226
// RPC handlers
// workspace.rs:7606
// If this update only applies to for followers in the current project,
// workspace.rs:7607
// then skip it unless this project is shared. If it applies to all
// workspace.rs:7608
// followers, regardless of project, then set `project_id` to none,
// workspace.rs:7609
// indicating that it goes to all followers.
// workspace.rs:8935
// Toggles a modal of type `V`. If a modal of the same type is currently active,
// workspace.rs:8936
// it will be hidden. If a different modal is active, it will be replaced with the new one.
// workspace.rs:8937
// If no modal is active, the new modal will be shown.
// workspace.rs:8938
//
// workspace.rs:8939
// If closing the current modal fails (e.g., due to `on_before_dismiss` returning
// workspace.rs:8940
// `DismissDecision::Dismiss(false)` or `DismissDecision::Pending`), the new modal
// workspace.rs:8941
// will not be shown.
// workspace.rs:8962
// When triggered from within another modal (e.g. the command palette), that
// workspace.rs:8963
// modal's dismissal is asynchronous, so defer the reveal until it has closed;
// workspace.rs:8964
// otherwise a modal would still be active and the reveal would be a no-op.
// workspace.rs:9061
// Expose each open dock as a landmark region so assistive technology
// workspace.rs:9062
// can navigate to it, and so region navigation announces it. While a
// workspace.rs:9063
// screen reader is active the wrapper is also the focus target for
// workspace.rs:9064
// region navigation (it carries the landmark role and label), so
// workspace.rs:9065
// focusing it announces the region instead of falling back to the whole
// workspace.rs:9066
// window. We only make it focusable in that case so it never adds a
// workspace.rs:9067
// hitbox or intercepts mouse focus for other users.
// workspace.rs:9091
// Apply sizing only when the dock is open. When closed the dock is still
// workspace.rs:9092
// included in the element tree so its focus handle remains mounted — without
// workspace.rs:9093
// this, toggle_panel_focus cannot focus the panel when the dock is closed.
// workspace.rs:9118
// Allow the fixed-width dock to shrink when there isn't
// workspace.rs:9119
// enough space (e.g. when the sidebar is open). The
// workspace.rs:9120
// stored size is preserved so the dock expands back
// workspace.rs:9121
// when space becomes available.
// workspace.rs:9139
// Returns the currently-visible major window regions ("parts"), in a stable
// workspace.rs:9140
// cyclic order: title bar, left dock, editor, right dock, bottom dock,
// workspace.rs:9141
// status bar. Closed docks are skipped. Used by
// workspace.rs:9142
// [`FocusNextPart`]/[`FocusPreviousPart`] so keyboard and screen-reader
// workspace.rs:9143
// users can move between regions without a mouse.
// workspace.rs:9145
// The interactive focus target inside an open dock: the active panel, or
// workspace.rs:9146
// the dock itself as a fallback. This is what region navigation focuses
// workspace.rs:9147
// when no screen reader is active (preserving the previous behavior).
// workspace.rs:9163
// The title bar is an ARIA toolbar, so region navigation lands on
// workspace.rs:9164
// its first control rather than the toolbar container.
// workspace.rs:9190
// The status bar is an ARIA toolbar, so region navigation lands on its
// workspace.rs:9191
// first control rather than the toolbar container.
// workspace.rs:9198
// Moves focus to the next (or previous) visible window region. See
// workspace.rs:9199
// [`FocusNextPart`].
// workspace.rs:9216
// The ARIA toolbar pattern requires focus to rest on the first
// workspace.rs:9217
// control, not the container. Focusing the tab-group container
// workspace.rs:9218
// and advancing descends into its first control; if the toolbar
// workspace.rs:9219
// has no focusable control, restore focus to the container so
// workspace.rs:9220
// navigation doesn't escape into an unrelated region.
// workspace.rs:9232
// Only redirect to the (otherwise non-focusable) wrapper when a
// workspace.rs:9233
// screen reader is active, so it is announced as a landmark.
// workspace.rs:9234
// Without a screen reader, focus the interactive content so
// workspace.rs:9235
// sighted keyboard users land somewhere usable, unchanged from
// workspace.rs:9236
// before this feature existed.
// workspace.rs:9247
// Moves focus between the interactive controls within the title bar
// workspace.rs:9248
// toolbar in response to arrow keys. Navigation is clamped to the title
// workspace.rs:9249
// bar so arrows move between items and stop at the ends (ARIA toolbar
// workspace.rs:9250
// semantics); Tab is still used to leave the toolbar.
// workspace.rs:9266
// If Tab navigation wandered out of the toolbar, restore the previous
// workspace.rs:9267
// item so the ends of the toolbar act as stops rather than exits.
// workspace.rs:9274
// Renders the center pane group wrapped in a `Main` landmark so assistive
// workspace.rs:9275
// technology recognizes the editor as the main region and can navigate to
// workspace.rs:9276
// it. While a screen reader is active the wrapper is also the focus target
// workspace.rs:9277
// for region navigation (it carries the landmark role and label), so
// workspace.rs:9278
// focusing it announces "Editor" instead of falling back to the whole
// workspace.rs:9279
// window. We only make it focusable in that case so it never adds a hitbox
// workspace.rs:9280
// or intercepts mouse focus for other users.
// workspace.rs:9621
// Keep the default untitled-window text instead of showing a blank title.
// workspace.rs:9684
// Workspace-local view of a remote participant's location.
// workspace.rs:9708
// Workspace-local view of a remote collaborator's state.
// workspace.rs:9709
// This is the subset of `call::RemoteParticipant` that workspace needs.
// workspace.rs:9869
// We only want to open file paths here. If one of the items
// workspace.rs:9870
// here is a directory, it was already opened further above
// workspace.rs:9871
// with a `find_or_create_worktree`.
// workspace.rs:9913
// A focusable major window region used by region navigation
// workspace.rs:9914
// ([`FocusNextPart`]/[`FocusPreviousPart`]).
// workspace.rs:9916
// The region's container/ancestor handle. For landmark regions this is the
// workspace.rs:9917
// wrapper that carries the landmark role + label (and is only focusable
// workspace.rs:9918
// while a screen reader is active); for toolbars it is the toolbar
// workspace.rs:9919
// container.
// workspace.rs:9925
// An ARIA toolbar (title bar, status bar). Region navigation focuses the
// workspace.rs:9926
// container and descends to its first control, which is usable for
// workspace.rs:9927
// everyone, so this is not gated on assistive technology.
// workspace.rs:9929
// A landmark region (a dock or the editor). The wrapper carries the
// workspace.rs:9930
// landmark role + label, so when a screen reader is active we focus it so
// workspace.rs:9931
// it is announced. Otherwise we focus the interactive `content` so sighted
// workspace.rs:9932
// keyboard users land on something usable, exactly as before - and the
// workspace.rs:9933
// wrapper is left non-focusable so it never affects mouse focus.
// workspace.rs:9952
// Whether focus currently lies within this region. Checks both the wrapper
// workspace.rs:9953
// (focused/ancestor when a screen reader is active) and, for landmarks, the
// workspace.rs:9954
// interactive content (focused when a screen reader is not active, since
// workspace.rs:9955
// the wrapper isn't in the focus tree then).
// workspace.rs:9967
// Focus handles for the landmark region wrappers (the docks and the editor).
// workspace.rs:9968
// Region navigation ([`FocusNextPart`]/[`FocusPreviousPart`]) focuses these so
// workspace.rs:9969
// it lands on the wrapper that actually carries the landmark role and label
// workspace.rs:9970
// (e.g. `Main`/"Editor", `Complementary`/"Left dock"). Without them, region
// workspace.rs:9971
// navigation would focus an inner element that has no accessibility node, and
// workspace.rs:9972
// assistive technology would fall back to announcing the whole window.
// workspace.rs:10165
// Expose the title bar as an ARIA toolbar so region navigation
// workspace.rs:10166
// (FocusNextPart) can reach the top bar's controls and assistive
// workspace.rs:10167
// technology announces it as a toolbar. The contained controls form
// workspace.rs:10168
// a tab group: region navigation lands on the first control (per
// workspace.rs:10169
// the ARIA toolbar pattern), Tab steps through them, and arrow keys
// workspace.rs:10170
// move between them once focus is inside.
// workspace.rs:12593
// Add client-side decorations (rounded corners, shadows, resize handling) when
// workspace.rs:12594
// appropriate.
// workspace.rs:12895
// Close item from previous pane
// workspace.rs:12902
// This automatically removes duplicate items in the pane
// workspace.rs:12926
// Tab was closed during drag
// workspace.rs:12931
// Close item from previous pane
// workspace.rs:12937
// This automatically removes duplicate items in the pane
// workspace.rs:13108
// Reads a panel's pixel size from its legacy KVP format and deletes the legacy
// workspace.rs:13109
// key. This migration path only runs once per panel per workspace.
