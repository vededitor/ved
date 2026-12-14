// SPDX-License-Identifier: GPL-3.0-or-later
// Generated from pinned project.rs by generate_types.py.
module projectcontent

pub fn (mut value ScanSymlinksSetting) merge_from(other &ScanSymlinksSetting) { value = *other }

pub fn (mut value SemanticTokenFontWeight) merge_from(other &SemanticTokenFontWeight) {
	value = *other
}

pub fn (mut value SemanticTokenFontStyle) merge_from(other &SemanticTokenFontStyle) {
	value = *other
}

pub fn (mut value GitGutterSetting) merge_from(other &GitGutterSetting) { value = *other }

pub fn (mut value InlineBlameLocation) merge_from(other &InlineBlameLocation) { value = *other }

pub fn (mut value GitDateStyle) merge_from(other &GitDateStyle) { value = *other }

pub fn (mut value GitHunkStyleSetting) merge_from(other &GitHunkStyleSetting) { value = *other }

pub fn (mut value GitDiffBaseSetting) merge_from(other &GitDiffBaseSetting) { value = *other }

pub fn (mut value GitPathStyle) merge_from(other &GitPathStyle) { value = *other }

pub fn (mut value DirenvSettings) merge_from(other &DirenvSettings) { value = *other }

pub fn (mut value DiagnosticSeverityContent) merge_from(other &DiagnosticSeverityContent) {
	value = *other
}

pub fn (mut value GitHostingProviderKind) merge_from(other &GitHostingProviderKind) {
	value = *other
}

pub fn (mut value ProjectSettingsContent) merge_from(other &ProjectSettingsContent) {
	value.all_languages.merge_from(&other.all_languages)
	value.worktree.merge_from(&other.worktree)
	value.lsp.merge_from(&other.lsp)
	if incoming := other.terminal {
		if existing := value.terminal {
			mut combined := existing.clone()
			combined.merge_from(&incoming)
			value.terminal = combined
		} else {
			value.terminal = incoming.clone()
		}
	}
	for key, item in &other.dap {
		if prior := value.dap[key] {
			mut combined := prior.clone()
			combined.merge_from(item)
			value.dap[key.clone()] = combined
		} else {
			value.dap[key.clone()] = item.clone()
		}
	}
	for key, item in &other.context_servers {
		if prior := value.context_servers[key] {
			mut combined := prior.clone()
			combined.merge_from(item)
			value.context_servers[key.clone()] = combined
		} else {
			value.context_servers[key.clone()] = item.clone()
		}
	}
	if incoming := other.context_server_timeout {
		value.context_server_timeout = incoming
	}
	if incoming := other.load_direnv {
		value.load_direnv = incoming
	}
	if incoming := other.git_hosting_providers {
		if existing := value.git_hosting_providers {
			mut combined := existing.clone()
			combined.merge_from(&incoming)
			value.git_hosting_providers = combined
		} else {
			value.git_hosting_providers = incoming.clone()
		}
	}
	if incoming := other.disable_ai {
		if existing := value.disable_ai {
			mut combined := existing.clone()
			combined.merge_from(&incoming)
			value.disable_ai = combined
		} else {
			value.disable_ai = incoming.clone()
		}
	}
}

pub fn (mut value WorktreeSettingsContent) merge_from(other &WorktreeSettingsContent) {
	value.prevent_sharing_in_public_channels = other.prevent_sharing_in_public_channels
	if incoming := other.file_scan_exclusions {
		if existing := value.file_scan_exclusions {
			mut combined := existing.clone()
			combined.merge_from(&incoming)
			value.file_scan_exclusions = combined
		} else {
			value.file_scan_exclusions = incoming.clone()
		}
	}
	if incoming := other.file_scan_inclusions {
		if existing := value.file_scan_inclusions {
			mut combined := existing.clone()
			combined.merge_from(&incoming)
			value.file_scan_inclusions = combined
		} else {
			value.file_scan_inclusions = incoming.clone()
		}
	}
	if incoming := other.scan_symlinks {
		value.scan_symlinks = incoming
	}
	if incoming := other.file_scan_depth {
		value.file_scan_depth = incoming
	}
	if incoming := other.private_files {
		if existing := value.private_files {
			mut combined := existing.clone()
			combined.merge_from(&incoming)
			value.private_files = combined
		} else {
			value.private_files = incoming.clone()
		}
	}
	if incoming := other.hidden_files {
		if existing := value.hidden_files {
			mut combined := existing.clone()
			combined.merge_from(&incoming)
			value.hidden_files = combined
		} else {
			value.hidden_files = incoming.clone()
		}
	}
	if incoming := other.read_only_files {
		if existing := value.read_only_files {
			mut combined := existing.clone()
			combined.merge_from(&incoming)
			value.read_only_files = combined
		} else {
			value.read_only_files = incoming.clone()
		}
	}
}

pub fn (mut value LspSettings) merge_from(other &LspSettings) {
	if incoming := other.binary {
		if existing := value.binary {
			mut combined := existing.clone()
			combined.merge_from(&incoming)
			value.binary = combined
		} else {
			value.binary = incoming.clone()
		}
	}
	if incoming := other.initialization_options {
		if existing := value.initialization_options {
			mut combined := existing.clone()
			combined.merge_from(&incoming)
			value.initialization_options = combined
		} else {
			value.initialization_options = incoming.clone()
		}
	}
	if incoming := other.settings {
		if existing := value.settings {
			mut combined := existing.clone()
			combined.merge_from(&incoming)
			value.settings = combined
		} else {
			value.settings = incoming.clone()
		}
	}
	value.enable_lsp_tasks = other.enable_lsp_tasks
	if incoming := other.fetch {
		if existing := value.fetch {
			mut combined := existing.clone()
			combined.merge_from(&incoming)
			value.fetch = combined
		} else {
			value.fetch = incoming.clone()
		}
	}
}

pub fn (mut value BinarySettings) merge_from(other &BinarySettings) {
	if incoming := other.path {
		value.path = incoming.clone()
	}
	if incoming := other.arguments {
		value.arguments = incoming.clone()
	}
	if incoming := other.env {
		if existing := value.env {
			mut combined := existing.clone()
			for key, item in &incoming { combined[key.clone()] = item.clone() }
			value.env = combined
		} else {
			value.env = incoming.clone()
		}
	}
	if incoming := other.ignore_system_version {
		value.ignore_system_version = incoming
	}
}

pub fn (mut value FetchSettings) merge_from(other &FetchSettings) {
	if incoming := other.pre_release {
		value.pre_release = incoming
	}
}

pub fn (mut value GlobalLspSettingsContent) merge_from(other &GlobalLspSettingsContent) {
	if incoming := other.button {
		value.button = incoming
	}
	if incoming := other.request_timeout {
		value.request_timeout = incoming
	}
	if incoming := other.max_buffer_line_length {
		value.max_buffer_line_length = incoming
	}
	if incoming := other.notifications {
		if existing := value.notifications {
			mut combined := existing.clone()
			combined.merge_from(&incoming)
			value.notifications = combined
		} else {
			value.notifications = incoming.clone()
		}
	}
	if incoming := other.semantic_token_rules {
		if existing := value.semantic_token_rules {
			mut combined := existing.clone()
			combined.merge_from(&incoming)
			value.semantic_token_rules = combined
		} else {
			value.semantic_token_rules = incoming.clone()
		}
	}
}

pub fn (mut value LspNotificationSettingsContent) merge_from(other &LspNotificationSettingsContent) {
	if incoming := other.dismiss_timeout_ms {
		value.dismiss_timeout_ms = incoming
	}
}

pub fn (mut value SemanticTokenRule) merge_from(other &SemanticTokenRule) {
	if incoming := other.token_type {
		value.token_type = incoming.clone()
	}
	value.token_modifiers = other.token_modifiers.clone()
	value.style = other.style.clone()
	if incoming := other.foreground_color {
		if existing := value.foreground_color {
			mut combined := existing.clone()
			combined.merge_from(&incoming)
			value.foreground_color = combined
		} else {
			value.foreground_color = incoming.clone()
		}
	}
	if incoming := other.background_color {
		if existing := value.background_color {
			mut combined := existing.clone()
			combined.merge_from(&incoming)
			value.background_color = combined
		} else {
			value.background_color = incoming.clone()
		}
	}
	if incoming := other.underline {
		if existing := value.underline {
			mut combined := existing.clone()
			combined.merge_from(&incoming)
			value.underline = combined
		} else {
			value.underline = incoming.clone()
		}
	}
	if incoming := other.strikethrough {
		if existing := value.strikethrough {
			mut combined := existing.clone()
			combined.merge_from(&incoming)
			value.strikethrough = combined
		} else {
			value.strikethrough = incoming.clone()
		}
	}
	if incoming := other.font_weight {
		value.font_weight = incoming
	}
	if incoming := other.font_style {
		value.font_style = incoming
	}
}

pub fn (mut value DapSettingsContent) merge_from(other &DapSettingsContent) {
	if incoming := other.binary {
		value.binary = incoming.clone()
	}
	if incoming := other.args {
		value.args = incoming.clone()
	}
	if incoming := other.env {
		if existing := value.env {
			mut combined := existing.clone()
			for key, item in &incoming { combined[key.clone()] = item.clone() }
			value.env = combined
		} else {
			value.env = incoming.clone()
		}
	}
}

pub fn (mut value SessionSettingsContent) merge_from(other &SessionSettingsContent) {
	if incoming := other.restore_unsaved_buffers {
		value.restore_unsaved_buffers = incoming
	}
	if incoming := other.trust_all_worktrees {
		value.trust_all_worktrees = incoming
	}
}

pub fn (mut value OAuthClientSettings) merge_from(other &OAuthClientSettings) {
	value.client_id = other.client_id.clone()
	if incoming := other.client_secret {
		value.client_secret = incoming.clone()
	}
}

pub fn (mut value ContextServerCommand) merge_from(other &ContextServerCommand) {
	value.path = other.path.clone()
	value.args = other.args.clone()
	if incoming := other.env {
		if existing := value.env {
			mut combined := existing.clone()
			for key, item in &incoming { combined[key.clone()] = item.clone() }
			value.env = combined
		} else {
			value.env = incoming.clone()
		}
	}
	if incoming := other.timeout {
		value.timeout = incoming
	}
}

pub fn (mut value GitSettings) merge_from(other &GitSettings) {
	if incoming := other.date_format {
		value.date_format = incoming.clone()
	}
	if incoming := other.enabled {
		if existing := value.enabled {
			mut combined := existing.clone()
			combined.merge_from(&incoming)
			value.enabled = combined
		} else {
			value.enabled = incoming.clone()
		}
	}
	if incoming := other.git_gutter {
		value.git_gutter = incoming
	}
	if incoming := other.gutter_debounce {
		value.gutter_debounce = incoming
	}
	if incoming := other.inline_blame {
		if existing := value.inline_blame {
			mut combined := existing.clone()
			combined.merge_from(&incoming)
			value.inline_blame = combined
		} else {
			value.inline_blame = incoming.clone()
		}
	}
	if incoming := other.blame {
		if existing := value.blame {
			mut combined := existing.clone()
			combined.merge_from(&incoming)
			value.blame = combined
		} else {
			value.blame = incoming.clone()
		}
	}
	if incoming := other.branch_picker {
		if existing := value.branch_picker {
			mut combined := existing.clone()
			combined.merge_from(&incoming)
			value.branch_picker = combined
		} else {
			value.branch_picker = incoming.clone()
		}
	}
	if incoming := other.stash_picker {
		if existing := value.stash_picker {
			mut combined := existing.clone()
			combined.merge_from(&incoming)
			value.stash_picker = combined
		} else {
			value.stash_picker = incoming.clone()
		}
	}
	if incoming := other.commit_view {
		if existing := value.commit_view {
			mut combined := existing.clone()
			combined.merge_from(&incoming)
			value.commit_view = combined
		} else {
			value.commit_view = incoming.clone()
		}
	}
	if incoming := other.file_diff {
		if existing := value.file_diff {
			mut combined := existing.clone()
			combined.merge_from(&incoming)
			value.file_diff = combined
		} else {
			value.file_diff = incoming.clone()
		}
	}
	if incoming := other.hunk_style {
		value.hunk_style = incoming
	}
	if incoming := other.diff_base {
		value.diff_base = incoming
	}
	if incoming := other.path_style {
		value.path_style = incoming
	}
	if incoming := other.show_stage_restore_buttons {
		value.show_stage_restore_buttons = incoming
	}
	if incoming := other.worktree_directory {
		value.worktree_directory = incoming.clone()
	}
	if incoming := other.auto_fetch {
		if existing := value.auto_fetch {
			mut combined := existing.clone()
			combined.merge_from(&incoming)
			value.auto_fetch = combined
		} else {
			value.auto_fetch = incoming.clone()
		}
	}
}

pub fn (mut value AutoFetchSettingsContent) merge_from(other &AutoFetchSettingsContent) {
	if incoming := other.enabled {
		value.enabled = incoming
	}
	if incoming := other.interval_secs {
		value.interval_secs = incoming
	}
}

pub fn (mut value GitEnabledSettings) merge_from(other &GitEnabledSettings) {
	if incoming := other.disable_git {
		value.disable_git = incoming
	}
	if incoming := other.enable_status {
		value.enable_status = incoming
	}
	if incoming := other.enable_diff {
		value.enable_diff = incoming
	}
}

pub fn (mut value InlineBlameSettings) merge_from(other &InlineBlameSettings) {
	if incoming := other.date_style {
		value.date_style = incoming
	}
	if incoming := other.enabled {
		value.enabled = incoming
	}
	if incoming := other.delay_ms {
		if existing := value.delay_ms {
			mut combined := existing.clone()
			combined.merge_from(&incoming)
			value.delay_ms = combined
		} else {
			value.delay_ms = incoming.clone()
		}
	}
	if incoming := other.location {
		value.location = incoming
	}
	if incoming := other.padding {
		value.padding = incoming
	}
	if incoming := other.min_column {
		value.min_column = incoming
	}
	if incoming := other.show_commit_summary {
		value.show_commit_summary = incoming
	}
}

pub fn (mut value BlameSettings) merge_from(other &BlameSettings) {
	if incoming := other.date_style {
		value.date_style = incoming
	}
	if incoming := other.show_avatar {
		value.show_avatar = incoming
	}
}

pub fn (mut value BranchPickerSettingsContent) merge_from(other &BranchPickerSettingsContent) {
	if incoming := other.date_style {
		value.date_style = incoming
	}
	if incoming := other.show_author_name {
		value.show_author_name = incoming
	}
}

pub fn (mut value StashPickerSettings) merge_from(other &StashPickerSettings) {
	if incoming := other.date_style {
		value.date_style = incoming
	}
}

pub fn (mut value CommitViewSettingsContent) merge_from(other &CommitViewSettingsContent) {
	if incoming := other.expand_description {
		value.expand_description = incoming
	}
	if incoming := other.expand_files {
		value.expand_files = incoming
	}
}

pub fn (mut value FileDiffSettingsContent) merge_from(other &FileDiffSettingsContent) {
	if incoming := other.show_full_file {
		value.show_full_file = incoming
	}
}

pub fn (mut value DiagnosticsSettingsContent) merge_from(other &DiagnosticsSettingsContent) {
	if incoming := other.button {
		value.button = incoming
	}
	if incoming := other.include_warnings {
		value.include_warnings = incoming
	}
	if incoming := other.lsp_pull_diagnostics {
		if existing := value.lsp_pull_diagnostics {
			mut combined := existing.clone()
			combined.merge_from(&incoming)
			value.lsp_pull_diagnostics = combined
		} else {
			value.lsp_pull_diagnostics = incoming.clone()
		}
	}
	if incoming := other.inline {
		if existing := value.inline {
			mut combined := existing.clone()
			combined.merge_from(&incoming)
			value.inline = combined
		} else {
			value.inline = incoming.clone()
		}
	}
}

pub fn (mut value LspPullDiagnosticsSettingsContent) merge_from(other &LspPullDiagnosticsSettingsContent) {
	if incoming := other.enabled {
		value.enabled = incoming
	}
	if incoming := other.debounce_ms {
		if existing := value.debounce_ms {
			mut combined := existing.clone()
			combined.merge_from(&incoming)
			value.debounce_ms = combined
		} else {
			value.debounce_ms = incoming.clone()
		}
	}
}

pub fn (mut value InlineDiagnosticsSettingsContent) merge_from(other &InlineDiagnosticsSettingsContent) {
	if incoming := other.enabled {
		value.enabled = incoming
	}
	if incoming := other.update_debounce_ms {
		if existing := value.update_debounce_ms {
			mut combined := existing.clone()
			combined.merge_from(&incoming)
			value.update_debounce_ms = combined
		} else {
			value.update_debounce_ms = incoming.clone()
		}
	}
	if incoming := other.padding {
		value.padding = incoming
	}
	if incoming := other.min_column {
		value.min_column = incoming
	}
	if incoming := other.max_severity {
		value.max_severity = incoming
	}
}

pub fn (mut value NodeBinarySettings) merge_from(other &NodeBinarySettings) {
	if incoming := other.path {
		value.path = incoming.clone()
	}
	if incoming := other.npm_path {
		value.npm_path = incoming.clone()
	}
	if incoming := other.ignore_system_version {
		value.ignore_system_version = incoming
	}
}

pub fn (mut value GitHostingProviderConfig) merge_from(other &GitHostingProviderConfig) {
	value.provider.merge_from(&other.provider)
	value.base_url = other.base_url.clone()
	value.name = other.name.clone()
}
