// SPDX-License-Identifier: GPL-3.0-or-later
module agentpanel

// Exact source comments for the thread, draft, and retention translation.

// agent_panel.rs:1758
// // Local settings do not list remote agents, and the remote list may not have loaded yet.

// agent_panel.rs:1780
// // Share links / clipboard imports enter with only a session id. If

// agent_panel.rs:1781
// // this machine already has a metadata row for the session, route

// agent_panel.rs:1782
// // through the normal thread-id path.

// agent_panel.rs:1852
// /// Clear the active view, retaining any running thread in the background.

// agent_panel.rs:1900
// // If the user is viewing a *parked* draft and the ephemeral

// agent_panel.rs:1901
// // new-draft slot is occupied, pressing `+` should just focus the

// agent_panel.rs:1902
// // ephemeral draft — not park it and create yet another empty one.

// agent_panel.rs:1903
// // This matches the mental model of `+` as "go to my new-thread

// agent_panel.rs:1904
// // slot". The parked draft will be put back into `retained_threads`

// agent_panel.rs:1905
// // by `set_base_view`'s `retain_running_thread` call.

// agent_panel.rs:1940
// /// An empty draft holds nothing worth keeping thread-only, and a new thread

// agent_panel.rs:1941
// /// should start on the defaults.

// agent_panel.rs:1980
// /// Reattaches the panel's new-draft slot to the persisted `thread_id`,

// agent_panel.rs:1981
// /// seeding the editor with any prompt text from the draft-prompt kvp

// agent_panel.rs:1982
// /// store.

// agent_panel.rs:1983
// ///

// agent_panel.rs:1984
// /// If the active view already holds this thread — because the user's

// agent_panel.rs:1985
// /// last-active thread was the new-draft itself — we reuse that

// agent_panel.rs:1986
// /// ConversationView instead of building a second one.

// agent_panel.rs:2021
// // Draft text is stored locally, so use the selected agent if the original was uninstalled.

// agent_panel.rs:2079
// /// Sets the panel's selected agent without opening the panel or focusing

// agent_panel.rs:2080
// /// it, so the agent is launched the next time the panel is opened (or

// agent_panel.rs:2081
// /// right away, if the panel is already showing the empty new-thread

// agent_panel.rs:2082
// /// draft).

// agent_panel.rs:3149
// // Only retarget the empty draft when the user is actively

// agent_panel.rs:3150
// // viewing it — that's the case where switching agents in the

// agent_panel.rs:3151
// // toolbar should replace the draft with one bound to the

// agent_panel.rs:3152
// // newly-selected agent. When the draft is parked in its slot

// agent_panel.rs:3153
// // while the user is viewing a real thread, `selected_agent`

// agent_panel.rs:3154
// // reflects that real thread's agent and must not be allowed

// agent_panel.rs:3155
// // to silently rebuild the draft.

// agent_panel.rs:3170
// // Clean up the old empty draft's metadata so it doesn't

// agent_panel.rs:3171
// // linger as a ghost entry in the sidebar.

// agent_panel.rs:3237
// /// Sets up an editor observation on the active view that reclaims

// agent_panel.rs:3238
// /// it as ephemeral when the editor becomes empty. Only activates

// agent_panel.rs:3239
// /// for non-ephemeral draft threads.

// agent_panel.rs:3333
// /// Moves a conversation view into the ephemeral `draft_thread` slot,

// agent_panel.rs:3334
// /// cleaning up any previous ephemeral draft and deleting the thread's

// agent_panel.rs:3335
// /// metadata so it no longer appears in the sidebar.

// agent_panel.rs:3356
// /// Creates a new retained thread and inserts it into the sidebar without

// agent_panel.rs:3357
// /// switching the active view to it. Used by the `create_thread` agent tool,

// agent_panel.rs:3358
// /// which passes an initial prompt, and optionally an agent and model

// agent_panel.rs:3359
// /// override.

// agent_panel.rs:3374
// // If the caller explicitly overrode the agent (e.g., the `create_thread`

// agent_panel.rs:3375
// // tool wants to spawn a sibling thread using a specific agent), we

// agent_panel.rs:3376
// // shouldn't let that change the panel's selected_agent or the

// agent_panel.rs:3377
// // last-used-agent preference. Snapshot and restore both.

// agent_panel.rs:3408
// /// Drops a thread — retained or the active ephemeral draft — from

// agent_panel.rs:3409
// /// the panel and deletes its metadata row. Used by the sidebar when

// agent_panel.rs:3410
// /// the user dismisses a parked draft.

// agent_panel.rs:3446
// // Activating another view must not retain the thread that was explicitly removed

// agent_panel.rs:3630
// // The native thread store has no title for threads whose title was

// agent_panel.rs:3631
// // never generated, e.g. with `auto_generate_thread_titles` off.

// agent_panel.rs:4313
// // Update metadata store so threads' path lists stay in sync with

// agent_panel.rs:4314
// // the project's current worktrees. Without this, threads saved

// agent_panel.rs:4315
// // before a worktree was added would have stale paths and not

// agent_panel.rs:4316
// // appear under the correct sidebar group.

// agent_panel.rs:4555
// // If the draft was the active thread, it has now been

// agent_panel.rs:4556
// // promoted to a real thread. Clear the ephemeral

// agent_panel.rs:4557
// // pointer; the ConversationView itself stays put as

// agent_panel.rs:4558
// // the active base view.

// agent_panel.rs:4619
// // Check if the active view already holds this thread.

// agent_panel.rs:4627
// // Check if the thread is already in memory — either as the

// agent_panel.rs:4628
// // ephemeral draft pointer or in retained_threads. Either way we

// agent_panel.rs:4629
// // can just reactivate without touching storage.

// agent_panel.rs:4654
// // Not in memory. Build a fresh ConversationView. For drafts we

// agent_panel.rs:4655
// // also seed the message editor with any prompt text the user had

// agent_panel.rs:4656
// // typed before closing the window (persisted in the scoped kvp

// agent_panel.rs:4657
// // draft-prompt store).

// agent_panel.rs:4666
// // Callers such as thread mentions pass a title captured when they were

// agent_panel.rs:4667
// // created, which can be stale or the default title. Restoring that on

// agent_panel.rs:4668
// // load would overwrite the title this thread last showed.

// agent_panel.rs:4723
// /// Legacy entry that resumes a thread by raw ACP session id when no

// agent_panel.rs:4724
// /// local [`ThreadMetadata`] row exists yet (share-link imports and

// agent_panel.rs:4725
// /// clipboard imports).

// agent_panel.rs:4726
// ///

// agent_panel.rs:4727
// /// TODO(legacy-session-id): migrate remaining callers (share-link

// agent_panel.rs:4728
// /// handler, clipboard import) to mint a [`ThreadId`] + seed metadata

// agent_panel.rs:4729
// /// so they can route through [`create_agent_thread_with_server`] and

// agent_panel.rs:4730
// /// this entry can be deleted.

// agent_panel.rs:4826
// // Try installing the host eagerly as well, in case the connection is

// agent_panel.rs:4827
// // already established by the time the observe fires.

// agent_panel.rs:4831
// // The native thread is constructed asynchronously after the

// agent_panel.rs:4832
// // connection establishes. Wait for the first `RootThreadUpdated`

// agent_panel.rs:4833
// // event that yields a native thread, then apply the override once.

// agent_panel.rs:4880
// /// Whether the active view is in the **ephemeral** new-draft slot

// agent_panel.rs:4892
// /// Whether the active thread is any kind of draft
