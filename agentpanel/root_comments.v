// SPDX-License-Identifier: GPL-3.0-or-later
module agentpanel

// Exact source comment ledger. The translated logic is in the adjacent V files.

// agent_panel.rs:177
// // Unfortunately, both Cursor cli + grok

// agent_panel.rs:269
// /// Reads the most recently used agent across all workspaces. Used as a fallback

// agent_panel.rs:270
// /// when opening a workspace that has no per-workspace agent preference yet.

// agent_panel.rs:340
// // The global rules are on this machine, and `open_abs_path` would look for

// agent_panel.rs:341
// // them on the project's machine, so show them read-only.

// agent_panel.rs:344
// // A local project opens the missing file so it can be created, but a

// agent_panel.rs:345
// // read-only buffer can't create it.

// agent_panel.rs:422
// /// Migration: reads the original single-panel format stored under the

// agent_panel.rs:423
// /// `"agent_panel"` KVP key before per-workspace keying was introduced.

// agent_panel.rs:461
// /// For drafts this is `None`; use `thread_id` to address them instead.

// agent_panel.rs:463
// /// Optional for back-compat with older serialized payloads that only carried `session_id`.

// agent_panel.rs:791
// // Resolve mentions against the cwd: live cwd, else spawn dir.

// agent_panel.rs:864
// // Trailing space so the mention doesn't fuse with the next input.

// agent_panel.rs:872
// /// Path for a terminal mention: relative to the terminal cwd if possible, else absolute.

// agent_panel.rs:1022
// /// Used for `dev: show thread metadata` action

// agent_panel.rs:1040
// /// Optional parameters for `AgentPanel::create_thread_with_options`. All

// agent_panel.rs:1041
// /// fields default to the panel's current selection so the agent tool only

// agent_panel.rs:1042
// /// needs to override what it actually cares about.

// agent_panel.rs:1045
// /// Title to assign to the new thread up front.

// agent_panel.rs:1047
// /// Initial content to populate in the thread (optionally auto-submitted).

// agent_panel.rs:1049
// /// Agent to use. Defaults to the panel's selected agent.

// agent_panel.rs:1051
// /// Model override, as `provider/model-id`. Only applied when the thread

// agent_panel.rs:1052
// /// uses the native Zed agent.

// agent_panel.rs:1054
// /// Working directories to attach to the new thread (e.g., the path of a

// agent_panel.rs:1055
// /// freshly-created sibling worktree). When `None`, the thread inherits

// agent_panel.rs:1056
// /// the project's default path list.

// agent_panel.rs:1227
// /// Workspace id is used as a database key

// agent_panel.rs:1304
// // The active view may be in `Loading` or `LoadError` — for

// agent_panel.rs:1305
// // example, while a restored thread is waiting for a custom

// agent_panel.rs:1306
// // agent to finish registering. Without this fallback, a

// agent_panel.rs:1307
// // stray `serialize()` triggered during that window would

// agent_panel.rs:1308
// // write `session_id=None` and wipe the restored session

// agent_panel.rs:1486
// // Collab workspaces only support NativeAgent; clamp any

// agent_panel.rs:1487
// // non-native choice so `set_active` can't bypass the

// agent_panel.rs:1488
// // collab guard in `external_thread`.

// agent_panel.rs:1505
// // The thread being restored may have been bound to an

// agent_panel.rs:1506
// // agent different from the panel's last selected one

// agent_panel.rs:1507
// // (e.g. a draft created while a different agent was

// agent_panel.rs:1508
// // active). When restoring a thread, prefer its agent

// agent_panel.rs:1509
// // so the draft survives reload bound to the right

// agent_panel.rs:1510
// // backend; otherwise fall back to the serialized

// agent_panel.rs:1511
// // selection, then the global last-used agent.

// agent_panel.rs:1512
// // Keep a session's agent so users can resume it after reinstalling the agent.

// agent_panel.rs:1603
// // Subscribe to extension events to sync agent servers when extensions change

// agent_panel.rs:4899
// /// Apply a `provider/model-id` model override to a freshly-created native thread.

// agent_panel.rs:4900
// /// Best-effort: logs an error and leaves the default model in place if the

// agent_panel.rs:4901
// /// string can't be parsed or the model isn't registered.

// agent_panel.rs:4937
// /// Bridges agent-side `SiblingThreadHost` calls to `AgentPanel`. Constructed

// agent_panel.rs:4938
// /// and installed on a `NativeAgent` by the agent panel when a native-agent

// agent_panel.rs:4939
// /// thread is created.

// agent_panel.rs:4964
// // Reject unknown agent ids up front so the model gets a

// agent_panel.rs:4965
// // structured error pointing at `list_agents_and_models`,

// agent_panel.rs:4966
// // rather than a thread that silently fails to launch in

// agent_panel.rs:4967
// // the user's sidebar.

// agent_panel.rs:5005
// // If the caller asked for a fresh worktree, open a new workspace

// agent_panel.rs:5006
// // backed by a linked git worktree of each git repo in the parent

// agent_panel.rs:5007
// // project — the same flow the user gets when they pick "Create

// agent_panel.rs:5008
// // worktree" from the worktree picker. The sibling thread is then

// agent_panel.rs:5009
// // created inside the new workspace's agent panel, so it lives

// agent_panel.rs:5010
// // alongside any threads the user would create there manually.

// agent_panel.rs:5017
// // The branch target follows the existing UI semantics: when

// agent_panel.rs:5018
// // `base_ref` is set, treat it as the ref to base off of

// agent_panel.rs:5019
// // (resolved like `git switch --detach <ref>`); otherwise base

// agent_panel.rs:5020
// // off the current HEAD. Either way the new worktrees are in

// agent_panel.rs:5021
// // detached HEAD state — the agent can attach to a branch via

// agent_panel.rs:5022
// // git afterwards.

// agent_panel.rs:5043
// // The creation flow tells us when the project had multiple

// agent_panel.rs:5044
// // worktrees of the same underlying repo, which it consolidates

// agent_panel.rs:5045
// // into one new worktree — flag it so the calling agent knows

// agent_panel.rs:5046
// // the result may not reflect every source worktree's state.

// agent_panel.rs:5056
// // Locate the agent panel on the new workspace. We rely on

// agent_panel.rs:5057
// // the panel having registered by the time

// agent_panel.rs:5058
// // `create_worktree_workspace` returns — `open_worktree_workspace`

// agent_panel.rs:5059
// // explicitly awaits `take_panels_task` and the initial scan.

// agent_panel.rs:5068
// // Both the source panel and any newly-opened worktree workspace

// agent_panel.rs:5069
// // live in the same OS window (the new workspace is a tab on the

// agent_panel.rs:5070
// // existing MultiWorkspace), so the original window handle is

// agent_panel.rs:5071
// // still the right context for the `create_thread_with_options`

// agent_panel.rs:5072
// // call regardless of which panel ends up the target.

// agent_panel.rs:5075
// // We deliberately don't wait for the new thread's session to

// agent_panel.rs:5076
// // become available here: there are currently no agent tools that

// agent_panel.rs:5077
// // operate on sibling threads by session ID, so requiring one would

// agent_panel.rs:5078
// // just introduce a race for no benefit.

// agent_panel.rs:5122
// // External agents pick their own models dynamically; we don't

// agent_panel.rs:5123
// // try to enumerate them ahead of time.

// agent_panel.rs:6850
// /// Drops a thread's `ConversationView` from `retained_threads` without

// agent_panel.rs:6851
// /// deleting its metadata or kvp state. Simulates the post-restart

// agent_panel.rs:6856
// /// Opens an external thread using an arbitrary AgentServer.

// agent_panel.rs:6857
// ///

// agent_panel.rs:6858
// /// This is a test-only helper that allows visual tests and integration tests

// agent_panel.rs:6859
// /// to inject a stub server without modifying production code paths.

// agent_panel.rs:6860
// /// Not compiled into production builds.

// agent_panel.rs:6886
// /// Opens a restored external thread with an arbitrary AgentServer and

// agent_panel.rs:6887
// /// a specific `resume_session_id` — as if we just restored from the KVP.

// agent_panel.rs:6888
// ///

// agent_panel.rs:6889
// /// Test-only helper. Not compiled into production builds.

// agent_panel.rs:6901
// // The panel addresses threads by `ThreadId` after the draft work;

// agent_panel.rs:6902
// // map the test-provided `session_id` back through the metadata

// agent_panel.rs:6903
// // store so this helper still resumes the right thread.

// agent_panel.rs:6926
// /// Returns the currently active thread view, if any.

// agent_panel.rs:6927
// ///

// agent_panel.rs:6928
// /// This is a test-only accessor that exposes the private `active_thread_view()`

// agent_panel.rs:6929
// /// method for test assertions. Not compiled into production builds.

// agent_panel.rs:6934
// /// Creates a draft thread using a stub server and sets it as the active view.
