// SPDX-License-Identifier: GPL-3.0-or-later
module contextservermodal

import sync.arc

@[noinit]
pub struct Resource implements Drop {
pub:
	id u64
	release fn (u64) @[required]
}
@[markused]
pub fn (mut value Resource) drop() { value.release(value.id) }
pub fn resource(id u64, release fn (u64)) arc.Arc[Resource] { return arc.new(Resource{ id: id, release: release }) }

pub struct ContextServerCommand implements IClone {
pub:
	path string
	args []string
	env map[string]string
}
pub struct OAuthClientSettings implements IClone {
pub:
	client_id string
	client_secret ?string
}
pub struct Installation implements IClone {
pub:
	settings_schema string
	installation_instructions string
	default_settings string
}
pub struct InstallationResolution {
pub:
	available bool
	installation Installation
}
pub enum TargetKind { existing existing_http extension }
pub struct ConfigurationTarget implements Owned {
pub:
	kind TargetKind
	id string
	command ContextServerCommand
	url string
	headers map[string]string
	oauth ?OAuthClientSettings
	repository_url ?string
	installation ?Installation
}
pub enum SettingsKind { stdio http extension }
pub struct ContextServerSettings implements IClone {
pub:
	kind SettingsKind
	enabled bool = true
	remote bool
	command ContextServerCommand
	url string
	headers map[string]string
	oauth ?OAuthClientSettings
	timeout ?u64
	extension_json string
}
pub struct ServerOutput implements Owned {
pub:
	id string
	settings ContextServerSettings
}
pub enum ExistingServerType { local remote }
pub struct ConfigurationSource implements Owned, Drop {
pub:
	kind TargetKind
	id string
	server_type ExistingServerType
	repository_url ?string
	installation_instructions ?string
pub mut:
	editor []arc.Arc[Resource]
	settings_validator []arc.Arc[Resource]
}
@[markused]
pub fn (mut source ConfigurationSource) drop() {
	for source.editor.len > 0 { mut owner := source.editor.pop(); owner.drop() }
	for source.settings_validator.len > 0 { mut owner := source.settings_validator.pop(); owner.drop() }
	drop_owned(source.repository_url)
	drop_owned(source.installation_instructions)
	unsafe { source.id.free(); source.editor.free(); source.settings_validator.free() }
}
pub enum ServerStatusKind { starting running stopped auth_required client_secret_required authenticating error }
pub struct ServerStatus implements IClone {
pub:
	kind ServerStatusKind
	error_message ?string
}
pub struct StatusEvent implements IClone {
pub:
	server_id string
	status ServerStatus
}
pub enum StateKind { idle waiting auth_required client_secret_required authenticating error }
pub struct State implements IClone {
pub:
	kind StateKind
	server_id string
	error_message ?string
}
pub struct EditorOptions implements IClone {
pub:
	auto_height bool
	minimum_lines int
	maximum_lines int
	show_gutter bool
	soft_wrap bool
	single_line bool
	masked bool
	placeholder string
	language string
}
pub struct Element implements IClone {
pub:
	kind string
	id string
	text string
	style string
	action string
	argument string
	resource_id u64
	disabled bool
	children []Element
}
pub struct Theme implements IClone {
pub:
	buffer_font_family string
	buffer_font_fallbacks []string
	buffer_font_size f32
	buffer_font_weight int
	buffer_line_height f32
	ui_font_family string
	ui_font_fallbacks []string
	ui_font_features []string
	xsmall_rems f32
	text_color string
	text_muted string
	text_accent string
	editor_foreground string
	editor_background string
	selection_background string
	border_variant string
	syntax string
	local_player string
}
pub struct MarkdownStyle implements IClone {
pub:
	font_family string
	font_fallbacks []string
	font_features []string
	font_size f32
	color string
	selection_background string
	link_background string
	link_background_opacity f32
	link_underline_color string
	link_underline_opacity f32
	link_underline_thickness f32
}

// Typed adapters for missing GPUI, context-server store, extension discovery,
// persistence and native asynchronous services. Owning tokens cancel their
// registration on final release; Weak resource handles preserve window lifetime.
pub interface Host {
mut:
	new_editor(text string, options EditorOptions) arc.Arc[Resource]
	editor_text(editor &Resource) string
	editor_focus(editor &Resource) u64
	new_focus() u64
	focus(id u64)
	compile_schema(schema &string) !arc.Arc[Resource]
	validate_schema(validator &Resource, json &string) !
	jsonc_language(registry &Resource) !string
	configuration(id &string) ?ContextServerSettings
	has_descriptor(id &string) bool
	repository_for_server(id &string) ?string
	resolve_extension(id &string, workspace &Resource) !InstallationResolution
	store_for_workspace(workspace &Resource) arc.Arc[Resource]
	new_modal_identity() arc.Arc[Resource]
	toggle_modal(modal ConfigureContextServerModal)
	status_for_server(store &Resource, id &string) ?ServerStatus
	server_exists(store &Resource, id &string) bool
	stop_server(store &Resource, id &string) !
	start_server(store &Resource, id &string)
	authenticate_server(store &Resource, id &string) !
	submit_secret(store &Resource, id &string, secret string) !
	write_configuration(workspace &Resource, original_id ?string, output ServerOutput)
	subscribe_wait(store &Resource, sender WaitSender) arc.Arc[Resource]
	start_timer(seconds u64) arc.Arc[Resource]
	timer_fired(timer &Resource) bool
	register_wait_wake(timer &Resource, subscription &Resource)
	schedule_confirmation(task ConfirmationTask)
	deliver_wait_outcome(modal &Resource, server_id string, outcome WaitOutcome)
	subscribe_auth(store &Resource, modal arc.Weak[Resource], server_id string) arc.Arc[Resource]
	notify(modal_id u64)
	dismiss(modal_id u64)
	toast(workspace &Resource, text string, icon &string, action &string)
	log_error(message string)
	open_url(url &string)
}
