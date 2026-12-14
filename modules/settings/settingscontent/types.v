// SPDX-License-Identifier: GPL-3.0-or-later
// Generated from pinned settings_content.rs; see generate_types.py.
module settingscontent

import modules.settings.themecontent
import modules.settings.languagecontent

pub enum HideMouseMode {
	on_typing_and_action
	never
	on_typing
}

pub enum ReduceMotionMode {
	off
	on
}

pub enum ProfileBase {
	user
	default_
}

pub enum BaseKeymapContent {
	zed
	v_s_code
	jet_brains
	sublime_text
	atom
	text_mate
	emacs
	cursor
	none_
}

pub enum SteppingGranularity {
	statement
	line
	instruction
}

pub enum DockPosition {
	left
	bottom
	right
}

pub enum GitPanelCommitEditor {
	expanded
	collapsed
}

pub enum GitPanelClickBehavior {
	project_diff
	file_diff
	view_file
}

pub enum GitPanelSortBy {
	path
	name
}

pub enum GitPanelGroupBy {
	status
	none_
	staging
}

pub enum StatusStyle {
	icon
	label_color
}

pub enum IncludeIgnoredContent {
	smart
	all
	indexed
}

pub enum ModalWidthContent {
	small
	medium
	large
	x_large
	full
}

pub enum ModeContent {
	normal
	insert
}

pub enum UseSystemClipboard {
	never
	always
	on_yank
}

pub enum VimInsertModeCursorShape {
	inherit
	bar
	block
	underline
	hollow
}

pub enum HourFormat {
	hour12
	hour24
}

pub enum DockSide {
	left
	right
}

pub enum ShowIndentGuides {
	always
	never
}

pub enum LineIndicatorFormat {
	long
	short
}

pub enum ImageFileSizeUnit {
	binary
	decimal
}

pub struct SettingsContent implements IClone {
pub mut:
	project   ProjectSettingsContent
	theme     Box[themecontent.ThemeSettingsContent] = boxed(themecontent.ThemeSettingsContent{})
	extension ExtensionSettingsContent               = ExtensionSettingsContent{ value: external_default(.extension_settings_content) }
	workspace WorkspaceSettingsContent               = WorkspaceSettingsContent{ value: external_default(.workspace_settings_content) }
	editor    EditorSettingsContent                  = EditorSettingsContent{ value: external_default(.editor_settings_content) }
	remote    RemoteSettingsContent
	/// Settings related to the command palette.
	command_palette ?CommandPaletteSettingsContent
	/// Settings related to the file finder.
	file_finder    ?FileFinderSettingsContent
	call_hierarchy ?CallHierarchySettingsContent
	git_panel      ?GitPanelSettingsContent
	git_graph      ?GitGraphSettingsContent
	tabs           ?ItemSettingsContent
	tab_bar        ?TabBarSettingsContent
	tab_switcher   ?TabSwitcherSettingsContent
	status_bar     ?StatusBarSettingsContent
	preview_tabs   ?PreviewTabsSettingsContent
	agent          ?AgentSettingsContent
	agent_servers  ?AllAgentServersSettings
	/// Configuration of audio in Zed.
	audio ?AudioSettingsContent
	/// Whether or not to automatically check for updates.
	///
	/// Default: true
	auto_update ?bool
	/// This base keymap settings adjusts the default keybindings in Zed to be similar
	/// to other common code editors. By default, Zed uses its own keymap, which
	/// corresponds to the "Zed" setting.
	///
	/// Default: Zed
	base_keymap ?BaseKeymapContent
	/// Configuration for the collab panel visual settings.
	collaboration_panel ?PanelSettingsContent
	debugger            ?DebuggerSettingsContent
	/// Configuration for Diagnostics-related features.
	diagnostics ?DiagnosticsSettingsContent
	/// Configuration for Git-related features
	git ?GitSettings
	/// Common language server settings.
	global_lsp_settings ?GlobalLspSettingsContent
	/// The settings for the image viewer.
	image_viewer ?ImageViewerSettingsContent
	/// The settings for the markdown preview.
	markdown_preview ?MarkdownPreviewSettingsContent
	repl             ?ReplSettingsContent
	/// Whether or not to enable Helix mode.
	///
	/// Default: false
	helix_mode ?bool
	/// Determines when the mouse cursor should be hidden in response to
	/// keyboard input. Applies globally across all input surfaces (editors,
	/// terminals, palettes, etc.).
	///
	/// Default: on_typing_and_action
	hide_mouse ?HideMouseMode
	journal    ?JournalSettingsContent
	/// A map of log scopes to the desired log level.
	/// Useful for filtering out noisy logs or enabling more verbose logging.
	///
	/// Example: {"log": {"client": "warn"}}
	log                   ?map[string]string
	line_indicator_format ?LineIndicatorFormat
	language_models       ?AllLanguageModelSettingsContent
	copilot               ?languagecontent.CopilotSettingsContent
	outline_panel         ?OutlinePanelSettingsContent
	project_panel         ?ProjectPanelSettingsContent
	/// Configuration for Node-related features
	node  ?NodeBinarySettings
	proxy ?string
	/// Whether to reduce non-essential motion in the UI, such as loading
	/// spinners and pulsating labels, by rendering them in a static state.
	///
	/// Default: off
	reduce_motion ?ReduceMotionMode
	/// The URL of the Zed server to connect to.
	server_url ?string
	/// The URL used as the key for credential storage.
	///
	/// When set, credentials are stored under this URL instead of `server_url`.
	/// This allows running multiple Zed instances side by side without them
	/// overwriting each other's keychain entries.
	credentials_url ?string
	/// Configuration for session-related features
	session ?SessionSettingsContent
	/// Control what info is collected by Zed.
	telemetry ?TelemetrySettingsContent
	/// Configuration of the terminal in Zed.
	terminal  ?TerminalSettingsContent
	title_bar ?TitleBarSettingsContent
	/// Whether or not to enable Vim mode.
	///
	/// Default: false
	vim_mode ?bool
	calls    ?CallSettingsContent
	/// Settings for the which-key popup.
	which_key ?WhichKeySettingsContent
	/// Settings related to Vim mode in Zed.
	vim ?VimSettingsContent
	/// Number of lines to search for modelines at the beginning and end of files.
	/// Modelines contain editor directives (e.g., vim/emacs settings) that configure
	/// the editor behavior for specific files.
	///
	/// Default: 5
	modeline_lines ?u64
	/// Local overrides for feature flags, keyed by flag name.
	feature_flags ?FeatureFlagsMap
	/// Settings for developer-oriented instrumentation tools (profilers,
	/// tracers, etc.) that can be toggled at runtime.
	instrumentation ?InstrumentationSettingsContent
}

pub struct InstrumentationSettingsContent implements IClone {
pub mut:
	/// Configuration for the performance profiler, accessed via the
	/// `zed: open performance profiler` action.
	performance_profiler ?PerformanceProfilerSettingsContent
}

pub struct PerformanceProfilerSettingsContent implements IClone {
pub mut:
	/// Whether to collect timing data for foreground and background executor
	/// tasks. Enabling this may lead to increased memory usage, hence it's
	/// disabled by default for regular builds.
	///
	/// Default: false
	enabled ?bool
}

pub struct SettingsProfile implements IClone {
pub mut:
	/// What base settings to start from before applying this profile's overrides.
	///
	/// - `user`: Apply on top of user's settings (default)
	/// - `default`: Apply on top of Zed's default settings, ignoring user customizations
	base ProfileBase
	/// The settings overrides for this profile.
	settings Box[SettingsContent] = boxed(SettingsContent{})
}

pub struct UserSettingsContent implements IClone {
pub mut:
	content                   Box[SettingsContent] = boxed(SettingsContent{})
	release_channel_overrides ReleaseChannelOverrides
	platform_overrides        PlatformOverrides
	profiles                  Profiles
}

pub struct ExtensionsSettingsContent implements IClone {
pub mut:
	all_languages languagecontent.AllLanguageSettingsContent
}

pub struct AudioSettingsContent implements IClone {
pub mut:
	/// Select specific output audio device.
	output_audio_device ?AudioOutputDeviceName
	/// Select specific input audio device.
	input_audio_device ?AudioInputDeviceName
}

pub struct TelemetrySettingsContent implements IClone {
pub mut:
	/// Send debug info like crash reports.
	///
	/// Default: true
	diagnostics ?bool
	/// Send anonymized usage data like what languages you're using Zed with.
	///
	/// Default: true
	metrics ?bool
	/// Allow sending requests to Anthropic models that cannot be offered with
	/// Zero Data Retention.
	///
	/// Default: false
	anthropic_retention ?bool
}

pub struct DebuggerSettingsContent implements IClone {
pub mut:
	/// Determines the stepping granularity.
	///
	/// Default: line
	stepping_granularity ?SteppingGranularity
	/// Whether the breakpoints should be reused across Zed sessions.
	///
	/// Default: true
	save_breakpoints ?bool
	/// Whether to show the debug button in the status bar.
	///
	/// Default: true
	button ?bool
	/// Time in milliseconds until timeout error when connecting to a TCP debug adapter
	///
	/// Default: 2000ms
	timeout ?u64
	/// Whether to log messages between active debug adapters and Zed
	///
	/// Default: true
	log_dap_communications ?bool
	/// Whether to format dap messages in when adding them to debug adapter logger
	///
	/// Default: true
	format_dap_log_messages ?bool
	/// The dock position of the debug panel
	///
	/// Default: Bottom
	dock ?DockPosition
	/// Default width of the debug panel in pixels when docked to the left or right.
	///
	/// Default: 300
	default_width ?PixelSetting
	/// Default height of the debug panel in pixels when docked to the bottom.
	///
	/// Default: 300
	default_height ?PixelSetting
}

pub struct CallSettingsContent implements IClone {
pub mut:
	/// Whether the microphone should be muted when joining a channel or a call.
	///
	/// Default: false
	mute_on_join ?bool
	/// Whether your current project should be shared when joining an empty channel.
	///
	/// Default: false
	share_on_join ?bool
}

pub struct GitPanelSettingsContent implements IClone {
pub mut:
	/// Whether to show relative or absolute dates in commit history.
	///
	/// Default: relative
	date_style ?GitDateStyle
	/// Whether to show the panel button in the status bar.
	///
	/// Default: true
	button ?bool
	/// Where to dock the panel.
	///
	/// Default: right (Agentic layout), left (Classic layout)
	dock ?DockPosition
	/// Default width of the panel in pixels.
	///
	/// Default: 360
	default_width ?PixelSetting
	/// How entry statuses are displayed.
	///
	/// Default: icon
	status_style ?StatusStyle
	/// Whether to show file icons in the git panel.
	///
	/// Default: false
	file_icons ?bool
	/// What to show for directories in the git panel.
	///
	/// Default: icon
	folder_indicator ?FolderIndicator
	/// How and when the scrollbar should be displayed.
	///
	/// Default: inherits editor scrollbar settings
	scrollbar ?ScrollbarSettings
	/// What the default branch name should be when
	/// `init.defaultBranch` is not set in git
	///
	/// Default: main
	fallback_branch_name ?string
	/// How to sort entries in the git panel.
	///
	/// Default: path
	sort_by ?GitPanelSortBy
	/// How to group entries in the git panel.
	///
	/// Default: status
	group_by ?GitPanelGroupBy
	/// Whether to collapse untracked files in the diff panel.
	///
	/// Default: false
	collapse_untracked_diff ?bool
	/// Whether to show entries with tree or flat view in the panel
	///
	/// Default: false
	tree_view ?bool
	/// Whether to show the addition/deletion change count next to each file in the Git panel.
	///
	/// Default: true
	diff_stats ?bool
	/// Whether to show a badge on the git panel icon with the count of uncommitted changes.
	///
	/// Default: false
	show_count_badge ?bool
	/// Whether the git panel should open on startup.
	///
	/// Default: false
	starts_open ?bool
	/// Maximum length of the commit message title before a warning is shown.
	/// Set to 0 to disable.
	///
	/// Default: 0
	commit_title_max_length ?u64
	/// Default action when clicking a changed file in the Git panel.
	///
	/// Default: project_diff
	entry_primary_click_action ?GitPanelClickBehavior
	/// Whether the commit message editor is shown in the Git panel by default.
	///
	/// Default: expanded
	commit_editor ?GitPanelCommitEditor
}

pub struct GitGraphSettingsContent implements IClone {
pub mut:
	/// Whether to show relative or absolute dates in graph rows.
	///
	/// Default: absolute
	date_style ?GitDateStyle
}

pub struct ScrollbarSettings implements IClone {
pub mut:
	show ?ShowScrollbar
}

pub struct PanelSettingsContent implements IClone {
pub mut:
	/// Whether to show the panel button in the status bar.
	///
	/// Default: true
	button ?bool
	/// Where to dock the panel.
	///
	/// Default: right (Agentic layout), left (Classic layout)
	dock ?DockPosition
	/// Default width of the panel in pixels.
	///
	/// Default: 240
	default_width ?PixelSetting
}

pub struct CommandPaletteSettingsContent implements IClone {
pub mut:
	/// Whether to use command history ranking for sorting in the command palette.
	///
	/// Default: true
	use_command_history ?bool
}

pub struct FileFinderSettingsContent implements IClone {
pub mut:
	/// Whether to show file icons in the file finder.
	///
	/// Default: true
	file_icons ?bool
	/// Determines how much space the file finder can take up in relation to the available window width.
	///
	/// Default: small
	modal_max_width ?ModalWidthContent
	/// Determines whether the file finder should skip focus for the active file in search results.
	///
	/// Default: true
	skip_focus_for_active_in_search ?bool
	/// Whether to use gitignored files when searching.
	/// Only the file Zed had indexed will be used, not necessary all the gitignored files.
	///
	/// Default: Smart
	include_ignored ?IncludeIgnoredContent
	/// Whether to include text channels in file finder results.
	///
	/// Default: false
	include_channels ?bool
	/// Whether to pre-fill the file finder's query with the text selected in the
	/// focused item (e.g. an editor or a terminal) when it is opened.
	///
	/// Default: false
	prefill_query_from_selection ?bool
}

pub struct CallHierarchySettingsContent implements IClone {
pub mut:
	/// Determines how much space the call hierarchy picker can take up in relation to the available window width.
	///
	/// Default: medium
	modal_max_width ?ModalWidthContent
}

pub struct VimSettingsContent implements IClone {
pub mut:
	default_mode                 ?ModeContent
	toggle_relative_line_numbers ?bool
	use_system_clipboard         ?UseSystemClipboard
	use_smartcase_find           ?bool
	use_regex_search             ?bool
	/// When enabled, the `:substitute` command replaces all matches in a line
	/// by default. The 'g' flag then toggles this behavior.,
	gdefault                   ?bool
	custom_digraphs            ?SharedStringMap
	highlight_on_yank_duration ?u64
	cursor_shape               ?CursorShapeSettings
	/// When enabled, edit predictions are shown in Vim normal mode.
	/// By default, edit predictions are only shown in insert and replace modes.
	show_edit_predictions_in_normal_mode ?bool
}

pub struct CursorShapeSettings implements IClone {
pub mut:
	/// Cursor shape for the normal mode.
	///
	/// Default: block
	normal ?CursorShape
	/// Cursor shape for the replace mode.
	///
	/// Default: underline
	replace ?CursorShape
	/// Cursor shape for the visual mode.
	///
	/// Default: block
	visual ?CursorShape
	/// Cursor shape for the insert mode.
	///
	/// The default value follows the primary cursor_shape.
	insert ?VimInsertModeCursorShape
}

pub struct JournalSettingsContent implements IClone {
pub mut:
	/// The path of the directory where journal entries are stored.
	///
	/// Default: `~`
	path ?string
	/// What format to display the hours in.
	///
	/// Default: hour12
	hour_format ?HourFormat
}

pub struct OutlinePanelSettingsContent implements IClone {
pub mut:
	/// Whether to show the outline panel button in the status bar.
	///
	/// Default: true
	button ?bool
	/// Customize default width (in pixels) taken by outline panel
	///
	/// Default: 240
	default_width ?PixelSetting
	/// The position of outline panel
	///
	/// Default: right (Agentic layout), left (Classic layout)
	dock ?DockSide
	/// Whether to show file icons in the outline panel.
	///
	/// Default: true
	file_icons ?bool
	/// What to show for directories in the outline panel.
	///
	/// Default: icon
	folder_indicator ?FolderIndicator
	/// Whether to show the git status in the outline panel.
	///
	/// Default: true
	git_status ?bool
	/// Amount of indentation (in pixels) for nested items.
	///
	/// Default: 20
	indent_size ?PixelSetting
	/// Whether to reveal it in the outline panel automatically,
	/// when a corresponding project entry becomes active.
	/// Gitignored entries are never auto revealed.
	///
	/// Default: true
	auto_reveal_entries ?bool
	/// Whether to fold directories automatically
	/// when directory has only one directory inside.
	///
	/// Default: true
	auto_fold_dirs ?bool
	/// Settings related to indent guides in the outline panel.
	indent_guides ?IndentGuidesSettingsContent
	/// Scrollbar-related settings
	scrollbar ?ScrollbarSettingsContent
	/// Default depth to expand outline items in the current file.
	/// The default depth to which outline entries are expanded on reveal.
	/// - Set to 0 to collapse all items that have children
	/// - Set to 1 or higher to collapse items at that depth or deeper
	///
	/// Default: 100
	expand_outlines_with_depth ?u64
	/// Whether to hide symbols, excerpts and search matches in the outline panel
	/// when a multi-buffer view (e.g. a diff or search results) is active,
	/// showing only files and directories.
	/// Does not affect single-file views.
	///
	/// Default: false
	multi_buffer_hide_symbols ?bool
}

pub struct IndentGuidesSettingsContent implements IClone {
pub mut:
	/// When to show the scrollbar in the outline panel.
	show ?ShowIndentGuides
}

pub struct MarkdownPreviewSettingsContent implements IClone {
pub mut:
	/// The name of a font to use for rendering in the markdown preview.
	/// Falls back to the UI font if unset.
	font_family ?themecontent.FontFamilyName
	/// The name of a font to use for code (code blocks and inline code) in the
	/// markdown preview. Falls back to the buffer font if unset.
	code_font_family ?themecontent.FontFamilyName
	/// The font size to use for rendering in the markdown preview.
	/// Falls back to the UI font size if unset.
	font_size ?themecontent.FontSize
	/// The theme to use for the markdown preview.
	/// Falls back to the main editor theme if unset.
	theme ?themecontent.ThemeSelection
	/// The weight of headings (H1 through H6) in the markdown preview, in CSS
	/// units from 100 to 900. Also applies to rendered Markdown cells in
	/// notebooks, which share the preview typography.
	///
	/// Default: 600
	heading_font_weight ?themecontent.FontWeightContent
	/// Whether to automatically open Markdown files in the preview.
	///
	/// Default: false
	open_markdown_files_in_preview ?bool
	/// Whether to limit the width of the rendered markdown content. When
	/// enabled, content is constrained to `max_width` and centered
	/// horizontally within the preview pane, for optimal readability.
	///
	/// Default: true
	limit_content_width ?bool
	/// The maximum width, in pixels, of the rendered markdown content when
	/// `limit_content_width` is enabled.
	///
	/// Default: 800
	max_width ?PixelSetting
}

pub struct ImageViewerSettingsContent implements IClone {
pub mut:
	/// The unit to use for displaying image file sizes.
	///
	/// Default: "binary"
	unit ?ImageFileSizeUnit
}

pub struct RemoteSettingsContent implements IClone {
pub mut:
	ssh_connections           ?[]SshConnection
	wsl_connections           ?[]WslConnection
	dev_container_connections ?[]DevContainerConnection
	read_ssh_config           ?bool
	use_podman                ?bool
	/// Whether to build dev container images with BuildKit.
	///
	/// When unset, Zed auto-detects BuildKit by probing for the `buildx` CLI
	/// plugin. Set to `false` to force the classic Docker builder, which is
	/// required for Docker-compatible engines that lack an integrated BuildKit
	/// (e.g. Apple Container via a Docker-API bridge), where BuildKit builds
	/// cannot resolve locally-built images.
	///
	/// Default: null (auto-detect)
	dev_container_use_buildkit ?bool
}

pub struct DevContainerConnection implements IClone {
pub mut:
	name          string
	remote_user   string
	container_id  string
	use_podman    bool
	extension_ids []string
	remote_env    map[string]string
}

pub struct SshConnection implements IClone {
pub mut:
	host     string
	username ?string
	port     ?u16
	args     []string
	projects RemoteProjectSet
	/// Name to use for this server in UI.
	nickname               ?string
	upload_binary_over_ssh ?bool
	port_forwards          ?[]SshPortForwardOption
	/// Timeout in seconds for SSH connection and downloading the remote server binary.
	/// Defaults to 10 seconds if not specified.
	connection_timeout ?u16
}

pub struct WslConnection implements IClone {
pub mut:
	distro_name string
	user        ?string
	projects    RemoteProjectSet
}

pub struct RemoteProject implements IClone {
pub mut:
	paths []string
}

pub struct SshPortForwardOption implements IClone {
pub mut:
	local_host  ?string
	local_port  u16
	remote_host ?string
	remote_port u16
}

pub struct ReplSettingsContent implements IClone {
pub mut:
	/// Maximum number of lines to keep in REPL's scrollback buffer.
	/// Clamped with [4, 256] range.
	///
	/// Default: 32
	max_lines ?u64
	/// Maximum number of columns to keep in REPL's scrollback buffer.
	/// Clamped with [20, 512] range.
	///
	/// Default: 128
	max_columns ?u64
	/// Whether to show small single-line outputs inline instead of in a block.
	///
	/// Default: true
	inline_output ?bool
	/// Maximum number of characters for an output to be shown inline.
	/// Only applies when `inline_output` is true.
	///
	/// Default: 50
	inline_output_max_length ?u64
	/// Maximum number of lines of output to display before scrolling.
	/// Set to 0 to disable output height limits.
	///
	/// Default: 0
	output_max_height_lines ?u64
}

pub struct TabSwitcherSettingsContent implements IClone {
pub mut:
	/// When false, files are not shown while cycling through the tab switcher.
	/// Only the confirmed file (when the modifier key is released) is shown and
	/// recorded in the MRU history.
	///
	/// Default: true
	show_file_preview ?bool
}

pub struct WhichKeySettingsContent implements IClone {
pub mut:
	/// Whether to show the which-key popup when holding down key combinations.
	/// When enabled, the pending keystrokes indicator remains visible, but its binding preview
	/// popover is disabled.
	///
	/// Default: false
	enabled ?bool
	/// Delay in milliseconds before showing the which-key popup.
	///
	/// Default: 1000
	delay_ms ?u64
}

pub struct ReleaseChannelOverrides implements IClone {
pub mut:
	dev     ?Box[SettingsContent]
	nightly ?Box[SettingsContent]
	preview ?Box[SettingsContent]
	stable  ?Box[SettingsContent]
}

pub struct PlatformOverrides implements IClone {
pub mut:
	macos   ?Box[SettingsContent]
	linux   ?Box[SettingsContent]
	windows ?Box[SettingsContent]
}
