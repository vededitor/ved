// SPDX-License-Identifier: GPL-3.0-or-later
// Generated from pinned project.rs by generate_types.py.
module projectcontent

pub enum ScanSymlinksSetting {
	expanded
	always
}

pub fn scan_symlinks_setting_variants() []ScanSymlinksSetting {
	return [ScanSymlinksSetting.always, ScanSymlinksSetting.expanded]
}

pub fn scan_symlinks_setting_variant_names() []string { return ['Always', 'Expanded'] }

pub enum SemanticTokenFontWeight {
	normal
	bold
}

pub fn semantic_token_font_weight_variants() []SemanticTokenFontWeight {
	return [SemanticTokenFontWeight.normal, SemanticTokenFontWeight.bold]
}

pub fn semantic_token_font_weight_variant_names() []string { return ['Normal', 'Bold'] }

pub enum SemanticTokenFontStyle {
	normal
	italic
}

pub fn semantic_token_font_style_variants() []SemanticTokenFontStyle {
	return [SemanticTokenFontStyle.normal, SemanticTokenFontStyle.italic]
}

pub fn semantic_token_font_style_variant_names() []string { return ['Normal', 'Italic'] }

pub enum GitGutterSetting {
	tracked_files
	hide
}

pub fn git_gutter_setting_variants() []GitGutterSetting {
	return [GitGutterSetting.tracked_files, GitGutterSetting.hide]
}

pub fn git_gutter_setting_variant_names() []string { return ['TrackedFiles', 'Hide'] }

pub enum InlineBlameLocation {
	inline
	status_bar
}

pub fn inline_blame_location_variants() []InlineBlameLocation {
	return [InlineBlameLocation.inline, InlineBlameLocation.status_bar]
}

pub fn inline_blame_location_variant_names() []string { return ['Inline', 'StatusBar'] }

pub enum GitDateStyle {
	relative
	absolute
}

pub fn git_date_style_variants() []GitDateStyle {
	return [GitDateStyle.relative, GitDateStyle.absolute]
}

pub fn git_date_style_variant_names() []string { return ['Relative', 'Absolute'] }

pub enum GitHunkStyleSetting {
	staged_hollow
	unstaged_hollow
}

pub fn git_hunk_style_setting_variants() []GitHunkStyleSetting {
	return [GitHunkStyleSetting.staged_hollow, GitHunkStyleSetting.unstaged_hollow]
}

pub fn git_hunk_style_setting_variant_names() []string { return ['StagedHollow', 'UnstagedHollow'] }

pub enum GitDiffBaseSetting {
	head
	default_branch
}

pub fn git_diff_base_setting_variants() []GitDiffBaseSetting {
	return [GitDiffBaseSetting.head, GitDiffBaseSetting.default_branch]
}

pub fn git_diff_base_setting_variant_names() []string { return ['Head', 'DefaultBranch'] }

pub enum GitPathStyle {
	file_name_first
	file_path_first
}

pub fn git_path_style_variants() []GitPathStyle {
	return [GitPathStyle.file_name_first, GitPathStyle.file_path_first]
}

pub fn git_path_style_variant_names() []string { return ['FileNameFirst', 'FilePathFirst'] }

pub enum DirenvSettings {
	direct
	shell_hook
	disabled
}

pub fn direnv_settings_variants() []DirenvSettings {
	return [DirenvSettings.shell_hook, DirenvSettings.direct, DirenvSettings.disabled]
}

pub fn direnv_settings_variant_names() []string { return ['ShellHook', 'Direct', 'Disabled'] }

pub enum DiagnosticSeverityContent {
	off
	error
	warning
	info
	hint
	all
}

pub fn diagnostic_severity_content_variants() []DiagnosticSeverityContent {
	return [DiagnosticSeverityContent.off, DiagnosticSeverityContent.error,
		DiagnosticSeverityContent.warning, DiagnosticSeverityContent.info,
		DiagnosticSeverityContent.hint, DiagnosticSeverityContent.all]
}

pub fn diagnostic_severity_content_variant_names() []string {
	return ['Off', 'Error', 'Warning', 'Info', 'Hint', 'All']
}

pub enum GitHostingProviderKind {
	github
	gitlab
	bitbucket
	gitea
	forgejo
	gerrit
	source_hut
	tangled
	gitiles
}

pub fn git_hosting_provider_kind_variants() []GitHostingProviderKind {
	return [GitHostingProviderKind.github, GitHostingProviderKind.gitlab,
		GitHostingProviderKind.bitbucket, GitHostingProviderKind.gitea, GitHostingProviderKind.forgejo,
		GitHostingProviderKind.gerrit, GitHostingProviderKind.source_hut,
		GitHostingProviderKind.tangled, GitHostingProviderKind.gitiles]
}

pub fn git_hosting_provider_kind_variant_names() []string {
	return ['Github', 'Gitlab', 'Bitbucket', 'Gitea', 'Forgejo', 'Gerrit', 'SourceHut', 'Tangled',
		'Gitiles']
}

pub struct ProjectSettingsContent implements IClone {
pub mut:
	all_languages          AllLanguageSettingsContent
	worktree               WorktreeSettingsContent
	lsp                    LspSettingsMap
	terminal               ?ProjectTerminalSettingsContent
	dap                    map[string]DapSettingsContent
	context_servers        map[string]ContextServerSettingsContent
	context_server_timeout ?u64
	load_direnv            ?DirenvSettings
	git_hosting_providers  ?ExtendingVec[GitHostingProviderConfig]
	disable_ai             ?SaturatingBool
}

pub struct WorktreeSettingsContent implements IClone {
pub mut:
	prevent_sharing_in_public_channels bool
	file_scan_exclusions               ?SplicingVec
	file_scan_inclusions               ?SplicingVec
	scan_symlinks                      ?ScanSymlinksSetting
	file_scan_depth                    ?u32
	private_files                      ?ExtendingVec[string]
	hidden_files                       ?SplicingVec
	read_only_files                    ?SplicingVec
}

pub struct LspSettings implements IClone {
pub mut:
	binary                 ?BinarySettings
	initialization_options ?JsonValue
	settings               ?JsonValue
	enable_lsp_tasks       bool = true
	fetch                  ?FetchSettings
}

pub struct BinarySettings implements IClone {
pub mut:
	path                  ?string
	arguments             ?[]string
	env                   ?map[string]string
	ignore_system_version ?bool
}

pub struct FetchSettings implements IClone {
pub mut:
	pre_release ?bool
}

pub struct GlobalLspSettingsContent implements IClone {
pub mut:
	button                 ?bool
	request_timeout        ?u64
	max_buffer_line_length ?u32
	notifications          ?LspNotificationSettingsContent
	semantic_token_rules   ?SemanticTokenRules
}

pub struct LspNotificationSettingsContent implements IClone {
pub mut:
	dismiss_timeout_ms ?u64
}

pub struct SemanticTokenRules implements IClone {
pub mut:
	rules []SemanticTokenRule
}

pub struct SemanticTokenRule implements IClone {
pub mut:
	token_type       ?string
	token_modifiers  []string
	style            []string
	foreground_color ?Rgba
	background_color ?Rgba
	underline        ?SemanticTokenColorOverride
	strikethrough    ?SemanticTokenColorOverride
	font_weight      ?SemanticTokenFontWeight
	font_style       ?SemanticTokenFontStyle
}

pub struct DapSettingsContent implements IClone {
pub mut:
	binary ?string
	args   ?[]string
	env    ?map[string]string
}

pub struct SessionSettingsContent implements IClone {
pub mut:
	restore_unsaved_buffers ?bool
	trust_all_worktrees     ?bool
}

pub struct OAuthClientSettings implements IClone {
pub mut:
	client_id     string
	client_secret ?string
}

pub struct ContextServerCommand implements IClone {
pub mut:
	path    string
	args    []string
	env     ?map[string]string
	timeout ?u64
}

pub struct GitSettings implements IClone {
pub mut:
	date_format                ?string
	enabled                    ?GitEnabledSettings
	git_gutter                 ?GitGutterSetting
	gutter_debounce            ?u64
	inline_blame               ?InlineBlameSettings
	blame                      ?BlameSettings
	branch_picker              ?BranchPickerSettingsContent
	stash_picker               ?StashPickerSettings
	commit_view                ?CommitViewSettingsContent
	file_diff                  ?FileDiffSettingsContent
	hunk_style                 ?GitHunkStyleSetting
	diff_base                  ?GitDiffBaseSetting
	path_style                 ?GitPathStyle
	show_stage_restore_buttons ?bool
	worktree_directory         ?string
	auto_fetch                 ?AutoFetchSettingsContent
}

pub struct AutoFetchSettingsContent implements IClone {
pub mut:
	enabled       ?bool
	interval_secs ?u64
}

pub struct GitEnabledSettings implements IClone {
pub mut:
	disable_git   ?bool
	enable_status ?bool
	enable_diff   ?bool
}

pub struct InlineBlameSettings implements IClone {
pub mut:
	date_style          ?GitDateStyle
	enabled             ?bool
	delay_ms            ?DelayMs
	location            ?InlineBlameLocation
	padding             ?u32
	min_column          ?u32
	show_commit_summary ?bool
}

pub struct BlameSettings implements IClone {
pub mut:
	date_style  ?GitDateStyle
	show_avatar ?bool
}

pub struct BranchPickerSettingsContent implements IClone {
pub mut:
	date_style       ?GitDateStyle
	show_author_name ?bool
}

pub struct StashPickerSettings implements IClone {
pub mut:
	date_style ?GitDateStyle
}

pub struct CommitViewSettingsContent implements IClone {
pub mut:
	expand_description ?bool
	expand_files       ?bool
}

pub struct FileDiffSettingsContent implements IClone {
pub mut:
	show_full_file ?bool
}

pub struct DiagnosticsSettingsContent implements IClone {
pub mut:
	button               ?bool
	include_warnings     ?bool
	lsp_pull_diagnostics ?LspPullDiagnosticsSettingsContent
	inline               ?InlineDiagnosticsSettingsContent
}

pub struct LspPullDiagnosticsSettingsContent implements IClone {
pub mut:
	enabled     ?bool
	debounce_ms ?DelayMs
}

pub struct InlineDiagnosticsSettingsContent implements IClone {
pub mut:
	enabled            ?bool
	update_debounce_ms ?DelayMs
	padding            ?u32
	min_column         ?u32
	max_severity       ?DiagnosticSeverityContent
}

pub struct NodeBinarySettings implements IClone {
pub mut:
	path                  ?string
	npm_path              ?string
	ignore_system_version ?bool
}

pub struct GitHostingProviderConfig implements IClone {
pub mut:
	provider GitHostingProviderKind
	base_url string
	name     string
}
