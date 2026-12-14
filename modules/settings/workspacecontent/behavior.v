// SPDX-License-Identifier: GPL-3.0-or-later
module workspacecontent

pub fn (value CloseWindowWhenNoItems) should_close() bool {
	$if macos {
		return value.should_close_on_platform(true)
	}
	return value.should_close_on_platform(false)
}

pub fn (value CloseWindowWhenNoItems) should_close_on_platform(is_macos bool) bool {
	return match value {
		.platform_default { is_macos }
		.close_window { true }
		.keep_window_open { false }
	}
}

pub fn (value EncodingDisplayOptions) should_show(is_utf8 bool, has_bom bool) bool {
	return match value {
		.disabled { false }
		.enabled { true }
		.non_utf8 { !(is_utf8 && !has_bom) }
	}
}

pub fn (value AutosaveSetting) should_save_on_close() bool { return value.kind != .off }

pub fn (value OnLastWindowClosed) is_quit_app() bool { return value == .quit_app }

pub fn (value FolderIndicator) shows_chevron() bool { return value in [.chevron, .both] }

pub fn (value FolderIndicator) shows_icon() bool { return value in [.icon, .both] }

// Typed siblings of util.paths enums; each variant maps one-for-one.
pub enum SortMode {
	directories_first
	mixed
	files_first
}

pub enum SortOrder {
	default_
	upper
	lower
	unicode
	extension
}

pub fn (value ProjectPanelSortMode) to_sort_mode() SortMode {
	return match value {
		.directories_first { .directories_first }
		.mixed { .mixed }
		.files_first { .files_first }
	}
}

pub fn (value ProjectPanelSortOrder) to_sort_order() SortOrder {
	return match value {
		.default_ { .default_ }
		.upper { .upper }
		.lower { .lower }
		.unicode { .unicode }
		.extension { .extension }
	}
}

pub fn (value SemanticTokens) enabled() bool { return value != .off }

pub fn (value SemanticTokens) use_tree_sitter() bool { return value != .full }

pub fn (value DocumentFoldingRanges) enabled() bool { return value != .off }

pub fn (value DocumentSymbols) lsp_enabled() bool { return value == .on }

pub enum AutosaveKind {
	off
	after_delay
	on_focus_change
	on_window_change
}

pub struct AutosaveSetting {
pub:
	kind         AutosaveKind
	milliseconds DelayMs
}

pub enum TooltipDelayKind {
	default_
	custom
	disabled
}

pub struct ProjectPanelTitleTooltipDelay {
pub:
	kind         TooltipDelayKind
	milliseconds DelayMs
}

pub fn autosave_kind_from_repr(value u64) ?AutosaveKind {
	return match value {
		0 { .off }
		1 { .after_delay }
		2 { .on_focus_change }
		3 { .on_window_change }
		else { none }
	}
}

pub fn tooltip_delay_kind_from_repr(value u64) ?TooltipDelayKind {
	return match value {
		0 { .default_ }
		1 { .custom }
		2 { .disabled }
		else { none }
	}
}

pub fn autosave_kind_variants() []AutosaveKind {
	return [.off, .after_delay, .on_focus_change, .on_window_change]
}

pub fn autosave_kind_variant_names() []string {
	return ['Off', 'AfterDelay', 'OnFocusChange', 'OnWindowChange']
}

pub fn tooltip_delay_kind_variants() []TooltipDelayKind { return [.default_, .custom, .disabled] }

pub fn tooltip_delay_kind_variant_names() []string { return ['Default', 'Custom', 'Disabled'] }

pub fn (mut value AutosaveSetting) merge_from(other &AutosaveSetting) { value = *other }

pub fn (mut value ProjectPanelTitleTooltipDelay) merge_from(other &ProjectPanelTitleTooltipDelay) {
	value = *other
}

// strum::EnumMessage has no explicit message attributes on these variants.
// Its documentation and serialization-name accessors still expose the source
// variant documentation and Rust variant names.
pub fn (value SemanticTokens) get_message() ?string { return none }

pub fn (value SemanticTokens) get_detailed_message() ?string { return none }

pub fn (value SemanticTokens) get_documentation() ?string {
	return match value {
		.off { 'Do not request semantic tokens from language servers.' }
		.combined { 'Use LSP semantic tokens together with tree-sitter highlighting.' }
		.full { 'Use LSP semantic tokens exclusively, replacing tree-sitter highlighting.' }
	}
}

pub fn (value SemanticTokens) get_serializations() []string {
	return match value {
		.off { ['Off'] }
		.combined { ['Combined'] }
		.full { ['Full'] }
	}
}
