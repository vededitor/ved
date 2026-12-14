// SPDX-License-Identifier: GPL-3.0-or-later
module agentthread

// Complete indexed production-source comment ledger for thread.rs.
// Source-local logic and ownership/continuation adaptations are implemented in the other module files.

// thread.rs:L122:C001
// /// Auto-compaction is only available for models whose context window is at least

// thread.rs:L123:C002
// /// this large. For smaller models there isn't enough headroom for a compaction

// thread.rs:L124:C003
// /// pass to be worthwhile, so we leave the thread uncompacted and let the UI warn

// thread.rs:L125:C004
// /// the user instead.

// thread.rs:L128:C005
// // Using the heuristic that 1 token is about 4 bytes, keep the last 80K bytes of user-message content (~20k tokens).

// thread.rs:L131:C006
// /// Returned when a turn is attempted but no language model has been selected.

// thread.rs:L143:C007
// /// Context passed to a subagent thread for lifecycle management

// thread.rs:L146:C008
// /// ID of the parent thread

// thread.rs:L149:C009
// /// Current depth level (0 = root agent, 1 = first-level subagent, etc.)

// thread.rs:L152:C010
// /// How each run of this subagent ended, so its cards keep their outcomes after a reload.

// thread.rs:L157:C011
// /// How one run of a subagent ended.

// thread.rs:L160:C012
// /// The number of entries in the subagent's transcript when the run ended.

// thread.rs:L165:C013
// /// The ID of the user prompt that initiated a request.

// thread.rs:L166:C014
// ///

// thread.rs:L167:C015
// /// This equates to the user physically submitting a message to the model (e.g., by pressing the Enter key).

// thread.rs:L445:C016
// // Deprecated: keeps legacy rule mentions as context.

// thread.rs:L736:C017
// // Surprisingly, the API fails if we return an empty string here.

// thread.rs:L737:C018
// // It thinks we are sending a tool use without a tool result.

// thread.rs:L784:C019
// /// The session ID of this subagent thread

// thread.rs:L786:C020
// /// The current number of entries in the thread.

// thread.rs:L787:C021
// /// Useful for knowing where the next turn will begin

// thread.rs:L789:C022
// /// Runs a turn for a given message and returns both the response and the index of that output message.

// thread.rs:L821:C023
// /// Creates an independent sibling thread visible in the agent sidebar.

// thread.rs:L822:C024
// /// Unlike subagents, sibling threads are first-class threads that persist

// thread.rs:L823:C025
// /// and run in parallel without reporting results back to the parent.

// thread.rs:L836:C026
// /// Lists the agents and models available for use with `create_sibling_thread`.

// thread.rs:L845:C027
// /// A request to create a new sibling thread.

// thread.rs:L848:C028
// /// A short title for the new thread, shown in the sidebar.

// thread.rs:L850:C029
// /// The initial prompt to send to the new thread.

// thread.rs:L852:C030
// /// Optional agent ID to use. Defaults to the native Zed agent.

// thread.rs:L854:C031
// /// Optional model override, as `provider/model-id`.

// thread.rs:L855:C032
// /// Defaults to the user's configured default model for the agent.

// thread.rs:L857:C033
// /// Whether to create the thread in a new git worktree workspace.

// thread.rs:L859:C034
// /// Optional worktree directory name. When `None`, the UI generates a

// thread.rs:L860:C035
// /// random non-colliding name (matching the manual "Create worktree"

// thread.rs:L861:C036
// /// flow). Only relevant when `use_new_worktree` is true.

// thread.rs:L863:C037
// /// Git ref (branch, tag, or commit) to base the new worktree on.

// thread.rs:L864:C038
// /// Only relevant when `use_new_worktree` is true.

// thread.rs:L868:C039
// /// Information returned when a sibling thread is successfully created.

// thread.rs:L871:C040
// /// The title assigned to the thread.

// thread.rs:L873:C041
// /// The agent ID used for the thread.

// thread.rs:L875:C042
// /// The model ID used for the thread, if known.

// thread.rs:L877:C043
// /// An optional, non-fatal heads-up about the created thread that the

// thread.rs:L878:C044
// /// caller should relay or take into account (e.g., the project had an

// thread.rs:L879:C045
// /// unusual worktree layout that affected how the new worktree was set

// thread.rs:L880:C046
// /// up). Empty when nothing noteworthy happened.

// thread.rs:L884:C047
// /// A list of agents and, for each, the models available for use.

// thread.rs:L892:C048
// /// Identifier used when creating a thread.

// thread.rs:L894:C049
// /// Human-readable name shown in the UI.

// thread.rs:L896:C050
// /// Whether this is Zed's built-in native agent.

// thread.rs:L898:C051
// /// Models available for this agent. May be empty if models are not

// thread.rs:L899:C052
// /// enumerated up front (e.g., external agents that choose their own).

// thread.rs:L905:C053
// /// Identifier to pass as the `model` field when creating a thread.

// thread.rs:L906:C054
// /// For `spawn_agent`, use a model from the native Zed agent entry.

// thread.rs:L908:C055
// /// Human-readable name.

// thread.rs:L910:C056
// /// Whether this is the default model for the agent.

// thread.rs:L976:C057
// /// Builds the permission options for this tool context.

// thread.rs:L977:C058
// ///

// thread.rs:L978:C059
// /// This is the canonical source for permission option generation.

// thread.rs:L979:C060
// /// Tests should use this function rather than manually constructing options.

// thread.rs:L980:C061
// ///

// thread.rs:L981:C062
// /// # Shell Compatibility for Terminal Tool

// thread.rs:L982:C063
// ///

// thread.rs:L983:C064
// /// For the terminal tool, "Always allow" options are only shown when the user's

// thread.rs:L984:C065
// /// shell supports POSIX-like command chaining syntax (`&&`, `||`, `;`, `|`).

// thread.rs:L985:C066
// ///

// thread.rs:L986:C067
// /// **Why this matters:** When a user sets up an "always allow" pattern like `^cargo`,

// thread.rs:L987:C068
// /// we need to parse the command to extract all sub-commands and verify that EVERY

// thread.rs:L988:C069
// /// sub-command matches the pattern. Otherwise, an attacker could craft a command like

// thread.rs:L989:C070
// /// `cargo build && rm -rf /` that would bypass the security check.

// thread.rs:L990:C071
// ///

// thread.rs:L991:C072
// /// **Supported shells:** Posix (sh, bash, dash, zsh), Fish 3.0+, PowerShell 7+/Pwsh,

// thread.rs:L992:C073
// /// Cmd, Xonsh, Csh, Tcsh

// thread.rs:L993:C074
// ///

// thread.rs:L994:C075
// /// **Unsupported shells:** Nushell (uses `and`/`or` keywords), Elvish (uses `and`/`or`

// thread.rs:L995:C076
// /// keywords), Rc (Plan 9 shell - no `&&`/`||` operators)

// thread.rs:L996:C077
// ///

// thread.rs:L997:C078
// /// For unsupported shells, we hide the "Always allow" UI options entirely, and if

// thread.rs:L998:C079
// /// the user has `always_allow` rules configured in settings, `ToolPermissionDecision::from_input`

// thread.rs:L999:C080
// /// will return a `Deny` with an explanatory error message.

// thread.rs:L1021:C081
// // Skills always prompt, so offer only once-only allow/deny.

// thread.rs:L1037:C082
// // Check if the user's shell supports POSIX-like command chaining.

// thread.rs:L1038:C083
// // See the doc comment above for the full explanation of why this is needed.

// thread.rs:L1045:C084
// // For terminal commands with multiple pipeline commands, use DropdownWithPatterns

// thread.rs:L1046:C085
// // to let users individually select which command patterns to always allow.

// thread.rs:L1114:C086
// // Extract patterns from all input values. Only offer a pattern-specific

// thread.rs:L1115:C087
// // "always allow/deny" button when every value produces the same pattern.

// thread.rs:L1211:C088
// /// A request from a tool to elicit structured input from the user via a form.

// thread.rs:L1212:C089
// ///

// thread.rs:L1213:C090
// /// The scope (session id) is filled in by the connection layer when the request

// thread.rs:L1214:C091
// /// is handed to the [`AcpThread`], so tools only supply the form schema and the

// thread.rs:L1215:C092
// /// message to display.

// thread.rs:L1308:C093
// /// The parts of `to_db` that are worth saving while a message streams. Token

// thread.rs:L1309:C094
// /// usage and scroll position are left out because they can change on every

// thread.rs:L1310:C095
// /// streamed chunk or scroll, and some fields never change after creation.

// thread.rs:L1337:C096
// /// Remove only via `remove_messages_from`, which keeps `context_usage` in sync.

// thread.rs:L1339:C097
// // Message count cannot detect replacements in frozen history while a successor streams.

// thread.rs:L1342:C098
// /// Holds the task that handles agent interaction until the end of the turn.

// thread.rs:L1343:C099
// /// Survives across multiple requests as the model performs tool calls and

// thread.rs:L1344:C100
// /// we run tools, report their results.

// thread.rs:L1346:C101
// /// When set, the current turn ends at the next message boundary instead of

// thread.rs:L1347:C102
// /// running to completion. The UI sets this to deliver a "steering" queued

// thread.rs:L1348:C103
// /// message mid-task; by default queued messages wait for the turn to finish.

// thread.rs:L1353:C104
// /// Usage reported since the last summary. `request_token_usage` can't tell

// thread.rs:L1354:C105
// /// this apart from pre-summary usage within a turn.

// thread.rs:L1357:C106
// /// The per-field maximum usage snapshot already added to

// thread.rs:L1358:C107
// /// `cumulative_token_usage` for the in-flight completion request. Reset at

// thread.rs:L1359:C108
// /// the start of each request.

// thread.rs:L1365:C109
// /// Whether `profile_id` was downgraded to `minimal` at thread start because

// thread.rs:L1366:C110
// /// the workspace is restricted. Used purely to surface a warning in the UI.

// thread.rs:L1375:C111
// /// Nothing changed in a thread-only thread is saved as a default.

// thread.rs:L1381:C112
// /// If this is a subagent thread, contains context about the parent

// thread.rs:L1383:C113
// /// The user's unsent prompt text, persisted so it can be restored when reloading the thread.

// thread.rs:L1386:C114
// /// Weak references to running subagent threads for cancellation propagation

// thread.rs:L1390:C115
// /// Sandbox permissions the user approved "for the rest of the thread".

// thread.rs:L1391:C116
// /// Shared with each tool call's event stream so repeated requests for

// thread.rs:L1392:C117
// /// already-granted permissions skip the approval prompt.

// thread.rs:L1393:C118
// /// Never persisted — lives and dies with this thread.

// thread.rs:L1537:C119
// /// Copies runtime-mutable settings from the parent thread so that

// thread.rs:L1538:C120
// /// subagents start with the same configuration the user selected.

// thread.rs:L1539:C121
// /// Every property that `set_*` propagates to `running_subagents`

// thread.rs:L1540:C122
// /// should be inherited here as well.

// thread.rs:L1579:C123
// // Only used by Seatbelt-style sandboxes (macOS); Linux relies on bwrap's

// thread.rs:L1580:C124
// // tmpfs `/tmp` and Windows on the sandbox's own `%TEMP%`, so neither needs

// thread.rs:L1581:C125
// // a per-thread temp directory.

// thread.rs:L1670:C126
// // A tool call left only with the canceled sentinel produced nothing useful

// thread.rs:L1671:C127
// // (the sentinel is model-facing only, and is inserted exactly when a tool

// thread.rs:L1672:C128
// // had no real result). Don't replay it into the UI at all.

// thread.rs:L1692:C129
// // Recorded tool calls use the model-facing name, so a terminal call is

// thread.rs:L1693:C130
// // always keyed as `terminal` and resolves to the non-sandboxed

// thread.rs:L1694:C131
// // `TerminalTool` here, even if it originally ran under

// thread.rs:L1695:C132
// // `SandboxedTerminalTool`. That's safe because both variants share the

// thread.rs:L1696:C133
// // same `replay` behavior; replay only reconstructs UI state and never

// thread.rs:L1697:C134
// // re-runs the command or re-applies sandbox policy.

// thread.rs:L1712:C135
// // Tool not found (e.g., MCP server not connected after restart),

// thread.rs:L1713:C136
// // but still display the saved result if available.

// thread.rs:L1746:C137
// // For replay, we use a dummy cancellation receiver since the tool already completed

// thread.rs:L1770:C138
// /// A canceled tool result carries only the model-facing `TOOL_CANCELED_MESSAGE`

// thread.rs:L1771:C139
// /// sentinel (inserted exactly when a tool had no real result). It's never

// thread.rs:L1772:C140
// /// meaningful to the user, so we detect it to skip replaying the tool call.

// thread.rs:L1967:C141
// /// Whether agent terminal commands are sandboxed for this thread's project,

// thread.rs:L1968:C142
// /// so the UI can decide whether to surface the sandbox status at all.

// thread.rs:L1973:C143
// /// Whether sandboxing is *applicable* for this thread's project (feature on,

// thread.rs:L1974:C144
// /// local project, supported platform), regardless of whether it's been

// thread.rs:L1975:C145
// /// turned off in settings. The UI shows the sandbox indicator whenever this

// thread.rs:L1976:C146
// /// is true, drawing it struck-out when sandboxing is disabled.

// thread.rs:L1981:C147
// /// The directory subtrees the sandbox always grants write access to for this

// thread.rs:L1982:C148
// /// thread's project (its worktree roots), derived from the same source the

// thread.rs:L1983:C149
// /// terminal tool uses when it actually builds the sandbox.

// thread.rs:L1988:C150
// /// A field added here must also go in `StreamingSaveKey`, unless saving it

// thread.rs:L1989:C151
// /// can wait until the response finishes streaming.

// thread.rs:L2050:C152
// /// Create a snapshot of the current project state including git information and unsaved buffers.

// thread.rs:L2147:C153
// /// Re-selects this thread's model from its provider when that provider's

// thread.rs:L2148:C154
// /// state changes, so names and capabilities that update after a model is

// thread.rs:L2149:C155
// /// created (e.g. a local model finishing loading) reach the thread.

// thread.rs:L2284:C156
// /// Saves a change to the thread's thinking, effort or speed to the matching

// thread.rs:L2285:C157
// /// favorite model, and to the default model when the thread is on it.

// thread.rs:L2305:C158
// /// Thread-only threads and subagents save no defaults. Nothing else checks

// thread.rs:L2306:C159
// /// that, so every default a thread saves has to go through here.

// thread.rs:L2336:C160
// // Only update the agent location for the root thread, not for subagents.

// thread.rs:L2368:C161
// // Register terminal tool variants; `enabled_tools` exposes the one

// thread.rs:L2369:C162
// // matching the current sandbox state to the model as `terminal`.

// thread.rs:L2398:C163
// // Sibling-thread tools are exposed at every depth: a subagent should

// thread.rs:L2399:C164
// // still be able to kick off independent sibling work on behalf of the

// thread.rs:L2400:C165
// // user, even when it can no longer nest further subagents. Visibility

// thread.rs:L2401:C166
// // to the model is gated by `CreateThreadToolFeatureFlag` in

// thread.rs:L2402:C167
// // `Thread::enabled_tools`.

// thread.rs:L2425:C168
// /// Whether this thread's profile was downgraded to `minimal` at thread start

// thread.rs:L2426:C169
// /// because the workspace is restricted.

// thread.rs:L2431:C170
// /// Computes the profile a thread should start with, given the user's chosen

// thread.rs:L2432:C171
// /// profile. In a restricted workspace, the built-in `write`/`ask` profiles

// thread.rs:L2433:C172
// /// are downgraded to `minimal` — but only when both the chosen profile and

// thread.rs:L2434:C173
// /// `minimal` are unmodified, shipped defaults, so we never override a user's

// thread.rs:L2435:C174
// /// custom or customized profiles.

// thread.rs:L2436:C175
// ///

// thread.rs:L2437:C176
// /// Returns the (possibly downgraded) profile and whether a downgrade

// thread.rs:L2438:C177
// /// happened.

// thread.rs:L2459:C178
// // An explicit selection means any earlier automatic downgrade no longer

// thread.rs:L2460:C179
// // applies, even if the user re-selects the same profile.

// thread.rs:L2469:C180
// // Swap to the profile's preferred model when available.

// thread.rs:L2488:C181
// /// Makes what a thread-only thread is on the user's defaults and ends

// thread.rs:L2489:C182
// /// thread-only mode.

// thread.rs:L2504:C183
// // An automatic downgrade isn't a profile the user chose.

// thread.rs:L2532:C184
// // Last, since a new thread doesn't start on its profile's preferred model.

// thread.rs:L2567:C185
// // A native session can own work before there is a model turn to cancel.

// thread.rs:L2619:C186
// /// Records that the last request overflowed the model's context window so

// thread.rs:L2620:C187
// /// the token usage indicator reports `Exceeded` instead of the stale usage

// thread.rs:L2621:C188
// /// from the last successful request. Providers don't report usage for

// thread.rs:L2622:C189
// /// failed requests, so we synthesize one from the reported overflow (when

// thread.rs:L2623:C190
// /// available) or the model's context size.

// thread.rs:L2657:C191
// // Clear pending message since cancel will try to flush it asynchronously,

// thread.rs:L2658:C192
// // and we don't want that content to be added after we truncate

// thread.rs:L2695:C193
// /// Maximum input after reserving the selected model's output allowance.

// thread.rs:L2719:C194
// /// Get the total input token count as of the message before the given message.

// thread.rs:L2720:C195
// ///

// thread.rs:L2721:C196
// /// Returns `None` if:

// thread.rs:L2722:C197
// /// - `target_id` is the first message (no previous message)

// thread.rs:L2723:C198
// /// - The previous message hasn't received a response yet (no usage data)

// thread.rs:L2724:C199
// /// - `target_id` is not found in the messages

// thread.rs:L2741:C200
// /// Look up the active profile and resolve its preferred model if one is configured.

// thread.rs:L2768:C201
// /// Translate a stored model selection into the configured model from the registry.

// thread.rs:L2793:C202
// /// Sending a message results in the model streaming a response, which could include tool calls.

// thread.rs:L2794:C203
// /// After calling tools, the model will stops and waits for any outstanding tool calls to be completed and their results sent.

// thread.rs:L2795:C204
// /// The returned channel will report all the occurrences in which the model stops before erroring or ending its turn.

// thread.rs:L2861:C205
// /// Force a manual context compaction using the summary strategy,

// thread.rs:L2862:C206
// /// regardless of the current token usage or context window size.

// thread.rs:L2872:C207
// // Flush any pending message and cancel an in-flight turn before we

// thread.rs:L2873:C208
// // start, mirroring `run_turn` so a stray completion can't race with the

// thread.rs:L2874:C209
// // compaction we're about to perform.

// thread.rs:L2931:C210
// // If we were cancelled, `cancel()` already took `running_turn`

// thread.rs:L2932:C211
// // (possibly for a new turn), so leave it alone.

// thread.rs:L2944:C212
// // On success, the telemetry event is deferred until the next

// thread.rs:L2945:C213
// // completion reports usage (see `handle_completion_event`),

// thread.rs:L2946:C214
// // so we leave `pending_compaction_telemetry` in place here.

// thread.rs:L2976:C215
// // Freeze the old partial before inserting a successor's user message,

// thread.rs:L2977:C216
// // and fence detached cleanup while its command is prepared.

// thread.rs:L3027:C217
// // Flush the old pending message synchronously before cancelling,

// thread.rs:L3028:C218
// // to avoid a race where the detached cancel task might flush the NEW

// thread.rs:L3029:C219
// // turn's pending message instead of the old one.

// thread.rs:L3056:C220
// // Check if we were cancelled - if so, cancel() already took running_turn

// thread.rs:L3057:C221
// // and we shouldn't touch it (it might be a NEW turn now)

// thread.rs:L3112:C222
// // Set when a refusal fallback occurs so subsequent iterations use the fallback model.

// thread.rs:L3126:C223
// // On success the telemetry event is deferred until the

// thread.rs:L3127:C224
// // completion below reports usage, so we can record an

// thread.rs:L3128:C225
// // accurate post-compaction context size (see

// thread.rs:L3129:C226
// // `handle_completion_event`).

// thread.rs:L3204:C227
// // Re-read the model and refresh tools on each iteration so that

// thread.rs:L3205:C228
// // mid-turn changes (e.g. the user switches model, toggles tools,

// thread.rs:L3206:C229
// // or changes profile) take effect between tool-call rounds.

// thread.rs:L3207:C230
// // If a refusal fallback is active, use that model instead.

// thread.rs:L3248:C231
// // Race between getting the first event, tool completion, and cancellation.

// thread.rs:L3272:C232
// // Only break if the tool errored and we are still

// thread.rs:L3273:C233
// // streaming the input of the tool. If the tool errored

// thread.rs:L3274:C234
// // but we are no longer streaming its input (i.e. there

// thread.rs:L3275:C235
// // are parallel tool calls) we want to continue

// thread.rs:L3276:C236
// // processing those tool inputs.

// thread.rs:L3287:C237
// // Collect all immediately available events to process as a batch

// thread.rs:L3293:C238
// // Process the batch in a single update

// thread.rs:L3342:C239
// // Drop the stream to release the rate limit permit before tool execution.

// thread.rs:L3343:C240
// // The stream holds a semaphore guard that limits concurrent requests.

// thread.rs:L3344:C241
// // Without this, the permit would be held during potentially long-running

// thread.rs:L3345:C242
// // tool execution, which could cause deadlocks when tools spawn subagents

// thread.rs:L3346:C243
// // that need their own permits.

// thread.rs:L3349:C244
// // Drop streaming tool input senders that never received their final input.

// thread.rs:L3350:C245
// // This prevents deadlock when the LLM stream ends (e.g. because of an error)

// thread.rs:L3351:C246
// // before sending a tool use with `is_input_complete: true`.

// thread.rs:L3502:C247
// /// Computes the retry status for a failed completion, notifies listeners,

// thread.rs:L3503:C248
// /// and waits out the backoff delay (or returns early if the turn is

// thread.rs:L3504:C249
// /// cancelled while waiting). Returns an error if the completion is not

// thread.rs:L3505:C250
// /// retryable or retries are exhausted.

// thread.rs:L3543:C251
// // Preserve telemetry across retries so the retry count keeps

// thread.rs:L3544:C252
// // accumulating rather than resetting on each attempt.

// thread.rs:L3722:C253
// // A cancelled turn can finish its tools after a successor has started.

// thread.rs:L3753:C254
// // Keep late terminal output on its frozen owner, never on a reused

// thread.rs:L3754:C255
// // message index after rewind or on the successor's pending message.

// thread.rs:L3817:C256
// /// A helper method that's called on every streamed completion event.

// thread.rs:L3818:C257
// /// Returns an optional tool result task, which the main agentic loop will

// thread.rs:L3819:C258
// /// send back to the model when it resolves.

// thread.rs:L3842:C259
// // Store the last non-empty reasoning_details (overwrites earlier ones)

// thread.rs:L3843:C260
// // This ensures we keep the encrypted reasoning with signatures, not the early text reasoning

// thread.rs:L3884:C261
// // A successful compaction defers its telemetry until the first

// thread.rs:L3885:C262
// // completion that follows it, so `tokens_after` reflects the

// thread.rs:L3886:C263
// // real post-compaction context size.

// thread.rs:L3981:C264
// // Agent tools are JSON-schema tools. Custom text-tool deltas are rejected

// thread.rs:L3982:C265
// // before considering partial-vs-complete input for these local tools.

// thread.rs:L4067:C266
// // A workspace can become restricted after a thread has already started.

// thread.rs:L4068:C267
// // Tools that aren't allowed in restricted workspaces must never run in

// thread.rs:L4069:C268
// // that state, even though they were exposed to the model earlier.

// thread.rs:L4112:C269
// // Replace each image part with an inline placeholder so

// thread.rs:L4113:C270
// // any accompanying text is still presented to the model.

// thread.rs:L4114:C271
// // If there's nothing else in the output, surface an error

// thread.rs:L4115:C272
// // to match the pre-multi-part behavior for image-only

// thread.rs:L4116:C273
// // tool results.

// thread.rs:L4241:C274
// // Ensure the last message ends in the current tool use

// thread.rs:L4470:C275
// // Saves are skipped while a message streams, so notify to save

// thread.rs:L4471:C276
// // anything that changed meanwhile, like token usage.

// thread.rs:L4547:C277
// // Models that can't run with thinking disabled ignore the

// thread.rs:L4548:C278
// // toggle state, which may be stale from a previously selected

// thread.rs:L4549:C279
// // model that could.

// thread.rs:L4569:C280
// // Terminal variants are configured by users under the canonical

// thread.rs:L4570:C281
// // `terminal` name. Expose the one matching the current sandbox state

// thread.rs:L4571:C282
// // to the model under that name.

// thread.rs:L4574:C283
// // Tools that aren't allowed in restricted workspaces must never be

// thread.rs:L4575:C284
// // provided to the model while the workspace is restricted, regardless

// thread.rs:L4576:C285
// // of what the active profile enables.

// thread.rs:L4631:C286
// // When there are duplicate tool names, disambiguate by prefixing them

// thread.rs:L4632:C287
// // with the server ID (converted to snake_case for API compatibility).

// thread.rs:L4633:C288
// // In the rare case there isn't enough space for the disambiguated tool

// thread.rs:L4634:C289
// // name, keep only the last tool with this name.

// thread.rs:L4738:C290
// // Models with a small context window don't leave enough headroom for a

// thread.rs:L4739:C291
// // compaction pass; the UI warns the user about the token limit instead.

// thread.rs:L4846:C292
// /// Emits a pending compaction telemetry event for a non-success outcome

// thread.rs:L4847:C293
// /// (`"failed"` or `"canceled"`), with no post-compaction token count. A

// thread.rs:L4848:C294
// /// no-op if no compaction telemetry is pending.

// thread.rs:L4870:C295
// // Even with usage (reported before the stream failed), a trailing prompt has no reply yet, so keep it out of the summary.

// thread.rs:L4885:C296
// /// Insertion point for a manually-triggered compaction.

// thread.rs:L4886:C297
// /// Returns `None` only when there is nothing to summarize (no messages, or the thread already ends in a compaction).

// thread.rs:L4940:C298
// // Keeping the tool definitions preserves the cached prefix, but

// thread.rs:L4941:C299
// // compaction can't execute or retain tool calls.

// thread.rs:L5002:C300
// // A rejection with no status (e.g. a content-policy rejection

// thread.rs:L5003:C301
// // like `cyber_policy`) is permanent: retrying sends the same

// thread.rs:L5004:C302
// // request and gets the same answer. A rejection with a

// thread.rs:L5005:C303
// // non-retryable status (auth, payload too large, ...) is

// thread.rs:L5006:C304
// // permanent for the same reason. Otherwise, honor the

// thread.rs:L5007:C305
// // provider's requested delay when it gave one, and fall back to

// thread.rs:L5008:C306
// // exponential backoff when it didn't.

// thread.rs:L5027:C307
// // Retrying these errors definitely shouldn't help.

// thread.rs:L5029:C308
// // These errors might be transient, so retry them

// thread.rs:L5036:C309
// // Retrying won't help until the user consents to data retention

// thread.rs:L5037:C310
// // or switches models.

// thread.rs:L5039:C311
// // Retrying won't help until the thread picks another model.

// thread.rs:L5041:C312
// // `Other` includes mid-stream mapping failures that can be caused by

// thread.rs:L5042:C313
// // a transient malformed or interrupted provider event.

// thread.rs:L5113:C314
// // TEMPORARY (sandboxing feature flag): with the flag off,

// thread.rs:L5114:C315
// // the fetch and create_directory descriptions/schemas must

// thread.rs:L5115:C316
// // not advertise sandbox-dependent behavior (host grants,

// thread.rs:L5116:C317
// // out-of-project creation via the `reason` field), since

// thread.rs:L5117:C318
// // the corresponding runtime paths are disabled. Restore

// thread.rs:L5118:C319
// // the pre-sandboxing model-facing surface here rather than

// thread.rs:L5119:C320
// // forking the tools; delete this when the flag is removed

// thread.rs:L5120:C321
// // again.

// thread.rs:L5151:C322
// /// Reserves output without subtracting it from an independent input ceiling.

// thread.rs:L5177:C323
// /// Snapshot of the data needed to report an `"Agent Compaction Completed"`

// thread.rs:L5178:C324
// /// telemetry event, captured when a compaction starts.

// thread.rs:L5180:C325
// /// `"auto"` for threshold-triggered compaction, `"manual"` for `/compact`.

// thread.rs:L5189:C326
// /// Tokens in the context window immediately before compaction.

// thread.rs:L5194:C327
// /// Number of times the compaction request was retried before the final

// thread.rs:L5195:C328
// /// outcome.

// thread.rs:L5230:C329
// // These can never occur in a user message

// thread.rs:L5268:C330
// // These can never occur in a user message

// thread.rs:L5304:C331
// /// Describes where a streamed compaction summary should land in the thread

// thread.rs:L5305:C332
// /// once it completes successfully.

// thread.rs:L5307:C333
// /// Automatic compaction inserts the summary at an index computed up front

// thread.rs:L5308:C334
// /// (which may be before a trailing not-yet-answered user message).

// thread.rs:L5310:C335
// /// Manual `/compact` appends a zero-content user message followed by the summary.

// thread.rs:L5316:C336
// /// Holds the task that handles agent interaction until the end of the turn.

// thread.rs:L5317:C337
// /// Survives across multiple requests as the model performs tool calls and

// thread.rs:L5318:C338
// /// we run tools, report their results.

// thread.rs:L5320:C339
// /// The current event stream for the running turn. Used to report a final

// thread.rs:L5321:C340
// /// cancellation event if we cancel the turn.

// thread.rs:L5323:C341
// /// The tools that are enabled for the current iteration of the turn.

// thread.rs:L5324:C342
// /// Refreshed at the start of each iteration via `refresh_turn_tools`.

// thread.rs:L5326:C343
// /// Sender to signal tool cancellation. When cancel is called, this is

// thread.rs:L5327:C344
// /// set to true so all tools can detect user-initiated cancellation.

// thread.rs:L5329:C345
// /// Senders for tools that support input streaming and have already been

// thread.rs:L5330:C346
// /// started but are still receiving input from the LLM.

// thread.rs:L5410:C347
// /// Only for rebuilding `Thread::context_usage`. Checking this before every

// thread.rs:L5411:C348
// /// request limits auto-compaction to once per turn.

// thread.rs:L5530:C349
// /// A channel-based wrapper that delivers tool input to a running tool.

// thread.rs:L5531:C350
// ///

// thread.rs:L5532:C351
// /// For non-streaming tools, created via `ToolInput::ready()` so `.recv()` resolves immediately.

// thread.rs:L5533:C352
// /// For streaming tools, partial JSON snapshots arrive via `.recv_partial()` as the LLM streams

// thread.rs:L5534:C353
// /// them, followed by the final complete input available through `.recv()`.

// thread.rs:L5572:C354
// /// Wait for the final deserialized input, ignoring all partial updates.

// thread.rs:L5573:C355
// /// Non-streaming tools can use this to wait until the whole input is available.

// thread.rs:L5682:C356
// /// The initial tool title to display. Can be updated during the tool run.

// thread.rs:L5689:C357
// /// Returns the JSON schema that describes the tool's input.

// thread.rs:L5694:C358
// /// Returns whether the tool supports streaming of tool use parameters.

// thread.rs:L5699:C359
// /// Some tools rely on a provider for the underlying billing or other reasons.

// thread.rs:L5700:C360
// /// Allow the tool to check if they are compatible, or should be filtered out.

// thread.rs:L5705:C361
// /// Whether this tool may be provided to an agent in a restricted workspace.

// thread.rs:L5706:C362
// ///

// thread.rs:L5707:C363
// /// Tools that return `false` are never exposed to the model while the

// thread.rs:L5708:C364
// /// workspace is restricted, and will fail if invoked in that state.

// thread.rs:L5713:C365
// /// Runs the tool with the provided input.

// thread.rs:L5714:C366
// ///

// thread.rs:L5715:C367
// /// Returns `Result<Self::Output, Self::Output>` rather than `Result<Self::Output, anyhow::Error>`

// thread.rs:L5716:C368
// /// because tool errors are sent back to the model as tool results. This means error output must

// thread.rs:L5717:C369
// /// be structured and readable by the agent — not an arbitrary `anyhow::Error`. Returning the

// thread.rs:L5718:C370
// /// same `Output` type for both success and failure lets tools provide structured data while

// thread.rs:L5719:C371
// /// still signaling whether the invocation succeeded or failed.

// thread.rs:L5727:C372
// /// Emits events for a previous execution of the tool.

// thread.rs:L5779:C373
// /// See [`AgentTool::run`] for why this returns `Result<AgentToolOutput, AgentToolOutput>`.

// thread.rs:L5879:C374
// /// Builds the ACP-facing tool call id for a tool use in the message at

// thread.rs:L5880:C375
// /// `message_ix`.

// thread.rs:L5881:C376
// ///

// thread.rs:L5882:C377
// /// Provider-issued `tool_use` ids aren't guaranteed unique across separate

// thread.rs:L5883:C378
// /// request/response cycles in the same turn -- some providers reset a

// thread.rs:L5884:C379
// /// per-request counter (e.g. `call_1`, `call_2`, ...), so the same raw id

// thread.rs:L5885:C380
// /// can recur. Scoping by message index keeps the id stable for one tool

// thread.rs:L5886:C381
// /// call's lifetime while preventing it from colliding with an unrelated one.

// thread.rs:L5891:C382
// // `message_ix` is non-zero-padded decimal, so the `:` delimiter is always

// thread.rs:L5892:C383
// // unambiguous -- this would break if the index were zero-padded.

// thread.rs:L6054:C384
// // The bridge stops consuming at Stop, and its entry cancellation scan

// thread.rs:L6055:C385
// // may have run before the queued compaction-start event was applied.

// thread.rs:L6071:C386
// /// The user's choice when the OS sandbox could not be created for a command

// thread.rs:L6072:C387
// /// (see [`ToolCallEventStream::authorize_sandbox_fallback`]). Only the Linux

// thread.rs:L6073:C388
// /// and Windows sandboxes can fail to create a sandbox, so this is gated to

// thread.rs:L6074:C389
// /// those platforms.

// thread.rs:L6078:C390
// /// Try creating the sandbox again (e.g. after the user installed `bwrap`).

// thread.rs:L6080:C391
// /// Run the command without a sandbox.

// thread.rs:L6082:C392
// /// Don't run the command at all.

// thread.rs:L6089:C393
// /// The ACP-facing id for this tool call (see [`scoped_tool_call_id`]).

// thread.rs:L6090:C394
// /// Distinct from `tool_use_id`, which is the raw, provider-issued id.

// thread.rs:L6095:C395
// /// Shared, thread-scoped sandbox grants (see [`Thread::sandbox_grants`]).

// thread.rs:L6097:C396
// /// The owning thread, used to trigger a save when a "for this thread"

// thread.rs:L6098:C397
// /// sandbox grant is recorded so it survives reopening. `None` in tests and

// thread.rs:L6099:C398
// /// for streams not tied to a live thread.

// thread.rs:L6110:C399
// /// Like [`Self::test`], but the returned stream shares the provided

// thread.rs:L6111:C400
// /// thread-scoped sandbox grants. This mirrors how a real [`Thread`] builds a

// thread.rs:L6112:C401
// /// distinct event stream per tool call while sharing one set of grants, so

// thread.rs:L6113:C402
// /// tests can exercise sequences of tool calls within the same conversation.

// thread.rs:L6121:C403
// // The raw and scoped ids deliberately differ (mirroring

// thread.rs:L6122:C404
// // `scoped_tool_call_id`) so that conflating them fails tests instead

// thread.rs:L6123:C405
// // of silently passing.

// thread.rs:L6142:C406
// // The raw and scoped ids deliberately differ (mirroring

// thread.rs:L6143:C407
// // `scoped_tool_call_id`) so that conflating them fails tests instead

// thread.rs:L6144:C408
// // of silently passing.

// thread.rs:L6162:C409
// /// Signal cancellation for this event stream. Only available in tests.

// thread.rs:L6188:C410
// /// Whether the owning thread is a subagent, so prompts can say "for this

// thread.rs:L6189:C411
// /// subagent" instead of "for this thread".

// thread.rs:L6197:C412
// /// Persist the thread so a freshly recorded "for this thread" sandbox grant

// thread.rs:L6198:C413
// /// survives a reopen. Saving is driven by the agent's `observe` on the

// thread.rs:L6199:C414
// /// thread entity, so a no-op `notify` is enough to schedule it.

// thread.rs:L6207:C415
// /// Returns a future that resolves when the user cancels the tool call.

// thread.rs:L6208:C416
// /// Tools should select on this alongside their main work to detect user cancellation.

// thread.rs:L6217:C417
// // Sender dropped, will never be cancelled

// thread.rs:L6224:C418
// /// Returns true if the user has cancelled this tool call.

// thread.rs:L6225:C419
// /// This is useful for checking cancellation state after an operation completes,

// thread.rs:L6226:C420
// /// to determine if the completion was due to user cancellation.

// thread.rs:L6235:C421
// /// The ACP-facing id for this tool call (see [`scoped_tool_call_id`]).

// thread.rs:L6266:C422
// /// Authorize a third-party tool (e.g., MCP tool from a context server).

// thread.rs:L6267:C423
// ///

// thread.rs:L6268:C424
// /// Unlike built-in tools, third-party tools don't support pattern-based permissions.

// thread.rs:L6269:C425
// /// They only support `default` (allow/deny/confirm) per tool.

// thread.rs:L6270:C426
// ///

// thread.rs:L6271:C427
// /// Uses the dropdown authorization flow with two granularities:

// thread.rs:L6272:C428
// /// - "Always for <display_name> MCP tool" → sets `tools.<tool_id>.default = "allow"` or "deny"

// thread.rs:L6273:C429
// /// - "Only this time" → allow/deny once

// thread.rs:L6311:C430
// // MCP tools are gated only by tool id (no per-input pattern

// thread.rs:L6312:C431
// // matching), so we pass a single empty input value just to satisfy

// thread.rs:L6313:C432
// // `decide_permission_from_settings`' signature.

// thread.rs:L6323:C433
// /// Gate a tool call on user permission, driven by the agent's

// thread.rs:L6324:C434
// /// tool-permission settings.

// thread.rs:L6325:C435
// ///

// thread.rs:L6326:C436
// /// Evaluates the current settings up-front: returns `Ok(())` immediately

// thread.rs:L6327:C437
// /// if the tool is already allowed, an error if it is denied, and

// thread.rs:L6328:C438
// /// otherwise prompts the user for a decision. While a prompt is pending,

// thread.rs:L6329:C439
// /// a subscription to `SettingsStore` watches for changes (for example,

// thread.rs:L6330:C440
// /// when the user clicks "Always for …" on a sibling tool call and the

// thread.rs:L6331:C441
// /// new rule becomes globally visible). When settings change, the current

// thread.rs:L6332:C442
// /// prompt is dismissed and the decision is re-evaluated. This closes the

// thread.rs:L6333:C443
// /// gap where an "Always for …" decision on one pending tool call would

// thread.rs:L6334:C444
// /// not propagate to other pending tool calls in the same turn or in

// thread.rs:L6335:C445
// /// subagent turns.

// thread.rs:L6336:C446
// ///

// thread.rs:L6337:C447
// /// For authorizations that must always prompt regardless of settings

// thread.rs:L6338:C448
// /// (e.g. symlink-escape confirmations, sensitive settings-file edits),

// thread.rs:L6339:C449
// /// use [`Self::prompt`] instead.

// thread.rs:L6363:C450
// /// Like [`Self::authorize`], but always prompts the user without

// thread.rs:L6364:C451
// /// consulting settings. Use this for authorizations that must be

// thread.rs:L6365:C452
// /// confirmed even when the user has configured `always_allow` rules —

// thread.rs:L6366:C453
// /// for example, symlink-escape confirmations or edits that target

// thread.rs:L6367:C454
// /// sensitive settings files.

// thread.rs:L6379:C455
// /// Gate a sandbox *escalation* (network access, per-path writes, or full

// thread.rs:L6380:C456
// /// filesystem write access) on user approval.

// thread.rs:L6381:C457
// ///

// thread.rs:L6382:C458
// /// Offers the user three grant lifetimes — "once", "for the rest of this

// thread.rs:L6383:C459
// /// thread", and "always". Thread grants live in the shared, in-memory

// thread.rs:L6384:C460
// /// [`ThreadSandboxGrants`]. Always grants are persisted in agent settings

// thread.rs:L6385:C461
// /// and are also observed while a prompt is pending, matching the

// thread.rs:L6386:C462
// /// settings-driven authorization flow for regular tools.

// thread.rs:L6405:C463
// // The command stays in the tool-call title (set by the terminal

// thread.rs:L6406:C464
// // tool), so the approval card keeps showing it; the details only

// thread.rs:L6407:C465
// // describe the requested access and the agent's reason.

// thread.rs:L6589:C466
// // Rebuild the persisted list with subsumption pruning

// thread.rs:L6590:C467
// // so granting `*.github.com` retires a previously

// thread.rs:L6591:C468
// // persisted `api.github.com` instead of accumulating

// thread.rs:L6592:C469
// // redundant entries. Unparsable hand-edited entries

// thread.rs:L6593:C470
// // are preserved untouched.

// thread.rs:L6620:C471
// // Persist the full (requested, resolved-canonical) pair so a

// thread.rs:L6621:C472
// // persistent grant is rebuilt from the vetted canonical

// thread.rs:L6622:C473
// // across restarts, not re-resolved by path string.

// thread.rs:L6632:C474
// /// The sandbox permissions to actually enforce for a command: the union

// thread.rs:L6633:C475
// /// of this command's `request`, everything granted "for the rest of the

// thread.rs:L6634:C476
// /// conversation", and persistent "allow always" sandbox grants.

// thread.rs:L6635:C477
// ///

// thread.rs:L6636:C478
// /// Callers must apply this to the enforced sandbox policy (rather than

// thread.rs:L6637:C479
// /// the raw `request`) so standing grants keep working for later commands

// thread.rs:L6638:C480
// /// that write to a previously approved path without re-requesting it.

// thread.rs:L6649:C481
// /// Whether the user allowed running commands unsandboxed for the rest of

// thread.rs:L6650:C482
// /// the thread (distinct from the persistent `allow_unsandboxed` setting).

// thread.rs:L6655:C483
// /// Whether the user approved a model-requested `unsandboxed: true` escape

// thread.rs:L6656:C484
// /// for the rest of this thread. Like the fallback grant, this makes every

// thread.rs:L6657:C485
// /// command in the thread run without a sandbox.

// thread.rs:L6662:C486
// /// Whether unsandboxed access is currently in effect: granted for this

// thread.rs:L6663:C487
// /// thread (a model-requested `unsandboxed` escape or a sandbox-creation

// thread.rs:L6664:C488
// /// fallback) or configured persistently via `allow_unsandboxed`. When true,

// thread.rs:L6665:C489
// /// commands already run without any OS sandbox, so per-host network grants

// thread.rs:L6666:C490
// /// no longer provide isolation and callers may skip host authorization

// thread.rs:L6667:C491
// /// entirely.

// thread.rs:L6676:C492
// /// Ask the user how to proceed when the OS sandbox could not be created

// thread.rs:L6677:C493
// /// for a command (for example, `bwrap` is missing or user namespaces are

// thread.rs:L6678:C494
// /// disabled).

// thread.rs:L6679:C495
// ///

// thread.rs:L6680:C496
// /// Unlike [`Self::authorize_sandbox`] — which gates a model-requested

// thread.rs:L6681:C497
// /// *escalation* — this surfaces a *system limitation*: the sandbox failed,

// thread.rs:L6682:C498
// /// so the prompt explains why (`reason`) and lets the user retry, run the

// thread.rs:L6683:C499
// /// command unsandboxed (once / for this thread / always), or deny it. The

// thread.rs:L6684:C500
// /// "for this thread" choice is recorded in the in-memory thread grants and

// thread.rs:L6685:C501
// /// "always" is persisted as the `allow_unsandboxed` setting. Only the Linux

// thread.rs:L6686:C502
// /// and Windows sandboxes can fail to create a sandbox, so this is gated to

// thread.rs:L6687:C503
// /// those platforms.

// thread.rs:L6688:C504
// ///

// thread.rs:L6689:C505
// /// `retries` is how many times the user has already pressed Retry for this

// thread.rs:L6690:C506
// /// command; it's shown on the button so repeated presses visibly advance

// thread.rs:L6691:C507
// /// ("Retry", then "Retry (attempt 1)", "Retry (attempt 2)", …).

// thread.rs:L6717:C508
// // Retry isn't an allow/deny choice; the UI renders it with its own

// thread.rs:L6718:C509
// // icon and we dispatch on the option id, so the kind here only

// thread.rs:L6719:C510
// // governs keybindings. Use `RejectAlways` (which has none) so the

// thread.rs:L6720:C511
// // "allow once" shortcut maps to "Run without sandbox once" rather

// thread.rs:L6721:C512
// // than to Retry.

// thread.rs:L6761:C513
// // Deliberately leave the tool-call title untouched so

// thread.rs:L6762:C514
// // the card keeps showing the *command* (not the

// thread.rs:L6763:C515
// // failure reason): it's critical the user can see what

// thread.rs:L6764:C516
// // they're approving to run unsandboxed. The reason is

// thread.rs:L6765:C517
// // surfaced separately by the fallback details / warning.

// thread.rs:L6816:C518
// /// Persist the `allow_unsandboxed` setting. Going forward this turns

// thread.rs:L6817:C519
// /// sandboxing off for the model-facing surface: later turns expose the

// thread.rs:L6818:C520
// /// plain `terminal` tool (with no sandbox prompt section) and commands run

// thread.rs:L6819:C521
// /// without an OS sandbox.

// thread.rs:L6838:C522
// /// Prompts the user to choose between an explicit set of actions and

// thread.rs:L6839:C523
// /// returns the chosen `option_id`.

// thread.rs:L6840:C524
// ///

// thread.rs:L6841:C525
// /// Unlike [`Self::authorize`] / [`Self::authorize_always_prompt`], this

// thread.rs:L6842:C526
// /// does not interpret the user's choice as a permission grant — callers

// thread.rs:L6843:C527
// /// are responsible for handling each `option_id` explicitly. Use this

// thread.rs:L6844:C528
// /// when a tool needs the user to pick between several side-effecting

// thread.rs:L6845:C529
// /// actions (for example, "Save" vs "Discard" for a dirty buffer).

// thread.rs:L6891:C530
// /// Requests structured input from the user via an elicitation form and

// thread.rs:L6892:C531
// /// returns the raw response (accept with content, decline, or cancel).

// thread.rs:L6893:C532
// ///

// thread.rs:L6894:C533
// /// Unlike [`Self::prompt_for_decision`], which presents a fixed set of

// thread.rs:L6895:C534
// /// buttons, this renders a form from the provided JSON schema — so callers

// thread.rs:L6896:C535
// /// can offer free-text fields, single-select enums, and typed inputs. The

// thread.rs:L6897:C536
// /// session scope is attached by the connection layer.

// thread.rs:L6928:C537
// /// Prompts the user for authorization.

// thread.rs:L6929:C538
// ///

// thread.rs:L6930:C539
// /// When `check_settings` is `Some`, this gate is settings-driven: the

// thread.rs:L6931:C540
// /// settings are evaluated up-front (an Allow or Deny result resolves the

// thread.rs:L6932:C541
// /// task immediately without prompting), and while a prompt is pending a

// thread.rs:L6933:C542
// /// `SettingsStore` subscription watches for changes. A subsequent Allow

// thread.rs:L6934:C543
// /// or Deny dismisses the prompt UI and resolves the task without user

// thread.rs:L6935:C544
// /// interaction.

// thread.rs:L6936:C545
// ///

// thread.rs:L6937:C546
// /// When `check_settings` is `None`, the user is always prompted and

// thread.rs:L6938:C547
// /// settings changes are ignored. This suits prompts that aren't

// thread.rs:L6939:C548
// /// settings-driven (e.g. symlink-escape confirmations).

// thread.rs:L6948:C549
// // Short-circuit when current settings yield a definitive answer.

// thread.rs:L7012:C550
// // Race the user's response against settings changes. On each

// thread.rs:L7013:C551
// // settings change, re-evaluate `check_settings`: if it now

// thread.rs:L7014:C552
// // yields a definitive Allow or Deny, resolve the prompt

// thread.rs:L7015:C553
// // without user interaction. Otherwise keep waiting on the

// thread.rs:L7016:C554
// // same prompt.

// thread.rs:L7030:C555
// // On auto-resolve, we dismiss the prompt UI by

// thread.rs:L7031:C556
// // resolving the tool call's `WaitingForConfirmation`

// thread.rs:L7032:C557
// // status with an internal selected outcome. Dropping

// thread.rs:L7033:C558
// // `response_rx` prevents the synthetic response from

// thread.rs:L7034:C559
// // being delivered back into this loop.

// thread.rs:L7060:C560
// /// Interprets a `SelectedPermissionOutcome` and persists any settings changes.

// thread.rs:L7061:C561
// /// Returns `true` if the tool call should be allowed, `false` if denied.

// thread.rs:L7099:C562
// // Handle simple "allow" / "deny" (once, no persistence)

// thread.rs:L7113:C563
// /// Persists an "always allow" or "always deny" permission, using sub_patterns

// thread.rs:L7114:C564
// /// from params when present.

// thread.rs:L7147:C565
// // If there's no matching pattern this will

// thread.rs:L7148:C566
// // default to confirm, so falling through is

// thread.rs:L7149:C567
// // fine here.

// thread.rs:L7283:C568
// // TODO

// thread.rs:L7318:C569
// // TODO
