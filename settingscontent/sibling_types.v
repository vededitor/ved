module settingscontent

pub enum ExternalKind {
	project_settings_content
	agent_settings_content
	all_agent_servers_settings
	all_language_model_settings_content
	cursor_shape
	diagnostics_settings_content
	editor_settings_content
	extension_settings_content
	folder_indicator
	git_date_style
	git_settings
	global_lsp_settings_content
	item_settings_content
	node_binary_settings
	preview_tabs_settings_content
	project_panel_settings_content
	scrollbar_settings_content
	session_settings_content
	show_scrollbar
	status_bar_settings_content
	tab_bar_settings_content
	terminal_settings_content
	title_bar_settings_content
	workspace_settings_content
}

pub struct AgentSettingsContent implements IClone {
pub mut:
	value ExternalValue = external_default(.agent_settings_content)
}

fn decode_agent_settings_content(source &string, host &SiblingCodecs, mut context DecodeContext) !AgentSettingsContent {
	decoded := host.decode(.agent_settings_content, source, context.recover)!
	context.issues << decoded.issues.clone()
	return AgentSettingsContent{ value: decoded.value.clone() }
}

pub fn (value &AgentSettingsContent) to_json(host &SiblingCodecs) string {
	return host.encode(&value.value)
}

pub fn (mut value AgentSettingsContent) merge_from(other &AgentSettingsContent, host &SiblingCodecs) {
	value.value = host.merge(&value.value, &other.value)
}

pub struct AllAgentServersSettings implements IClone {
pub mut:
	value ExternalValue = external_default(.all_agent_servers_settings)
}

fn decode_all_agent_servers_settings(source &string, host &SiblingCodecs, mut context DecodeContext) !AllAgentServersSettings {
	decoded := host.decode(.all_agent_servers_settings, source, context.recover)!
	context.issues << decoded.issues.clone()
	return AllAgentServersSettings{ value: decoded.value.clone() }
}

pub fn (value &AllAgentServersSettings) to_json(host &SiblingCodecs) string {
	return host.encode(&value.value)
}

pub fn (mut value AllAgentServersSettings) merge_from(other &AllAgentServersSettings, host &SiblingCodecs) {
	value.value = host.merge(&value.value, &other.value)
}

pub struct AllLanguageModelSettingsContent implements IClone {
pub mut:
	value ExternalValue = external_default(.all_language_model_settings_content)
}

fn decode_all_language_model_settings_content(source &string, host &SiblingCodecs, mut context DecodeContext) !AllLanguageModelSettingsContent {
	decoded := host.decode(.all_language_model_settings_content, source, context.recover)!
	context.issues << decoded.issues.clone()
	return AllLanguageModelSettingsContent{ value: decoded.value.clone() }
}

pub fn (value &AllLanguageModelSettingsContent) to_json(host &SiblingCodecs) string {
	return host.encode(&value.value)
}

pub fn (mut value AllLanguageModelSettingsContent) merge_from(other &AllLanguageModelSettingsContent, host &SiblingCodecs) {
	value.value = host.merge(&value.value, &other.value)
}

pub struct CursorShape implements IClone {
pub mut:
	value ExternalValue = external_default(.cursor_shape)
}

fn decode_cursor_shape(source &string, host &SiblingCodecs, mut context DecodeContext) !CursorShape {
	decoded := host.decode(.cursor_shape, source, context.recover)!
	context.issues << decoded.issues.clone()
	return CursorShape{ value: decoded.value.clone() }
}

pub fn (value &CursorShape) to_json(host &SiblingCodecs) string { return host.encode(&value.value) }

pub fn (mut value CursorShape) merge_from(other &CursorShape, host &SiblingCodecs) {
	value.value = host.merge(&value.value, &other.value)
}

pub struct DiagnosticsSettingsContent implements IClone {
pub mut:
	value ExternalValue = external_default(.diagnostics_settings_content)
}

fn decode_diagnostics_settings_content(source &string, host &SiblingCodecs, mut context DecodeContext) !DiagnosticsSettingsContent {
	decoded := host.decode(.diagnostics_settings_content, source, context.recover)!
	context.issues << decoded.issues.clone()
	return DiagnosticsSettingsContent{ value: decoded.value.clone() }
}

pub fn (value &DiagnosticsSettingsContent) to_json(host &SiblingCodecs) string {
	return host.encode(&value.value)
}

pub fn (mut value DiagnosticsSettingsContent) merge_from(other &DiagnosticsSettingsContent, host &SiblingCodecs) {
	value.value = host.merge(&value.value, &other.value)
}

pub struct EditorSettingsContent implements IClone {
pub mut:
	value ExternalValue = external_default(.editor_settings_content)
}

fn decode_editor_settings_content(source &string, host &SiblingCodecs, mut context DecodeContext) !EditorSettingsContent {
	decoded := host.decode(.editor_settings_content, source, context.recover)!
	context.issues << decoded.issues.clone()
	return EditorSettingsContent{ value: decoded.value.clone() }
}

pub fn (value &EditorSettingsContent) to_json(host &SiblingCodecs) string {
	return host.encode(&value.value)
}

pub fn (mut value EditorSettingsContent) merge_from(other &EditorSettingsContent, host &SiblingCodecs) {
	value.value = host.merge(&value.value, &other.value)
}

pub struct ExtensionSettingsContent implements IClone {
pub mut:
	value ExternalValue = external_default(.extension_settings_content)
}

fn decode_extension_settings_content(source &string, host &SiblingCodecs, mut context DecodeContext) !ExtensionSettingsContent {
	decoded := host.decode(.extension_settings_content, source, context.recover)!
	context.issues << decoded.issues.clone()
	return ExtensionSettingsContent{ value: decoded.value.clone() }
}

pub fn (value &ExtensionSettingsContent) to_json(host &SiblingCodecs) string {
	return host.encode(&value.value)
}

pub fn (mut value ExtensionSettingsContent) merge_from(other &ExtensionSettingsContent, host &SiblingCodecs) {
	value.value = host.merge(&value.value, &other.value)
}

pub struct FolderIndicator implements IClone {
pub mut:
	value ExternalValue = external_default(.folder_indicator)
}

fn decode_folder_indicator(source &string, host &SiblingCodecs, mut context DecodeContext) !FolderIndicator {
	decoded := host.decode(.folder_indicator, source, context.recover)!
	context.issues << decoded.issues.clone()
	return FolderIndicator{ value: decoded.value.clone() }
}

pub fn (value &FolderIndicator) to_json(host &SiblingCodecs) string {
	return host.encode(&value.value)
}

pub fn (mut value FolderIndicator) merge_from(other &FolderIndicator, host &SiblingCodecs) {
	value.value = host.merge(&value.value, &other.value)
}

pub struct GitDateStyle implements IClone {
pub mut:
	value ExternalValue = external_default(.git_date_style)
}

fn decode_git_date_style(source &string, host &SiblingCodecs, mut context DecodeContext) !GitDateStyle {
	decoded := host.decode(.git_date_style, source, context.recover)!
	context.issues << decoded.issues.clone()
	return GitDateStyle{ value: decoded.value.clone() }
}

pub fn (value &GitDateStyle) to_json(host &SiblingCodecs) string {
	return host.encode(&value.value)
}

pub fn (mut value GitDateStyle) merge_from(other &GitDateStyle, host &SiblingCodecs) {
	value.value = host.merge(&value.value, &other.value)
}

pub struct GitSettings implements IClone {
pub mut:
	value ExternalValue = external_default(.git_settings)
}

fn decode_git_settings(source &string, host &SiblingCodecs, mut context DecodeContext) !GitSettings {
	decoded := host.decode(.git_settings, source, context.recover)!
	context.issues << decoded.issues.clone()
	return GitSettings{ value: decoded.value.clone() }
}

pub fn (value &GitSettings) to_json(host &SiblingCodecs) string { return host.encode(&value.value) }

pub fn (mut value GitSettings) merge_from(other &GitSettings, host &SiblingCodecs) {
	value.value = host.merge(&value.value, &other.value)
}

pub struct GlobalLspSettingsContent implements IClone {
pub mut:
	value ExternalValue = external_default(.global_lsp_settings_content)
}

fn decode_global_lsp_settings_content(source &string, host &SiblingCodecs, mut context DecodeContext) !GlobalLspSettingsContent {
	decoded := host.decode(.global_lsp_settings_content, source, context.recover)!
	context.issues << decoded.issues.clone()
	return GlobalLspSettingsContent{ value: decoded.value.clone() }
}

pub fn (value &GlobalLspSettingsContent) to_json(host &SiblingCodecs) string {
	return host.encode(&value.value)
}

pub fn (mut value GlobalLspSettingsContent) merge_from(other &GlobalLspSettingsContent, host &SiblingCodecs) {
	value.value = host.merge(&value.value, &other.value)
}

pub struct ItemSettingsContent implements IClone {
pub mut:
	value ExternalValue = external_default(.item_settings_content)
}

fn decode_item_settings_content(source &string, host &SiblingCodecs, mut context DecodeContext) !ItemSettingsContent {
	decoded := host.decode(.item_settings_content, source, context.recover)!
	context.issues << decoded.issues.clone()
	return ItemSettingsContent{ value: decoded.value.clone() }
}

pub fn (value &ItemSettingsContent) to_json(host &SiblingCodecs) string {
	return host.encode(&value.value)
}

pub fn (mut value ItemSettingsContent) merge_from(other &ItemSettingsContent, host &SiblingCodecs) {
	value.value = host.merge(&value.value, &other.value)
}

pub struct NodeBinarySettings implements IClone {
pub mut:
	value ExternalValue = external_default(.node_binary_settings)
}

fn decode_node_binary_settings(source &string, host &SiblingCodecs, mut context DecodeContext) !NodeBinarySettings {
	decoded := host.decode(.node_binary_settings, source, context.recover)!
	context.issues << decoded.issues.clone()
	return NodeBinarySettings{ value: decoded.value.clone() }
}

pub fn (value &NodeBinarySettings) to_json(host &SiblingCodecs) string {
	return host.encode(&value.value)
}

pub fn (mut value NodeBinarySettings) merge_from(other &NodeBinarySettings, host &SiblingCodecs) {
	value.value = host.merge(&value.value, &other.value)
}

pub struct PreviewTabsSettingsContent implements IClone {
pub mut:
	value ExternalValue = external_default(.preview_tabs_settings_content)
}

fn decode_preview_tabs_settings_content(source &string, host &SiblingCodecs, mut context DecodeContext) !PreviewTabsSettingsContent {
	decoded := host.decode(.preview_tabs_settings_content, source, context.recover)!
	context.issues << decoded.issues.clone()
	return PreviewTabsSettingsContent{ value: decoded.value.clone() }
}

pub fn (value &PreviewTabsSettingsContent) to_json(host &SiblingCodecs) string {
	return host.encode(&value.value)
}

pub fn (mut value PreviewTabsSettingsContent) merge_from(other &PreviewTabsSettingsContent, host &SiblingCodecs) {
	value.value = host.merge(&value.value, &other.value)
}

pub struct ProjectPanelSettingsContent implements IClone {
pub mut:
	value ExternalValue = external_default(.project_panel_settings_content)
}

fn decode_project_panel_settings_content(source &string, host &SiblingCodecs, mut context DecodeContext) !ProjectPanelSettingsContent {
	decoded := host.decode(.project_panel_settings_content, source, context.recover)!
	context.issues << decoded.issues.clone()
	return ProjectPanelSettingsContent{ value: decoded.value.clone() }
}

pub fn (value &ProjectPanelSettingsContent) to_json(host &SiblingCodecs) string {
	return host.encode(&value.value)
}

pub fn (mut value ProjectPanelSettingsContent) merge_from(other &ProjectPanelSettingsContent, host &SiblingCodecs) {
	value.value = host.merge(&value.value, &other.value)
}

pub struct ScrollbarSettingsContent implements IClone {
pub mut:
	value ExternalValue = external_default(.scrollbar_settings_content)
}

fn decode_scrollbar_settings_content(source &string, host &SiblingCodecs, mut context DecodeContext) !ScrollbarSettingsContent {
	decoded := host.decode(.scrollbar_settings_content, source, context.recover)!
	context.issues << decoded.issues.clone()
	return ScrollbarSettingsContent{ value: decoded.value.clone() }
}

pub fn (value &ScrollbarSettingsContent) to_json(host &SiblingCodecs) string {
	return host.encode(&value.value)
}

pub fn (mut value ScrollbarSettingsContent) merge_from(other &ScrollbarSettingsContent, host &SiblingCodecs) {
	value.value = host.merge(&value.value, &other.value)
}

pub struct SessionSettingsContent implements IClone {
pub mut:
	value ExternalValue = external_default(.session_settings_content)
}

fn decode_session_settings_content(source &string, host &SiblingCodecs, mut context DecodeContext) !SessionSettingsContent {
	decoded := host.decode(.session_settings_content, source, context.recover)!
	context.issues << decoded.issues.clone()
	return SessionSettingsContent{ value: decoded.value.clone() }
}

pub fn (value &SessionSettingsContent) to_json(host &SiblingCodecs) string {
	return host.encode(&value.value)
}

pub fn (mut value SessionSettingsContent) merge_from(other &SessionSettingsContent, host &SiblingCodecs) {
	value.value = host.merge(&value.value, &other.value)
}

pub struct ShowScrollbar implements IClone {
pub mut:
	value ExternalValue = external_default(.show_scrollbar)
}

fn decode_show_scrollbar(source &string, host &SiblingCodecs, mut context DecodeContext) !ShowScrollbar {
	decoded := host.decode(.show_scrollbar, source, context.recover)!
	context.issues << decoded.issues.clone()
	return ShowScrollbar{ value: decoded.value.clone() }
}

pub fn (value &ShowScrollbar) to_json(host &SiblingCodecs) string {
	return host.encode(&value.value)
}

pub fn (mut value ShowScrollbar) merge_from(other &ShowScrollbar, host &SiblingCodecs) {
	value.value = host.merge(&value.value, &other.value)
}

pub struct StatusBarSettingsContent implements IClone {
pub mut:
	value ExternalValue = external_default(.status_bar_settings_content)
}

fn decode_status_bar_settings_content(source &string, host &SiblingCodecs, mut context DecodeContext) !StatusBarSettingsContent {
	decoded := host.decode(.status_bar_settings_content, source, context.recover)!
	context.issues << decoded.issues.clone()
	return StatusBarSettingsContent{ value: decoded.value.clone() }
}

pub fn (value &StatusBarSettingsContent) to_json(host &SiblingCodecs) string {
	return host.encode(&value.value)
}

pub fn (mut value StatusBarSettingsContent) merge_from(other &StatusBarSettingsContent, host &SiblingCodecs) {
	value.value = host.merge(&value.value, &other.value)
}

pub struct TabBarSettingsContent implements IClone {
pub mut:
	value ExternalValue = external_default(.tab_bar_settings_content)
}

fn decode_tab_bar_settings_content(source &string, host &SiblingCodecs, mut context DecodeContext) !TabBarSettingsContent {
	decoded := host.decode(.tab_bar_settings_content, source, context.recover)!
	context.issues << decoded.issues.clone()
	return TabBarSettingsContent{ value: decoded.value.clone() }
}

pub fn (value &TabBarSettingsContent) to_json(host &SiblingCodecs) string {
	return host.encode(&value.value)
}

pub fn (mut value TabBarSettingsContent) merge_from(other &TabBarSettingsContent, host &SiblingCodecs) {
	value.value = host.merge(&value.value, &other.value)
}

pub struct TerminalSettingsContent implements IClone {
pub mut:
	value ExternalValue = external_default(.terminal_settings_content)
}

fn decode_terminal_settings_content(source &string, host &SiblingCodecs, mut context DecodeContext) !TerminalSettingsContent {
	decoded := host.decode(.terminal_settings_content, source, context.recover)!
	context.issues << decoded.issues.clone()
	return TerminalSettingsContent{ value: decoded.value.clone() }
}

pub fn (value &TerminalSettingsContent) to_json(host &SiblingCodecs) string {
	return host.encode(&value.value)
}

pub fn (mut value TerminalSettingsContent) merge_from(other &TerminalSettingsContent, host &SiblingCodecs) {
	value.value = host.merge(&value.value, &other.value)
}

pub struct TitleBarSettingsContent implements IClone {
pub mut:
	value ExternalValue = external_default(.title_bar_settings_content)
}

fn decode_title_bar_settings_content(source &string, host &SiblingCodecs, mut context DecodeContext) !TitleBarSettingsContent {
	decoded := host.decode(.title_bar_settings_content, source, context.recover)!
	context.issues << decoded.issues.clone()
	return TitleBarSettingsContent{ value: decoded.value.clone() }
}

pub fn (value &TitleBarSettingsContent) to_json(host &SiblingCodecs) string {
	return host.encode(&value.value)
}

pub fn (mut value TitleBarSettingsContent) merge_from(other &TitleBarSettingsContent, host &SiblingCodecs) {
	value.value = host.merge(&value.value, &other.value)
}

pub struct WorkspaceSettingsContent implements IClone {
pub mut:
	value ExternalValue = external_default(.workspace_settings_content)
}

fn decode_workspace_settings_content(source &string, host &SiblingCodecs, mut context DecodeContext) !WorkspaceSettingsContent {
	decoded := host.decode(.workspace_settings_content, source, context.recover)!
	context.issues << decoded.issues.clone()
	return WorkspaceSettingsContent{ value: decoded.value.clone() }
}

pub fn (value &WorkspaceSettingsContent) to_json(host &SiblingCodecs) string {
	return host.encode(&value.value)
}

pub fn (mut value WorkspaceSettingsContent) merge_from(other &WorkspaceSettingsContent, host &SiblingCodecs) {
	value.value = host.merge(&value.value, &other.value)
}
