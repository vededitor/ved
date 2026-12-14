// SPDX-License-Identifier: GPL-3.0-or-later
// Source: crates/settings_content/src/agent.rs, Zed 1ee5d079e0c70319134f3579db345be210b808bb.
module agentcontent

pub struct ThreadsSidebarSettingsContent implements IClone, Owned {
pub mut:

	/// Whether opening a folder in an existing window automatically opens the
	/// Threads Sidebar. Applies when `default_open_behavior` or
	/// `cli_default_open_behavior` is set to `existing_window`.
	///
	/// Default: true
	auto_open ?bool
	/// Where to position the threads sidebar.
	///
	/// Default: left
	position ?SidebarDockPosition
	/// Default width of the threads sidebar in pixels.
	///
	/// Values range from 200 to 800, matching the widths the sidebar can be
	/// dragged to. Values outside that range are clamped into it.
	///
	/// Default: 300
	default_width ?PixelSetting
}

pub struct AutoCompactSettingsContent implements IClone, Owned {
pub mut:

	/// Whether to automatically compact the agent's context when it grows too
	/// large, summarizing earlier messages to free up room in the model's
	/// context window.
	///
	/// Default: true
	enabled ?bool
	/// The threshold at which auto-compaction runs. This is one of:
	///
	/// - A percentage string ending in `%`, e.g. `"90%"`, measured against the
	///   model's context window. `"90%"` compacts once the context is 90% full.
	/// - A positive integer: compaction runs once that many tokens have been
	///   used. For example, `100000` compacts after 100,000 tokens are used.
	/// - A negative integer: compaction runs once that many tokens remain in
	///   the context window. For example, `-20000` compacts once there are
	///   fewer than 20,000 tokens of headroom left in the context window.
	///
	/// `0` is not a valid threshold.
	///
	/// Default: "90%"
	threshold Maybe[AutoCompactThreshold]
}

pub struct AgentSettingsContent implements IClone, Owned {
pub mut:

	/// Whether the Agent is enabled.
	///
	/// Default: true
	enabled ?bool
	/// Whether to show the agent panel button in the status bar.
	///
	/// Default: true
	button ?bool
	/// Where to dock the agent panel.
	///
	/// Default: left (Agentic layout), right (Classic layout)
	dock ?DockPosition
	/// Whether the agent panel should use flexible (proportional) sizing when docked to the
	/// left or right.
	///
	/// When enabled, `default_width` does not control the panel width, and resetting the panel
	/// restores the default proportion.
	///
	/// Default: true
	flexible ?bool
	/// The deprecated version of `threads_sidebar.position`.
	///
	/// Don't use this field.
	sidebar_side ?SidebarDockPosition
	/// The deprecated version of `threads_sidebar.default_width`.
	///
	/// Don't use this field.
	threads_sidebar_default_width ?PixelSetting
	/// The deprecated version of `threads_sidebar.auto_open`.
	///
	/// Don't use this field.
	threads_sidebar_auto_open ?bool
	/// Maximum number of idle threads with loadable sessions to retain in the
	/// agent panel. Set to 0 to unload every eligible idle thread when it is
	/// no longer active.
	///
	/// Default: 5
	max_idle_retained_threads ?uint
	/// Settings for the threads sidebar.
	threads_sidebar Maybe[ThreadsSidebarSettingsContent]
	/// Default fixed width in pixels when the agent panel is docked to the left or right and
	/// `flexible` is false.
	///
	/// Default: 640
	default_width ?PixelSetting
	/// Default height in pixels when the agent panel is docked to the bottom.
	///
	/// Default: 320
	default_height ?PixelSetting
	/// Whether to limit the content width in the agent panel. When enabled,
	/// content will be constrained to `max_content_width` and centered when
	/// the panel is wider than that value, for optimal readability.
	///
	/// Default: true
	limit_content_width ?bool
	/// Maximum content width in pixels for the agent panel. Content will be
	/// centered when the panel is wider than this value.
	///
	/// Default: 850
	max_content_width ?PixelSetting
	/// The default model to use when creating new chats and for other features when a specific model is not specified.
	default_model Maybe[LanguageModelSelection]
	/// Model to use for subagents. Defaults to the parent thread's model and its
	/// thinking, effort, and speed settings when not specified. If the configured
	/// model is unavailable, the parent thread's model is used instead.
	subagent_model Maybe[LanguageModelSelection]
	/// Favorite models to show at the top of the model selector.
	favorite_models []LanguageModelSelection
	/// Model to use for the inline assistant. Defaults to default_model when not specified.
	inline_assistant_model Maybe[LanguageModelSelection]
	/// Model to use for the inline assistant when streaming tools are enabled.
	///
	/// Default: true
	inline_assistant_use_streaming_tools ?bool
	/// Model to use for generating git commit messages. Defaults to default_model when not specified.
	commit_message_model Maybe[LanguageModelSelection]
	/// Whether to include project rules files (AGENTS.md, CLAUDE.md, .rules, etc.)
	/// in the prompt when generating git commit messages.
	///
	/// Default: true
	commit_message_include_project_rules ?bool
	/// Custom instructions to include in the prompt when generating git commit messages.
	/// Applied in addition to any project rules files (such as `.rules` or `AGENTS.md`).
	commit_message_instructions Maybe[string]
	/// Model to use for generating thread summaries. Defaults to default_model when not specified.
	thread_summary_model Maybe[LanguageModelSelection]
	/// Model to use for context compaction (`/compact` and auto-compaction).
	/// Falls back to the thread's currently selected model when not specified.
	/// If the configured model is unavailable (provider not registered, model
	/// not found), the thread's current model is used instead.
	compaction_model Maybe[LanguageModelSelection]
	/// Additional models with which to generate alternatives when performing inline assists.
	inline_alternatives Maybe[[]LanguageModelSelection]
	/// The default profile to use in the Agent.
	///
	/// Default: write
	default_profile Maybe[SharedString]
	/// The available agent profiles.
	profiles Maybe[SharedMap[AgentProfileContent]]
	/// Where to show a popup notification when the agent is waiting for user input.
	///
	/// Default: "primary_screen"
	notify_when_agent_waiting ?NotifyWhenAgentWaiting
	/// When to play a sound when the agent has either completed its response, or needs user input.
	///
	/// Default: never
	play_sound_when_agent_done ?PlaySoundWhenAgentDone
	/// Whether to keep the system awake while agent threads are running.
	///
	/// Default: true
	prevent_idle_sleep ?bool
	/// Whether to display agent edits in single-file editors in addition to the review multibuffer pane.
	///
	/// Default: false
	single_file_review ?bool
	/// Additional parameters for language model requests. When making a request
	/// to a model, parameters will be taken from the last entry in this list
	/// that matches the model's provider and name. In each entry, both provider
	/// and model are optional, so that you can specify parameters for either
	/// one.
	///
	/// Default: []
	model_parameters []LanguageModelParameters
	/// Settings for automatic agent context compaction, which summarizes
	/// earlier messages to free up room in the model's context window once the
	/// context grows too large.
	auto_compact Maybe[AutoCompactSettingsContent]
	/// Whether to show thumb buttons for feedback in the agent panel.
	///
	/// Default: true
	enable_feedback ?bool
	/// Whether to have edit cards in the agent panel expanded, showing a preview of the full diff.
	///
	/// Default: true
	expand_edit_card ?bool
	/// Whether to have terminal cards in the agent panel expanded, showing the whole command output.
	///
	/// Default: true
	expand_terminal_card ?bool
	/// Command to automatically run when Zed creates a Terminal Thread shell in the agent panel.
	/// The command is sent to the shell as if typed, so it is interpreted by your
	/// configured shell (including on Windows and remote/WSL projects).
	/// An empty string disables this behavior.
	///
	/// Default: ""
	terminal_init_command Maybe[string]
	/// How thinking blocks should be displayed by default in the agent panel.
	///
	/// Default: auto
	thinking_display ?ThinkingBlockDisplay
	/// Whether clicking the stop button on a running terminal tool should also cancel the agent's generation.
	/// Note that this only applies to the stop button, not to ctrl+c inside the terminal.
	///
	/// Default: true
	cancel_generation_on_terminal_stop ?bool
	/// Whether to always use cmd-enter (or ctrl-enter on Linux or Windows) to send messages in the agent panel.
	///
	/// Default: false
	use_modifier_to_send ?bool
	/// Minimum number of lines of height the agent message editor should have.
	///
	/// Default: 4
	message_editor_min_lines ?uint
	/// Whether to show turn statistics (elapsed time during generation, final turn duration).
	///
	/// Default: false
	show_turn_stats ?bool
	/// Whether to show the merge conflict indicator in the status bar
	/// that offers to resolve conflicts using the agent.
	///
	/// Default: true
	show_merge_conflict_indicator ?bool
	/// Whether to automatically generate a title for Zed Agent threads using the
	/// summary model. When disabled, titles are only created when manually
	/// requested (e.g. via the thread's "Regenerate Thread Title" action).
	///
	/// Default: true
	auto_generate_thread_titles ?bool
	/// Per-tool permission rules for granular control over which tool actions
	/// require confirmation.
	///
	/// The global `default` applies when no tool-specific rules match.
	/// For external agent servers (e.g. Claude Agent) that define their own
	/// permission modes, "deny" and "confirm" still take precedence — the
	/// external agent's permission system is only used when Zed would allow
	/// the action. Per-tool regex patterns (`always_allow`, `always_deny`,
	/// `always_confirm`) match against the tool's text input (command, path,
	/// URL, etc.).
	tool_permissions Maybe[ToolPermissionsContent]

	/// Persistent sandbox permission grants for agent-run terminal commands.
	/// These are populated when choosing "Allow always" from a sandbox
	/// escalation prompt.
	sandbox_permissions Maybe[SandboxPermissionsContent]
}

pub struct AgentProfileContent implements IClone, Owned {
pub mut:
	name  SharedString
	tools SharedMap[bool]
	/// Whether all context servers are enabled by default.
	enable_all_context_servers ?bool
	context_servers            SharedMap[ContextServerPresetContent]
	/// The default language model selected when using this profile.
	default_model Maybe[LanguageModelSelection]
}

pub struct ContextServerPresetContent implements IClone, Owned {
pub mut:
	tools SharedMap[bool]
}

pub struct LanguageModelSelection implements IClone, Owned {
pub mut:
	provider        LanguageModelProviderSetting
	model           string
	enable_thinking bool
	effort          Maybe[string]
	speed           Maybe[ModelSpeed]
}

pub struct LanguageModelParameters implements IClone, Owned {
pub mut:
	provider    Maybe[LanguageModelProviderSetting]
	model       Maybe[string]
	temperature ?f32
}

pub struct GrantedWritePathContent implements IClone, Owned {
pub mut:

	/// The path exactly as the user/model requested it.
	requested PathBuf
	/// The canonical, symlink-resolved target established when the grant was
	/// approved. Absent for a bare-string entry.
	resolved Maybe[PathBuf]
}

pub struct SandboxPermissionsContent implements IClone, Owned {
pub mut:

	/// Whether sandboxed terminal commands may always reach any host over the
	/// network without prompting.
	/// Default: false
	allow_all_hosts ?bool

	/// Hosts that sandboxed terminal commands may always reach over the
	/// network without prompting. Each entry is an exact hostname
	/// (`github.com`) or a leading-`*.` subdomain wildcard (`*.npmjs.org`).
	/// Default: []
	network_hosts Maybe[ExtendingVec[string]]

	/// Whether sandboxed terminal commands may always write anywhere on the
	/// filesystem without prompting.
	/// Default: false
	allow_fs_write_all ?bool

	/// Whether to persistently run agent terminal commands outside the OS
	/// sandbox. This is the model-facing "off switch": when true, the sandboxed
	/// terminal tool is not exposed and the system prompt omits the sandbox
	/// section, so the model uses the plain `terminal` tool. Distinct from the
	/// model-requested `unsandboxed: true` escape approved "once" or "for this
	/// thread".
	/// Default: false
	allow_unsandboxed ?bool

	/// Directory subtrees that sandboxed terminal commands may always write
	/// to without prompting. Each entry is either a bare path string or an
	/// object `{requested, resolved}`; Zed writes objects (the canonical,
	/// symlink-resolved target established at approval time), while
	/// hand-authored entries may be bare path strings. Paths written by Zed
	/// are absolute.
	/// Default: []
	write_paths Maybe[ExtendingVec[GrantedWritePathContent]]

	/// Whether to warn when a sandbox escalation prompt requests a domain or
	/// write path that contains potentially confusable Unicode characters
	/// (homoglyphs, invisible characters, or bidirectional overrides). When
	/// enabled, such prompts show a warning that must be acknowledged before
	/// the request can be allowed.
	/// Default: true
	warn_confusable_unicode ?bool
}

pub struct ToolPermissionsContent implements IClone, Owned {
pub mut:

	/// Global default permission when no tool-specific rules match.
	/// Individual tools can override this with their own default.
	/// Default: confirm
	default_mode ?ToolPermissionMode

	/// Per-tool permission rules.
	/// Keys are tool names (e.g. terminal, edit_file, fetch) including MCP
	/// tools (e.g. mcp:server_name:tool_name). Any tool name is accepted;
	/// even tools without meaningful text input can have a `default` set.
	tools SharedMap[ToolRulesContent]
}

pub struct ToolRulesContent implements IClone, Owned {
pub mut:

	/// Default mode when no regex rules match.
	/// When unset, inherits from the global `tool_permissions.default`.
	default_mode ?ToolPermissionMode

	/// Regexes for inputs to auto-approve.
	/// For terminal: matches command. For file tools: matches path. For fetch: matches URL.
	/// For `copy_path` and `move_path`, patterns are matched independently against each
	/// path (source and destination).
	/// Patterns accumulate across settings layers (user, project, profile) and cannot be
	/// removed by a higher-priority layer—only new patterns can be added.
	/// Default: []
	always_allow Maybe[ExtendingVec[ToolRegexRule]]

	/// Regexes for inputs to auto-reject.
	/// **SECURITY**: These take precedence over ALL other rules, across ALL settings layers.
	/// For `copy_path` and `move_path`, patterns are matched independently against each
	/// path (source and destination).
	/// Patterns accumulate across settings layers (user, project, profile) and cannot be
	/// removed by a higher-priority layer—only new patterns can be added.
	/// Default: []
	always_deny Maybe[ExtendingVec[ToolRegexRule]]

	/// Regexes for inputs that must always prompt.
	/// Takes precedence over always_allow but not always_deny.
	/// For `copy_path` and `move_path`, patterns are matched independently against each
	/// path (source and destination).
	/// Patterns accumulate across settings layers (user, project, profile) and cannot be
	/// removed by a higher-priority layer—only new patterns can be added.
	/// Default: []
	always_confirm Maybe[ExtendingVec[ToolRegexRule]]
}

pub struct ToolRegexRule implements IClone, Owned {
pub mut:

	/// The regex pattern to match.
	pattern string

	/// Whether the regex is case-sensitive.
	/// Default: false (case-insensitive)
	case_sensitive ?bool
}
