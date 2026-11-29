// SPDX-License-Identifier: GPL-3.0-or-later
module nativeagent

// Complete indexed production-source comment ledger for agent.rs.
// Adapted ownership and continuation explanations also accompany the V logic.

// agent.rs:155
// /// Emitted whenever the set of skill loading issues for a project changes.

// agent.rs:156
// /// The `issues` field is the full replacement list; subscribers should treat

// agent.rs:157
// /// it as a snapshot rather than appending. An empty `issues` list means all

// agent.rs:158
// /// previously-reported issues have been resolved.

// agent.rs:191
// /// Returns the set of MCP prompt names that must be server-qualified

// agent.rs:192
// /// (`/<server>.<name>`) to stay unambiguous in the slash-command popup: names

// agent.rs:193
// /// shared by more than one MCP prompt, or names colliding with a reserved

// agent.rs:194
// /// built-in command (e.g. `/compact`). A built-in always wins an unqualified

// agent.rs:195
// /// invocation, so colliding MCP prompts are only reachable when prefixed.

// agent.rs:221
// /// A thread snapshot captured for persistence. Building it clones the thread's

// agent.rs:222
// /// messages (cheap `Arc` clones) so the background save can serialize without

// agent.rs:223
// /// racing the foreground mutation of the live thread.

// agent.rs:229
// /// Holds both the internal Thread and the AcpThread for a session

// agent.rs:231
// /// The internal thread that processes messages

// agent.rs:233
// /// The ACP thread that handles protocol communication

// agent.rs:238
// /// Latest snapshot to persist. Overwritten in place on every save request;

// agent.rs:239
// /// the single save worker drains it, coalescing bursts into one write.

// agent.rs:292
// // Skill scope qualifiers (`/:<name>` and

// agent.rs:293
// // `/<worktree>:<name>`) use a colon separator that can't

// agent.rs:294
// // collide with MCP's `/<server>.<name>` grammar. The popup

// agent.rs:295
// // inserts a qualified form for every skill so picking the

// agent.rs:296
// // global row unambiguously runs the global skill even when

// agent.rs:297
// // a same-named project-local one exists.

// agent.rs:309
// // MCP prompts and skills both register slash commands. MCP

// agent.rs:310
// // prompts are checked first — if a user has both an MCP prompt

// agent.rs:311
// // and a skill with the same name, the MCP prompt wins (matching

// agent.rs:312
// // the order they appear in the catalog).

// agent.rs:341
// // Unqualified skill match (`/skill-name` with no scope

// agent.rs:342
// // prefix and no MCP server prefix). Slash commands work

// agent.rs:343
// // for *all* skills regardless of `disable_model_invocation`

// agent.rs:344
// // — that flag only hides the skill from the model's catalog.

// agent.rs:345
// // The user explicitly typed the name, so they get to invoke

// agent.rs:346
// // it.

// agent.rs:347
// //

// agent.rs:348
// // Inlined rather than calling `apply_skill_overrides` so

// agent.rs:349
// // we don't clone the entire skill list on every prompt

// agent.rs:350
// // (including prompts like `/help` that aren't skills at

// agent.rs:351
// // all). The resolution rule matches the override-applied

// agent.rs:352
// // view: among skills with the matching name, pick the one

// agent.rs:353
// // with the highest source precedence, so the slash command

// agent.rs:354
// // picks the same entry the model sees in its catalog.

// agent.rs:355
// // Ties (e.g. two project-local skills from different

// agent.rs:356
// // worktrees) resolve to the first in iteration order to

// agent.rs:357
// // match `apply_skill_overrides`.

// agent.rs:401
// // Streaming notifies the thread once per chunk, but `to_db` doesn't

// agent.rs:402
// // include the streaming message, so those notifies have nothing new to save.

// agent.rs:418
// /// Access language model by ID

// agent.rs:420
// /// Cached list for returning language model information

// agent.rs:524
// /// Implemented by the UI layer to provide the ability for agent tools to create

// agent.rs:525
// /// sibling threads that appear in the agent panel.

// agent.rs:526
// ///

// agent.rs:527
// /// `agent_ui::AgentPanel` installs an implementation of this trait on the

// agent.rs:528
// /// `NativeAgent` when it sets up a connection. Tools in a native-agent thread

// agent.rs:529
// /// then discover and use the host via `NativeThreadEnvironment`. The UI side

// agent.rs:530
// /// is responsible for keeping the installed host current; a host whose

// agent.rs:531
// /// backing UI has been torn down will fail its first request with a clear

// agent.rs:532
// /// error rather than being detected up front.

// agent.rs:544
// /// Session ID -> Session mapping

// agent.rs:548
// /// Project-specific state keyed by project EntityId

// agent.rs:550
// /// Shared templates for all threads

// agent.rs:552
// /// Cached model information

// agent.rs:554
// /// Handler installed by the UI for `create_thread` / `list_agents_and_models` tools.

// agent.rs:558
// /// Tracks the lifecycle of global skills directory observation. We

// agent.rs:559
// /// don't eagerly watch (or even check for) `~/.agents/skills/` at

// agent.rs:560
// /// startup; users who never engage with the agent panel pay zero

// agent.rs:561
// /// filesystem cost. The watch is kicked off lazily by

// agent.rs:562
// /// [`Self::ensure_skills_scan_started`], which is called from the

// agent.rs:563
// /// three agent-panel interaction points: input box focus, slash

// agent.rs:564
// /// autocomplete, and conversation submit.

// agent.rs:570
// /// No scan or watch is active. A user-interaction trigger will kick

// agent.rs:571
// /// off a fresh scan.

// agent.rs:574
// /// A one-shot scan task is in flight. It checks whether

// agent.rs:575
// /// `~/.agents/skills/` exists; if so, transitions to `Watching`,

// agent.rs:576
// /// otherwise back to `Idle`.

// agent.rs:578
// /// A watch task is observing `~/.agents/skills/`. It transitions

// agent.rs:579
// /// back to `Idle` if the watched directory itself is removed.

// agent.rs:712
// // Flush thread content on quit so an in-flight async save

// agent.rs:713
// // can't leave a thread orphaned ("no thread found with ID").

// agent.rs:715
// // A project can be here without a session, so closing sessions

// agent.rs:716
// // doesn't remove every project's skills from the index.

// agent.rs:744
// /// Kicks off a one-time scan of the global skills directory if one

// agent.rs:745
// /// isn't already in progress and a watch isn't already active.

// agent.rs:746
// ///

// agent.rs:747
// /// Idempotent and cheap: returns immediately if a scan or watch is

// agent.rs:748
// /// already running. The expected callers are user-interaction events

// agent.rs:749
// /// from the agent panel (input focus, slash autocomplete, conversation

// agent.rs:750
// /// submit); firing this from any of them is equivalent and safe to

// agent.rs:751
// /// repeat.

// agent.rs:752
// ///

// agent.rs:753
// /// The scan itself runs detached on the foreground executor. If

// agent.rs:754
// /// `~/.agents/skills/` exists it transitions state to

// agent.rs:755
// /// [`SkillsState::Watching`] and starts a recursive watch;

// agent.rs:756
// /// otherwise it transitions back to [`SkillsState::Idle`] so the

// agent.rs:757
// /// next trigger retries (covering the case where the user creates

// agent.rs:758
// /// the directory after the first scan).

// agent.rs:769
// /// Remote projects get their global skills from the remote server instead.

// agent.rs:781
// // Skills directory doesn't exist; revert state so the next

// agent.rs:782
// // user trigger retries.

// agent.rs:789
// // Skills directory exists. Start a watch and trigger a refresh

// agent.rs:790
// // of every project's context so the freshly-discovered skills

// agent.rs:791
// // get loaded.

// agent.rs:818
// // Drop back to Idle so the next user trigger retries the scan

// agent.rs:819
// // and rediscovers the directory if it's recreated.

// agent.rs:878
// // A native subagent's title is the label its parent gave it.

// agent.rs:928
// // The resolver closure reads `state.skills` at invocation

// agent.rs:929
// // time, so skills added or removed by the SKILL.md watcher

// agent.rs:930
// // after the thread is constructed are still visible to the

// agent.rs:931
// // model — without this, the catalog and tool would drift out

// agent.rs:932
// // of sync until the session was reopened.

// agent.rs:1075
// // When the user trusts a worktree (or revokes trust), project-local

// agent.rs:1076
// // skills become eligible (or ineligible) for loading. Trigger a

// agent.rs:1077
// // refresh so the catalog and slash-command list update without a

// agent.rs:1078
// // restart. This is unconditional — a `Trusted` event for any

// agent.rs:1079
// // worktree under any project is cheap to handle and keeps the

// agent.rs:1080
// // logic straightforward.

// agent.rs:1153
// // Only emit SkillLoadingIssuesUpdated when the issue list

// agent.rs:1154
// // actually changed. Refreshes happen frequently (prompt-store

// agent.rs:1155
// // updates, rules-file edits, worktree events, trust-state

// agent.rs:1156
// // changes), and re-emitting an unchanged list causes the UI

// agent.rs:1157
// // to redisplay issues the user has already dismissed.

// agent.rs:1158
// // Transitions from non-empty to empty still count as a change,

// agent.rs:1159
// // so subscribers continue to receive an empty list to clear

// agent.rs:1160
// // previously-displayed issues when they get resolved.

// agent.rs:1170
// // Only push the new `ProjectContext` through if it

// agent.rs:1171
// // differs from the current one. The system prompt is

// agent.rs:1172
// // re-rendered from this on every turn, so an unchanged

// agent.rs:1173
// // `ProjectContext` means a byte-identical system prompt

// agent.rs:1174
// // and a continued hit on the model API's prompt cache.

// agent.rs:1175
// // Refreshes fire on many events that don't actually

// agent.rs:1176
// // change what the model sees (e.g. a SKILL.md body edit

// agent.rs:1177
// // that leaves the catalog — name, description, location

// agent.rs:1178
// // — untouched), so this check matters in practice.

// agent.rs:1194
// // Skills appear in the slash-command list, so a change in

// agent.rs:1195
// // the loaded skills needs to be pushed out to active sessions.

// agent.rs:1196
// // This runs unconditionally because MCP prompts (also part of

// agent.rs:1197
// // the available commands) can change without affecting the

// agent.rs:1198
// // skill error list.

// agent.rs:1220
// // Load global skills

// agent.rs:1236
// // Load project-local skills, but only from worktrees the user has

// agent.rs:1237
// // trusted. Skills in `.agents/skills/` ship with the project; a

// agent.rs:1238
// // freshly cloned untrusted repo can carry hostile descriptions or

// agent.rs:1239
// // bodies, so we keep them out of the catalog and the slash-command

// agent.rs:1240
// // list until trust is granted. The subscription in

// agent.rs:1241
// // `register_project_with_initial_context` triggers a context

// agent.rs:1242
// // refresh when a worktree's trust state changes, so newly trusted

// agent.rs:1243
// // worktrees pick up their skills without restarting.

// agent.rs:1356
// // TODO: show error message

// agent.rs:1357
// // if let Some(rules_error) = rules_error {

// agent.rs:1358
// //     this.update(cx, |_, cx| cx.emit(rules_error)).ok();

// agent.rs:1359
// // }

// agent.rs:1364
// // Load and combine skills. `combine_skills` deliberately

// agent.rs:1365
// // does NOT deduplicate — the autocomplete popup needs to

// agent.rs:1366
// // see every entry so users can disambiguate same-named

// agent.rs:1367
// // global vs. project-local skills via the source label.

// agent.rs:1368
// // Project-overrides-global is applied below, only for the

// agent.rs:1369
// // model-facing catalog.

// agent.rs:1387
// // Apply project-overrides-global before catalog selection

// agent.rs:1388
// // so the model sees at most one entry per name. The full

// agent.rs:1389
// // `skills` list is still stored on `ProjectState` and used

// agent.rs:1390
// // by the autocomplete popup.

// agent.rs:1393
// // Enforce the catalog size budget here so that skills which

// agent.rs:1394
// // don't fit produce an issue in the UI rather than being

// agent.rs:1395
// // silently swallowed by ProjectContext.

// agent.rs:1461
// // Note that Cline supports `.clinerules` being a directory, but that is not currently

// agent.rs:1462
// // supported. This doesn't seem to occur often in GitHub repositories.

// agent.rs:1478
// // Build a string from the rope on a background thread.

// agent.rs:1543
// // Only visible worktrees change these paths. Opening a file outside

// agent.rs:1544
// // the project adds and removes an invisible worktree, which the

// agent.rs:1545
// // context doesn't include.

// agent.rs:1690
// // Each workspace has its own agent, so one with only remote projects

// agent.rs:1691
// // leaves this machine's global skills to the others.

// agent.rs:1734
// // Reserve the built-in command name so a same-named MCP prompt is

// agent.rs:1735
// // force-prefixed (`/<server>.compact`) and stays reachable: an

// agent.rs:1736
// // unqualified `/compact` always routes to the native command.

// agent.rs:1768
// // skip >1 argument commands since we don't support them yet

// agent.rs:2044
// /// Builds everything needed to persist a session's thread content,

// agent.rs:2045
// /// capturing the current draft prompt from the ACP thread. Returns `None`

// agent.rs:2046
// /// if the thread is empty or its project state is gone.

// agent.rs:2073
// /// Commits every non-empty thread's content on shutdown so the async

// agent.rs:2074
// /// `save_thread` losing the race can't leave metadata without content.

// agent.rs:2091
// // All quit observers share `gpui::SHUTDOWN_TIMEOUT`, so run the

// agent.rs:2092
// // saves concurrently instead of one at a time.

// agent.rs:2231
// // Resume if MCP prompt did not end with a user message

// agent.rs:2249
// /// Run a summary-based context compaction in response to the built-in

// agent.rs:2250
// /// `/compact` slash command.

// agent.rs:2285
// /// Activate a skill in response to a `/skill-name` slash command. The

// agent.rs:2286
// /// skill body is wrapped in the same `<skill_content>` envelope the

// agent.rs:2287
// /// model-driven `skill` tool uses, so the conversation looks the same

// agent.rs:2288
// /// regardless of who initiated the load. Any text the user typed after

// agent.rs:2289
// /// the command on the same line — plus any additional content blocks

// agent.rs:2290
// /// they attached (file mentions, etc.) — is appended to the same user

// agent.rs:2291
// /// message after the skill envelope, so the model sees the skill

// agent.rs:2292
// /// instructions followed by the user's request.

// agent.rs:2326
// // Build the model-context message: skill envelope first, then

// agent.rs:2327
// // anything the user wrote after the slash command. The first

// agent.rs:2328
// // text block has its leading `/cmd` stripped so the literal

// agent.rs:2329
// // command name isn't echoed into the model's context, but any

// agent.rs:2330
// // text the user typed after it on the same line is preserved

// agent.rs:2331
// // verbatim and appended after the envelope.

// agent.rs:2332
// //

// agent.rs:2333
// // Read the body on demand here — bodies live on disk between

// agent.rs:2334
// // materializations to keep memory cost O(total frontmatter)

// agent.rs:2335
// // rather than O(total file size).

// agent.rs:2359
// // UI: show the rendered envelope as a sibling user message so

// agent.rs:2360
// // the user can see what context was loaded for the skill. The

// agent.rs:2361
// // user's own typed message is already rendered by the normal

// agent.rs:2362
// // prompt flow, so we don't push it to the UI again here.

// agent.rs:2374
// // Model context: a single user message containing the skill

// agent.rs:2375
// // envelope followed by the user's appended content.

// agent.rs:2403
// /// Wrapper struct that implements the AgentConnection trait

// agent.rs:2416
// /// Forwards to [`NativeAgent::ensure_skills_scan_started`]. The

// agent.rs:2417
// /// agent panel calls this from its three user-interaction trigger

// agent.rs:2418
// /// points (input box focus, slash-autocomplete invocation, and

// agent.rs:2419
// /// conversation submit) so that the skills directory is observed

// agent.rs:2420
// /// only when the user is actually engaging with the panel.

// agent.rs:2496
// // Subscribe before spawning so cancellation also fences receipts that

// agent.rs:2497
// // have not yet been polled. A later submission gets a fresh subscription.

// agent.rs:2511
// // Recheck after each wait: another queued submission may have accepted

// agent.rs:2512
// // a successor while this one was waiting for the previous driver.

// agent.rs:2583
// // The receipt needs a retained rewind target, but a command

// agent.rs:2584
// // must not enter provider history until preparation succeeds.

// agent.rs:2689
// // Tools may ignore cancellation. Their native cleanup must not

// agent.rs:2690
// // delay the bridge's Stop event or the next accepted prompt.

// agent.rs:2693
// // Drain cancellation updates (including compaction terminalization)

// agent.rs:2694
// // before publishing Idle or allowing another submission to insert.

// agent.rs:2753
// // Save a subagent's outcome on its thread too, so reopening it shows the latest

// agent.rs:2754
// // run, including a retry from the subagent's own view. When the parent's tool

// agent.rs:2755
// // call drives the run, `NativeSubagentHandle::send` replaces this with its verdict.

// agent.rs:2807
// // Handle response stream and forward to session.acp_thread

// agent.rs:2904
// // Resolve the tool's pending request so it

// agent.rs:2905
// // doesn't hang waiting on a form that will

// agent.rs:2906
// // never render.

// agent.rs:2968
// /// MCP server prefix from `/<server>.<prompt>` syntax. Mutually

// agent.rs:2969
// /// exclusive with `skill_scope` — the two grammars use different

// agent.rs:2970
// /// delimiters (`.` for MCP, `:` for skill scopes) so they can't

// agent.rs:2971
// /// collide.

// agent.rs:2973
// /// Skill scope qualifier from `/<scope>:<name>` syntax, where

// agent.rs:2974
// /// `<scope>` is either the literal `global` or a worktree root

// agent.rs:2975
// /// name. The `:` separator namespaces these against MCP server

// agent.rs:2976
// /// prefixes (which use `.`) so an MCP server literally named

// agent.rs:2977
// /// `global` or named after a worktree still parses unambiguously.

// agent.rs:2998
// // Skill scope qualifier: `/<scope>:<name>`. Checked before the

// agent.rs:2999
// // MCP `.` grammar because `:` and `.` are different delimiters

// agent.rs:3000
// // — the two namespaces can't collide. Skill names are

// agent.rs:3001
// // restricted to `[a-z0-9-]+` (no colons), so the LAST `:` is

// agent.rs:3002
// // always the scope/name boundary; using `rsplit_once` lets

// agent.rs:3003
// // scope labels (e.g. a worktree root name) themselves contain

// agent.rs:3004
// // colons without breaking the parse.

// agent.rs:3005
// //

// agent.rs:3006
// // An empty scope (`/:<name>`) is the qualified form for a

// agent.rs:3007
// // global skill — see `SkillSource::scope_prefix`. The name

// agent.rs:3008
// // must be non-empty for the colon to be meaningful.

// agent.rs:3038
// /// Strip a leading `/cmd` slash command from the start of a text block,

// agent.rs:3039
// /// returning whatever text comes after it. Mirrors the parsing in

// agent.rs:3040
// /// [`Command::parse`]: leading whitespace is ignored when locating the `/`,

// agent.rs:3041
// /// then everything up to (and including) the first whitespace inside the

// agent.rs:3042
// /// stripped text is dropped. The remainder is preserved verbatim — including

// agent.rs:3043
// /// any embedded newlines — because users may format their continuation

// agent.rs:3044
// /// intentionally.

// agent.rs:3045
// ///

// agent.rs:3046
// /// If the input doesn't begin with `/`, it is returned unchanged so callers

// agent.rs:3047
// /// degrade gracefully rather than silently mangling unrelated text.

// agent.rs:3346
// // No auth for in-process

// agent.rs:3636
// // An MCP prompt, skill, or compaction may still be preparing before

// agent.rs:3637
// // the model turn starts, so cancel it before truncating.

// agent.rs:3800
// // On Seatbelt-style sandboxes (macOS) there's no tmpfs overlay, so to

// agent.rs:3801
// // give the command a writable temp area we point `$TMPDIR`/`$TMP`/

// agent.rs:3802
// // `$TEMP` at a per-thread directory inside the sandbox's writable

// agent.rs:3803
// // scope. Doing this even when sandboxing is disabled keeps `$TMPDIR`

// agent.rs:3804
// // stable so the model can't infer sandbox state from it.

// agent.rs:3805
// //

// agent.rs:3806
// // Only do this for local projects. For remote projects the temp

// agent.rs:3807
// // directory would be created on the client, but the terminal runs on

// agent.rs:3808
// // the remote host, so pointing `$TMPDIR` (and the sandbox writable

// agent.rs:3809
// // scope) at a client-side path would leak client environment into the

// agent.rs:3810
// // remote terminal and reference a directory that doesn't exist there.

// agent.rs:3811
// //

// agent.rs:3812
// // Linux and Windows are excluded: the bwrap sandbox on Linux mounts a

// agent.rs:3813
// // fresh, writable `tmpfs` over `/tmp`, and the Windows sandbox gives

// agent.rs:3814
// // each command its own writable `%TEMP%`, so the environment looks like

// agent.rs:3815
// // a normal filesystem with no special `$TMPDIR` (which would only make

// agent.rs:3816
// // the sandbox more obviously Zed-specific).

// agent.rs:3832
// // Canonicalize so the path matches what the sandbox

// agent.rs:3833
// // resolves symlinks to (e.g. `/var` -> `/private/var` on

// agent.rs:3834
// // macOS). `$TMPDIR` and the writable-scope entry below must

// agent.rs:3835
// // agree, and they must agree with the path the kernel

// agent.rs:3836
// // actually checks.

// agent.rs:3844
// // The command's `$TMPDIR` must live inside the sandbox's

// agent.rs:3845
// // writable scope. The per-thread temp directory is owned

// agent.rs:3846
// // here (not in the terminal tool that assembles the rest

// agent.rs:3847
// // of the writable set), so add it whenever the command is

// agent.rs:3848
// // sandboxed.

// agent.rs:4033
// // Let the run report its own idle state first, so this run's outcome

// agent.rs:4034
// // reported below comes after it.

// agent.rs:4103
// // The run's own idle state only says how the model stopped. Report the verdict

// agent.rs:4104
// // the parent's tool call gets, so the subagent's cards agree with it.

// agent.rs:4189
// /// Build the catalog the model sees in its system prompt: filter out hidden

// agent.rs:4190
// /// (`disable_model_invocation`) skills, then drop the rest if they would push

// agent.rs:4191
// /// the catalog past the description budget.

// agent.rs:4192
// ///

// agent.rs:4193
// /// Returns `SkillSummary` values rather than full `Skill`s so that the

// agent.rs:4194
// /// (potentially ~100KB) skill bodies aren't cloned just to be discarded by

// agent.rs:4195
// /// `ProjectContext::new`, which only needs the summary fields.

// agent.rs:4214
// // Once any model-invocable skill overflows the budget, stop

// agent.rs:4215
// // packing entirely so the cutoff is deterministic by sort order

// agent.rs:4216
// // rather than dependent on which skills happen to be small

// agent.rs:4217
// // enough to fit in the remaining space.

// agent.rs:4260
// /// Build a closure that, when called, reads the latest `state.skills`

// agent.rs:4261
// /// for the given project from the `NativeAgent` and applies

// agent.rs:4262
// /// project-overrides-global so the `SkillTool` resolves a name to the

// agent.rs:4263
// /// same entry the model sees in its catalog. Run at invocation time

// agent.rs:4264
// /// (not thread-build time) so skill changes after thread construction

// agent.rs:4265
// /// become visible without re-registering the tool.

// agent.rs:4314
// // Retries can retain skills after their worktree leaves the catalog.

// agent.rs:4350
// /// Collect successfully-loaded global and project-local skills into a

// agent.rs:4351
// /// single list, preserving every entry — even when two skills share a

// agent.rs:4352
// /// name. The autocomplete popup shows the full list with origin labels

// agent.rs:4353
// /// so users can tell same-named skills apart; override resolution

// agent.rs:4354
// /// (project-local wins over global) happens later via

// agent.rs:4355
// /// [`apply_skill_overrides`] at the boundaries where the model

// agent.rs:4356
// /// interacts with skills (system-prompt catalog, `SkillTool` lookup,

// agent.rs:4357
// /// slash-command invocation).

// agent.rs:4358
// ///

// agent.rs:4359
// /// Global versions of skills will be before the local versions

// agent.rs:4364
// // Built-in skills go first (lowest priority) so that global and

// agent.rs:4365
// // project-local skills with the same name shadow them.

// agent.rs:4378
// /// Emit a warning for each name collision between skills. Called once

// agent.rs:4379
// /// per skill load (not per query), so the log isn't spammed by repeated

// agent.rs:4380
// /// catalog rebuilds.

// agent.rs:4410
// /// Project-local skills override same-named global skills. Returns a

// agent.rs:4411
// /// new list with at most one entry per name. Two skills of the same

// agent.rs:4412
// /// source colliding (e.g. two globals or two project-locals) keep the

// agent.rs:4413
// /// first one to match the historical behavior.

// agent.rs:4414
// ///

// agent.rs:4415
// /// This is the projection of `state.skills` used by everything the

// agent.rs:4416
// /// model interacts with: the system-prompt catalog, the `SkillTool`'s

// agent.rs:4417
// /// name resolver, and slash-command invocation. The autocomplete popup

// agent.rs:4418
// /// deliberately does *not* go through this — it shows the full list so

// agent.rs:4419
// /// users can see what's shadowed.

// agent.rs:4422
// // Borrow names from the input slice so the dedup index doesn't

// agent.rs:4423
// // need to allocate a `String` per skill. The borrow is valid for

// agent.rs:4424
// // the body of the function because `skills` outlives `indices`.
