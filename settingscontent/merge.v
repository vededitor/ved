module settingscontent

pub fn (mut value SettingsContent) merge_from(other &SettingsContent, host &SiblingCodecs) {
	value.project.merge_from(&other.project, host)
	mut inner := value.theme.as_ref().clone()
	inner.merge_from(other.theme.as_ref())
	value.theme = boxed(inner)
	value.extension.merge_from(&other.extension, host)
	value.workspace.merge_from(&other.workspace, host)
	value.editor.merge_from(&other.editor, host)
	value.remote.merge_from(&other.remote, host)
	if incoming := other.command_palette {
		if existing := value.command_palette {
			mut merged := existing.clone()
			merged.merge_from(&incoming, host)
			value.command_palette = merged
		} else {
			value.command_palette = incoming.clone()
		}
	}
	if incoming := other.file_finder {
		if existing := value.file_finder {
			mut merged := existing.clone()
			merged.merge_from(&incoming, host)
			value.file_finder = merged
		} else {
			value.file_finder = incoming.clone()
		}
	}
	if incoming := other.call_hierarchy {
		if existing := value.call_hierarchy {
			mut merged := existing.clone()
			merged.merge_from(&incoming, host)
			value.call_hierarchy = merged
		} else {
			value.call_hierarchy = incoming.clone()
		}
	}
	if incoming := other.git_panel {
		if existing := value.git_panel {
			mut merged := existing.clone()
			merged.merge_from(&incoming, host)
			value.git_panel = merged
		} else {
			value.git_panel = incoming.clone()
		}
	}
	if incoming := other.git_graph {
		if existing := value.git_graph {
			mut merged := existing.clone()
			merged.merge_from(&incoming, host)
			value.git_graph = merged
		} else {
			value.git_graph = incoming.clone()
		}
	}
	if incoming := other.tabs {
		if existing := value.tabs {
			mut merged := existing.clone()
			merged.merge_from(&incoming, host)
			value.tabs = merged
		} else {
			value.tabs = incoming.clone()
		}
	}
	if incoming := other.tab_bar {
		if existing := value.tab_bar {
			mut merged := existing.clone()
			merged.merge_from(&incoming, host)
			value.tab_bar = merged
		} else {
			value.tab_bar = incoming.clone()
		}
	}
	if incoming := other.tab_switcher {
		if existing := value.tab_switcher {
			mut merged := existing.clone()
			merged.merge_from(&incoming, host)
			value.tab_switcher = merged
		} else {
			value.tab_switcher = incoming.clone()
		}
	}
	if incoming := other.status_bar {
		if existing := value.status_bar {
			mut merged := existing.clone()
			merged.merge_from(&incoming, host)
			value.status_bar = merged
		} else {
			value.status_bar = incoming.clone()
		}
	}
	if incoming := other.preview_tabs {
		if existing := value.preview_tabs {
			mut merged := existing.clone()
			merged.merge_from(&incoming, host)
			value.preview_tabs = merged
		} else {
			value.preview_tabs = incoming.clone()
		}
	}
	if incoming := other.agent {
		if existing := value.agent {
			mut merged := existing.clone()
			merged.merge_from(&incoming, host)
			value.agent = merged
		} else {
			value.agent = incoming.clone()
		}
	}
	if incoming := other.agent_servers {
		if existing := value.agent_servers {
			mut merged := existing.clone()
			merged.merge_from(&incoming, host)
			value.agent_servers = merged
		} else {
			value.agent_servers = incoming.clone()
		}
	}
	if incoming := other.audio {
		if existing := value.audio {
			mut merged := existing.clone()
			merged.merge_from(&incoming, host)
			value.audio = merged
		} else {
			value.audio = incoming.clone()
		}
	}
	if incoming := other.auto_update {
		value.auto_update = incoming
	}
	if incoming := other.base_keymap {
		value.base_keymap = incoming
	}
	if incoming := other.collaboration_panel {
		if existing := value.collaboration_panel {
			mut merged := existing.clone()
			merged.merge_from(&incoming, host)
			value.collaboration_panel = merged
		} else {
			value.collaboration_panel = incoming.clone()
		}
	}
	if incoming := other.debugger {
		if existing := value.debugger {
			mut merged := existing.clone()
			merged.merge_from(&incoming, host)
			value.debugger = merged
		} else {
			value.debugger = incoming.clone()
		}
	}
	if incoming := other.diagnostics {
		if existing := value.diagnostics {
			mut merged := existing.clone()
			merged.merge_from(&incoming, host)
			value.diagnostics = merged
		} else {
			value.diagnostics = incoming.clone()
		}
	}
	if incoming := other.git {
		if existing := value.git {
			mut merged := existing.clone()
			merged.merge_from(&incoming, host)
			value.git = merged
		} else {
			value.git = incoming.clone()
		}
	}
	if incoming := other.global_lsp_settings {
		if existing := value.global_lsp_settings {
			mut merged := existing.clone()
			merged.merge_from(&incoming, host)
			value.global_lsp_settings = merged
		} else {
			value.global_lsp_settings = incoming.clone()
		}
	}
	if incoming := other.image_viewer {
		if existing := value.image_viewer {
			mut merged := existing.clone()
			merged.merge_from(&incoming, host)
			value.image_viewer = merged
		} else {
			value.image_viewer = incoming.clone()
		}
	}
	if incoming := other.markdown_preview {
		if existing := value.markdown_preview {
			mut merged := existing.clone()
			merged.merge_from(&incoming, host)
			value.markdown_preview = merged
		} else {
			value.markdown_preview = incoming.clone()
		}
	}
	if incoming := other.repl {
		if existing := value.repl {
			mut merged := existing.clone()
			merged.merge_from(&incoming, host)
			value.repl = merged
		} else {
			value.repl = incoming.clone()
		}
	}
	if incoming := other.helix_mode {
		value.helix_mode = incoming
	}
	if incoming := other.hide_mouse {
		value.hide_mouse = incoming
	}
	if incoming := other.journal {
		if existing := value.journal {
			mut merged := existing.clone()
			merged.merge_from(&incoming, host)
			value.journal = merged
		} else {
			value.journal = incoming.clone()
		}
	}
	if incoming := other.log {
		if existing := value.log {
			mut merged := existing.clone()
			for key, item in &incoming { merged[key.clone()] = item.clone() }
			value.log = merged
		} else {
			value.log = incoming.clone()
		}
	}
	if incoming := other.line_indicator_format {
		value.line_indicator_format = incoming
	}
	if incoming := other.language_models {
		if existing := value.language_models {
			mut merged := existing.clone()
			merged.merge_from(&incoming, host)
			value.language_models = merged
		} else {
			value.language_models = incoming.clone()
		}
	}
	if incoming := other.copilot {
		if existing := value.copilot {
			mut merged := existing.clone()
			merged.merge_from(&incoming)
			value.copilot = merged
		} else {
			value.copilot = incoming.clone()
		}
	}
	if incoming := other.outline_panel {
		if existing := value.outline_panel {
			mut merged := existing.clone()
			merged.merge_from(&incoming, host)
			value.outline_panel = merged
		} else {
			value.outline_panel = incoming.clone()
		}
	}
	if incoming := other.project_panel {
		if existing := value.project_panel {
			mut merged := existing.clone()
			merged.merge_from(&incoming, host)
			value.project_panel = merged
		} else {
			value.project_panel = incoming.clone()
		}
	}
	if incoming := other.node {
		if existing := value.node {
			mut merged := existing.clone()
			merged.merge_from(&incoming, host)
			value.node = merged
		} else {
			value.node = incoming.clone()
		}
	}
	if incoming := other.proxy {
		value.proxy = incoming.clone()
	}
	if incoming := other.reduce_motion {
		value.reduce_motion = incoming
	}
	if incoming := other.server_url {
		value.server_url = incoming.clone()
	}
	if incoming := other.credentials_url {
		value.credentials_url = incoming.clone()
	}
	if incoming := other.session {
		if existing := value.session {
			mut merged := existing.clone()
			merged.merge_from(&incoming, host)
			value.session = merged
		} else {
			value.session = incoming.clone()
		}
	}
	if incoming := other.telemetry {
		if existing := value.telemetry {
			mut merged := existing.clone()
			merged.merge_from(&incoming, host)
			value.telemetry = merged
		} else {
			value.telemetry = incoming.clone()
		}
	}
	if incoming := other.terminal {
		if existing := value.terminal {
			mut merged := existing.clone()
			merged.merge_from(&incoming, host)
			value.terminal = merged
		} else {
			value.terminal = incoming.clone()
		}
	}
	if incoming := other.title_bar {
		if existing := value.title_bar {
			mut merged := existing.clone()
			merged.merge_from(&incoming, host)
			value.title_bar = merged
		} else {
			value.title_bar = incoming.clone()
		}
	}
	if incoming := other.vim_mode {
		value.vim_mode = incoming
	}
	if incoming := other.calls {
		if existing := value.calls {
			mut merged := existing.clone()
			merged.merge_from(&incoming, host)
			value.calls = merged
		} else {
			value.calls = incoming.clone()
		}
	}
	if incoming := other.which_key {
		if existing := value.which_key {
			mut merged := existing.clone()
			merged.merge_from(&incoming, host)
			value.which_key = merged
		} else {
			value.which_key = incoming.clone()
		}
	}
	if incoming := other.vim {
		if existing := value.vim {
			mut merged := existing.clone()
			merged.merge_from(&incoming, host)
			value.vim = merged
		} else {
			value.vim = incoming.clone()
		}
	}
	if incoming := other.modeline_lines {
		value.modeline_lines = incoming
	}
	if incoming := other.feature_flags {
		if existing := value.feature_flags {
			mut merged := existing.clone()
			merged.merge_from(&incoming)
			value.feature_flags = merged
		} else {
			value.feature_flags = incoming.clone()
		}
	}
	if incoming := other.instrumentation {
		if existing := value.instrumentation {
			mut merged := existing.clone()
			merged.merge_from(&incoming, host)
			value.instrumentation = merged
		} else {
			value.instrumentation = incoming.clone()
		}
	}
}

pub fn (mut value InstrumentationSettingsContent) merge_from(other &InstrumentationSettingsContent, host &SiblingCodecs) {
	if incoming := other.performance_profiler {
		if existing := value.performance_profiler {
			mut merged := existing.clone()
			merged.merge_from(&incoming, host)
			value.performance_profiler = merged
		} else {
			value.performance_profiler = incoming.clone()
		}
	}
}

pub fn (mut value PerformanceProfilerSettingsContent) merge_from(other &PerformanceProfilerSettingsContent, host &SiblingCodecs) {
	if incoming := other.enabled {
		value.enabled = incoming
	}
}

pub fn (mut value SettingsProfile) merge_from(other &SettingsProfile, host &SiblingCodecs) {
	value.base = other.base
	mut inner := value.settings.as_ref().clone()
	inner.merge_from(other.settings.as_ref(), host)
	value.settings = boxed(inner)
}

pub fn (mut value UserSettingsContent) merge_from(other &UserSettingsContent, host &SiblingCodecs) {
	mut inner := value.content.as_ref().clone()
	inner.merge_from(other.content.as_ref(), host)
	value.content = boxed(inner)
	value.release_channel_overrides.merge_from(&other.release_channel_overrides, host)
	value.platform_overrides.merge_from(&other.platform_overrides, host)
	value.profiles.merge_from(&other.profiles, host)
}

pub fn (mut value ExtensionsSettingsContent) merge_from(other &ExtensionsSettingsContent, host &SiblingCodecs) {
	value.all_languages.merge_from(&other.all_languages)
}

pub fn (mut value AudioSettingsContent) merge_from(other &AudioSettingsContent, host &SiblingCodecs) {
	if incoming := other.output_audio_device {
		if existing := value.output_audio_device {
			mut merged := existing.clone()
			merged.merge_from(&incoming)
			value.output_audio_device = merged
		} else {
			value.output_audio_device = incoming.clone()
		}
	}
	if incoming := other.input_audio_device {
		if existing := value.input_audio_device {
			mut merged := existing.clone()
			merged.merge_from(&incoming)
			value.input_audio_device = merged
		} else {
			value.input_audio_device = incoming.clone()
		}
	}
}

pub fn (mut value TelemetrySettingsContent) merge_from(other &TelemetrySettingsContent, host &SiblingCodecs) {
	if incoming := other.diagnostics {
		value.diagnostics = incoming
	}
	if incoming := other.metrics {
		value.metrics = incoming
	}
	if incoming := other.anthropic_retention {
		value.anthropic_retention = incoming
	}
}

pub fn (mut value DebuggerSettingsContent) merge_from(other &DebuggerSettingsContent, host &SiblingCodecs) {
	if incoming := other.stepping_granularity {
		value.stepping_granularity = incoming
	}
	if incoming := other.save_breakpoints {
		value.save_breakpoints = incoming
	}
	if incoming := other.button {
		value.button = incoming
	}
	if incoming := other.timeout {
		value.timeout = incoming
	}
	if incoming := other.log_dap_communications {
		value.log_dap_communications = incoming
	}
	if incoming := other.format_dap_log_messages {
		value.format_dap_log_messages = incoming
	}
	if incoming := other.dock {
		value.dock = incoming
	}
	if incoming := other.default_width {
		value.default_width = incoming
	}
	if incoming := other.default_height {
		value.default_height = incoming
	}
}

pub fn (mut value CallSettingsContent) merge_from(other &CallSettingsContent, host &SiblingCodecs) {
	if incoming := other.mute_on_join {
		value.mute_on_join = incoming
	}
	if incoming := other.share_on_join {
		value.share_on_join = incoming
	}
}

pub fn (mut value GitPanelSettingsContent) merge_from(other &GitPanelSettingsContent, host &SiblingCodecs) {
	if incoming := other.date_style {
		if existing := value.date_style {
			mut merged := existing.clone()
			merged.merge_from(&incoming, host)
			value.date_style = merged
		} else {
			value.date_style = incoming.clone()
		}
	}
	if incoming := other.button {
		value.button = incoming
	}
	if incoming := other.dock {
		value.dock = incoming
	}
	if incoming := other.default_width {
		value.default_width = incoming
	}
	if incoming := other.status_style {
		value.status_style = incoming
	}
	if incoming := other.file_icons {
		value.file_icons = incoming
	}
	if incoming := other.folder_indicator {
		if existing := value.folder_indicator {
			mut merged := existing.clone()
			merged.merge_from(&incoming, host)
			value.folder_indicator = merged
		} else {
			value.folder_indicator = incoming.clone()
		}
	}
	if incoming := other.scrollbar {
		if existing := value.scrollbar {
			mut merged := existing.clone()
			merged.merge_from(&incoming, host)
			value.scrollbar = merged
		} else {
			value.scrollbar = incoming.clone()
		}
	}
	if incoming := other.fallback_branch_name {
		value.fallback_branch_name = incoming.clone()
	}
	if incoming := other.sort_by {
		value.sort_by = incoming
	}
	if incoming := other.group_by {
		value.group_by = incoming
	}
	if incoming := other.collapse_untracked_diff {
		value.collapse_untracked_diff = incoming
	}
	if incoming := other.tree_view {
		value.tree_view = incoming
	}
	if incoming := other.diff_stats {
		value.diff_stats = incoming
	}
	if incoming := other.show_count_badge {
		value.show_count_badge = incoming
	}
	if incoming := other.starts_open {
		value.starts_open = incoming
	}
	if incoming := other.commit_title_max_length {
		value.commit_title_max_length = incoming
	}
	if incoming := other.entry_primary_click_action {
		value.entry_primary_click_action = incoming
	}
	if incoming := other.commit_editor {
		value.commit_editor = incoming
	}
}

pub fn (mut value GitGraphSettingsContent) merge_from(other &GitGraphSettingsContent, host &SiblingCodecs) {
	if incoming := other.date_style {
		if existing := value.date_style {
			mut merged := existing.clone()
			merged.merge_from(&incoming, host)
			value.date_style = merged
		} else {
			value.date_style = incoming.clone()
		}
	}
}

pub fn (mut value ScrollbarSettings) merge_from(other &ScrollbarSettings, host &SiblingCodecs) {
	if incoming := other.show {
		if existing := value.show {
			mut merged := existing.clone()
			merged.merge_from(&incoming, host)
			value.show = merged
		} else {
			value.show = incoming.clone()
		}
	}
}

pub fn (mut value PanelSettingsContent) merge_from(other &PanelSettingsContent, host &SiblingCodecs) {
	if incoming := other.button {
		value.button = incoming
	}
	if incoming := other.dock {
		value.dock = incoming
	}
	if incoming := other.default_width {
		value.default_width = incoming
	}
}

pub fn (mut value CommandPaletteSettingsContent) merge_from(other &CommandPaletteSettingsContent, host &SiblingCodecs) {
	if incoming := other.use_command_history {
		value.use_command_history = incoming
	}
}

pub fn (mut value FileFinderSettingsContent) merge_from(other &FileFinderSettingsContent, host &SiblingCodecs) {
	if incoming := other.file_icons {
		value.file_icons = incoming
	}
	if incoming := other.modal_max_width {
		value.modal_max_width = incoming
	}
	if incoming := other.skip_focus_for_active_in_search {
		value.skip_focus_for_active_in_search = incoming
	}
	if incoming := other.include_ignored {
		value.include_ignored = incoming
	}
	if incoming := other.include_channels {
		value.include_channels = incoming
	}
	if incoming := other.prefill_query_from_selection {
		value.prefill_query_from_selection = incoming
	}
}

pub fn (mut value CallHierarchySettingsContent) merge_from(other &CallHierarchySettingsContent, host &SiblingCodecs) {
	if incoming := other.modal_max_width {
		value.modal_max_width = incoming
	}
}

pub fn (mut value VimSettingsContent) merge_from(other &VimSettingsContent, host &SiblingCodecs) {
	if incoming := other.default_mode {
		value.default_mode = incoming
	}
	if incoming := other.toggle_relative_line_numbers {
		value.toggle_relative_line_numbers = incoming
	}
	if incoming := other.use_system_clipboard {
		value.use_system_clipboard = incoming
	}
	if incoming := other.use_smartcase_find {
		value.use_smartcase_find = incoming
	}
	if incoming := other.use_regex_search {
		value.use_regex_search = incoming
	}
	if incoming := other.gdefault {
		value.gdefault = incoming
	}
	if incoming := other.custom_digraphs {
		if existing := value.custom_digraphs {
			mut merged := existing.clone()
			merged.merge_from(&incoming)
			value.custom_digraphs = merged
		} else {
			value.custom_digraphs = incoming.clone()
		}
	}
	if incoming := other.highlight_on_yank_duration {
		value.highlight_on_yank_duration = incoming
	}
	if incoming := other.cursor_shape {
		if existing := value.cursor_shape {
			mut merged := existing.clone()
			merged.merge_from(&incoming, host)
			value.cursor_shape = merged
		} else {
			value.cursor_shape = incoming.clone()
		}
	}
	if incoming := other.show_edit_predictions_in_normal_mode {
		value.show_edit_predictions_in_normal_mode = incoming
	}
}

pub fn (mut value CursorShapeSettings) merge_from(other &CursorShapeSettings, host &SiblingCodecs) {
	if incoming := other.normal {
		if existing := value.normal {
			mut merged := existing.clone()
			merged.merge_from(&incoming, host)
			value.normal = merged
		} else {
			value.normal = incoming.clone()
		}
	}
	if incoming := other.replace {
		if existing := value.replace {
			mut merged := existing.clone()
			merged.merge_from(&incoming, host)
			value.replace = merged
		} else {
			value.replace = incoming.clone()
		}
	}
	if incoming := other.visual {
		if existing := value.visual {
			mut merged := existing.clone()
			merged.merge_from(&incoming, host)
			value.visual = merged
		} else {
			value.visual = incoming.clone()
		}
	}
	if incoming := other.insert {
		value.insert = incoming
	}
}

pub fn (mut value JournalSettingsContent) merge_from(other &JournalSettingsContent, host &SiblingCodecs) {
	if incoming := other.path {
		value.path = incoming.clone()
	}
	if incoming := other.hour_format {
		value.hour_format = incoming
	}
}

pub fn (mut value OutlinePanelSettingsContent) merge_from(other &OutlinePanelSettingsContent, host &SiblingCodecs) {
	if incoming := other.button {
		value.button = incoming
	}
	if incoming := other.default_width {
		value.default_width = incoming
	}
	if incoming := other.dock {
		value.dock = incoming
	}
	if incoming := other.file_icons {
		value.file_icons = incoming
	}
	if incoming := other.folder_indicator {
		if existing := value.folder_indicator {
			mut merged := existing.clone()
			merged.merge_from(&incoming, host)
			value.folder_indicator = merged
		} else {
			value.folder_indicator = incoming.clone()
		}
	}
	if incoming := other.git_status {
		value.git_status = incoming
	}
	if incoming := other.indent_size {
		value.indent_size = incoming
	}
	if incoming := other.auto_reveal_entries {
		value.auto_reveal_entries = incoming
	}
	if incoming := other.auto_fold_dirs {
		value.auto_fold_dirs = incoming
	}
	if incoming := other.indent_guides {
		if existing := value.indent_guides {
			mut merged := existing.clone()
			merged.merge_from(&incoming, host)
			value.indent_guides = merged
		} else {
			value.indent_guides = incoming.clone()
		}
	}
	if incoming := other.scrollbar {
		if existing := value.scrollbar {
			mut merged := existing.clone()
			merged.merge_from(&incoming, host)
			value.scrollbar = merged
		} else {
			value.scrollbar = incoming.clone()
		}
	}
	if incoming := other.expand_outlines_with_depth {
		value.expand_outlines_with_depth = incoming
	}
	if incoming := other.multi_buffer_hide_symbols {
		value.multi_buffer_hide_symbols = incoming
	}
}

pub fn (mut value IndentGuidesSettingsContent) merge_from(other &IndentGuidesSettingsContent, host &SiblingCodecs) {
	if incoming := other.show {
		value.show = incoming
	}
}

pub fn (mut value MarkdownPreviewSettingsContent) merge_from(other &MarkdownPreviewSettingsContent, host &SiblingCodecs) {
	if incoming := other.font_family {
		if existing := value.font_family {
			mut merged := existing.clone()
			merged.merge_from(&incoming)
			value.font_family = merged
		} else {
			value.font_family = incoming.clone()
		}
	}
	if incoming := other.code_font_family {
		if existing := value.code_font_family {
			mut merged := existing.clone()
			merged.merge_from(&incoming)
			value.code_font_family = merged
		} else {
			value.code_font_family = incoming.clone()
		}
	}
	if incoming := other.font_size {
		value.font_size = incoming
	}
	if incoming := other.theme {
		if existing := value.theme {
			mut merged := existing.clone()
			merged.merge_from(&incoming)
			value.theme = merged
		} else {
			value.theme = incoming.clone()
		}
	}
	if incoming := other.heading_font_weight {
		value.heading_font_weight = incoming
	}
	if incoming := other.open_markdown_files_in_preview {
		value.open_markdown_files_in_preview = incoming
	}
	if incoming := other.limit_content_width {
		value.limit_content_width = incoming
	}
	if incoming := other.max_width {
		value.max_width = incoming
	}
}

pub fn (mut value ImageViewerSettingsContent) merge_from(other &ImageViewerSettingsContent, host &SiblingCodecs) {
	if incoming := other.unit {
		value.unit = incoming
	}
}

pub fn (mut value RemoteSettingsContent) merge_from(other &RemoteSettingsContent, host &SiblingCodecs) {
	if incoming := other.ssh_connections {
		value.ssh_connections = incoming.clone()
	}
	if incoming := other.wsl_connections {
		value.wsl_connections = incoming.clone()
	}
	if incoming := other.dev_container_connections {
		value.dev_container_connections = incoming.clone()
	}
	if incoming := other.read_ssh_config {
		value.read_ssh_config = incoming
	}
	if incoming := other.use_podman {
		value.use_podman = incoming
	}
	if incoming := other.dev_container_use_buildkit {
		value.dev_container_use_buildkit = incoming
	}
}

pub fn (mut value DevContainerConnection) merge_from(other &DevContainerConnection, host &SiblingCodecs) {
	value.name = other.name.clone()
	value.remote_user = other.remote_user.clone()
	value.container_id = other.container_id.clone()
	value.use_podman = other.use_podman
	value.extension_ids = other.extension_ids.clone()
	for key, item in &other.remote_env { value.remote_env[key.clone()] = item.clone() }
}

pub fn (mut value SshConnection) merge_from(other &SshConnection, host &SiblingCodecs) {
	value.host = other.host.clone()
	if incoming := other.username {
		value.username = incoming.clone()
	}
	if incoming := other.port {
		value.port = incoming
	}
	value.args = other.args.clone()
	value.projects.merge_from(&other.projects, host)
	if incoming := other.nickname {
		value.nickname = incoming.clone()
	}
	if incoming := other.upload_binary_over_ssh {
		value.upload_binary_over_ssh = incoming
	}
	if incoming := other.port_forwards {
		value.port_forwards = incoming.clone()
	}
	if incoming := other.connection_timeout {
		value.connection_timeout = incoming
	}
}

pub fn (mut value WslConnection) merge_from(other &WslConnection, host &SiblingCodecs) {
	value.distro_name = other.distro_name.clone()
	if incoming := other.user {
		value.user = incoming.clone()
	}
	value.projects.merge_from(&other.projects, host)
}

pub fn (mut value RemoteProject) merge_from(other &RemoteProject, host &SiblingCodecs) {
	value.paths = other.paths.clone()
}

pub fn (mut value SshPortForwardOption) merge_from(other &SshPortForwardOption, host &SiblingCodecs) {
	if incoming := other.local_host {
		value.local_host = incoming.clone()
	}
	value.local_port = other.local_port
	if incoming := other.remote_host {
		value.remote_host = incoming.clone()
	}
	value.remote_port = other.remote_port
}

pub fn (mut value ReplSettingsContent) merge_from(other &ReplSettingsContent, host &SiblingCodecs) {
	if incoming := other.max_lines {
		value.max_lines = incoming
	}
	if incoming := other.max_columns {
		value.max_columns = incoming
	}
	if incoming := other.inline_output {
		value.inline_output = incoming
	}
	if incoming := other.inline_output_max_length {
		value.inline_output_max_length = incoming
	}
	if incoming := other.output_max_height_lines {
		value.output_max_height_lines = incoming
	}
}

pub fn (mut value TabSwitcherSettingsContent) merge_from(other &TabSwitcherSettingsContent, host &SiblingCodecs) {
	if incoming := other.show_file_preview {
		value.show_file_preview = incoming
	}
}

pub fn (mut value WhichKeySettingsContent) merge_from(other &WhichKeySettingsContent, host &SiblingCodecs) {
	if incoming := other.enabled {
		value.enabled = incoming
	}
	if incoming := other.delay_ms {
		value.delay_ms = incoming
	}
}

pub fn (mut value ReleaseChannelOverrides) merge_from(other &ReleaseChannelOverrides, host &SiblingCodecs) {
	if incoming := other.dev {
		if existing := value.dev {
			mut merged := existing.clone()
			mut inner := merged.as_ref().clone()
			inner.merge_from(incoming.as_ref(), host)
			merged = boxed(inner)
			value.dev = merged
		} else {
			value.dev = incoming.clone()
		}
	}
	if incoming := other.nightly {
		if existing := value.nightly {
			mut merged := existing.clone()
			mut inner := merged.as_ref().clone()
			inner.merge_from(incoming.as_ref(), host)
			merged = boxed(inner)
			value.nightly = merged
		} else {
			value.nightly = incoming.clone()
		}
	}
	if incoming := other.preview {
		if existing := value.preview {
			mut merged := existing.clone()
			mut inner := merged.as_ref().clone()
			inner.merge_from(incoming.as_ref(), host)
			merged = boxed(inner)
			value.preview = merged
		} else {
			value.preview = incoming.clone()
		}
	}
	if incoming := other.stable {
		if existing := value.stable {
			mut merged := existing.clone()
			mut inner := merged.as_ref().clone()
			inner.merge_from(incoming.as_ref(), host)
			merged = boxed(inner)
			value.stable = merged
		} else {
			value.stable = incoming.clone()
		}
	}
}

pub fn (mut value PlatformOverrides) merge_from(other &PlatformOverrides, host &SiblingCodecs) {
	if incoming := other.macos {
		if existing := value.macos {
			mut merged := existing.clone()
			mut inner := merged.as_ref().clone()
			inner.merge_from(incoming.as_ref(), host)
			merged = boxed(inner)
			value.macos = merged
		} else {
			value.macos = incoming.clone()
		}
	}
	if incoming := other.linux {
		if existing := value.linux {
			mut merged := existing.clone()
			mut inner := merged.as_ref().clone()
			inner.merge_from(incoming.as_ref(), host)
			merged = boxed(inner)
			value.linux = merged
		} else {
			value.linux = incoming.clone()
		}
	}
	if incoming := other.windows {
		if existing := value.windows {
			mut merged := existing.clone()
			mut inner := merged.as_ref().clone()
			inner.merge_from(incoming.as_ref(), host)
			merged = boxed(inner)
			value.windows = merged
		} else {
			value.windows = incoming.clone()
		}
	}
}
