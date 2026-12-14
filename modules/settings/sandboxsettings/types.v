// SPDX-License-Identifier: GPL-3.0-or-later
// Port of crates/settings_ui/src/pages/sandbox_settings.rs at 1ee5d079.
module sandboxsettings

import modules.foundation.utilpaths

$if !ownership ? {
	$compile_error('sandboxsettings requires V -ownership')
}

pub const domains_description = 'Each entry is an exact domain (github.com) or a leading-*. subdomain wildcard (*.npmjs.org). IP addresses and local domains are not allowed.'
pub const write_paths_description = 'Each entry must be an absolute path and grants write access to the whole subtree, except protected Git metadata.'

// This projection is supplied by the native SettingsStore. Presence bits retain
// the distinction between omitted settings and explicitly empty lists.
pub struct UserSettings implements IClone {
pub mut:
	has_user_content bool
	has_agent bool
	has_sandbox_permissions bool
	sandbox PermissionsContent
}

pub struct PermissionsContent implements IClone {
pub mut:
	allow_unsandboxed ?bool
	allow_all_hosts ?bool
	allow_fs_write_all ?bool
	warn_confusable_unicode ?bool
	has_network_hosts bool
	network_hosts []string
	has_write_paths bool
	write_paths []GrantedWritePathContent
}

pub struct GrantedWritePathContent implements IClone {
pub:
	requested utilpaths.Path
	resolved ?utilpaths.Path
}

// Compiled global values, not project overrides. The SettingsStore adapter
// supplies this snapshot after applying its defaults and compilation rules.
pub struct CompiledPermissions implements Copy {
pub:
	allow_unsandboxed bool
	allow_all_hosts bool
	allow_fs_write_all bool
	warn_confusable_unicode bool
}

pub struct SettingsWindow {
pub mut:
	sandbox_host_validation_error ?string
}

pub struct Context {
pub mut:
	user UserSettings
	global_permissions CompiledPermissions
	settings_window SettingsWindow
	window_alive bool = true
	window_generation u64 = 1
	notifications int
	logged_errors []string
	pending []PermissionsUpdate
	adapters Adapters
}

// Captured entity handles do not own or borrow a Context. A native event adapter
// must dispatch with the matching generation, preserving WeakEntity upgrade.
pub struct WeakWindow implements Copy {
pub:
	generation u64
}

pub enum HostPatternProblem {
	none
	empty
	ip_literal
	invalid_wildcard
	invalid
}

pub struct HostPatternResult {
pub:
	canonical string
	problem HostPatternProblem
}

pub struct Adapters {
pub:
	parse_host fn (&string) !HostPatternResult = missing_parse_host
	sandboxing_docs fn (&string) !string = missing_sandboxing_docs
	open_url fn (&string) ! = missing_open_url
	// The native adapter merges this projection into user settings.json while
	// retaining every unrelated key. It must not replace the file with it.
	persist_user_settings fn (&UserSettings) ! = missing_persist_user_settings
	render fn (Element) ! = missing_render
}

fn missing_parse_host(_ &string) !HostPatternResult {
	return error('http_proxy.HostPattern.parse adapter is not connected')
}

fn missing_sandboxing_docs(_ &string) !string {
	return error('client.zed_urls.sandboxing_docs adapter is not connected')
}

fn missing_open_url(_ &string) ! {
	return error('gpui.App.open_url adapter is not connected')
}

fn missing_persist_user_settings(_ &UserSettings) ! {
	return error('SettingsStore.update_settings_file / fs.Fs adapter is not connected')
}

fn missing_render(_ Element) ! {
	return error('GPUI settings element renderer adapter is not connected')
}

pub struct Hsla implements Copy {
pub:
	h f32
	s f32
	l f32
	a f32
}

pub enum ActionKind {
	set_sandbox_enabled
	set_allow_all_hosts
	set_allow_fs_write_all
	set_warn_confusable_unicode
	open_docs
	dismiss_error
	remove_host
	update_host
	add_host
	remove_path
	update_path
	add_path
}

// Owned callback captures. A renderer retains these values while its controls
// exist and borrows them for repeatable on_click/on_confirm invocations.
pub struct Action implements IClone {
pub:
	kind ActionKind
	window WeakWindow
	text string
	path utilpaths.Path
}

pub enum ElementKind {
	v_flex
	h_flex
	label
	button
	icon_button
	icon
	banner
	divider
	switch_field
	settings_section_header
	settings_input_field
}

// A complete ordered rendering tree, consumed at the GPUI integration seam.
// Styles keep the source builder's names; theme colors remain symbolic except
// the supplied empty-state border. Native integration must attach its children,
// action slots and callback values rather than rendering only its text.
pub struct Element {
pub mut:
	kind ElementKind
	id string
	text string
	description string
	placeholder string
	tooltip string
	icon string
	styles []string
	children []Element
	action_slot []Element
	state bool
	tab_index int = -1
	scroll_handle u64
	border_color ?Hsla
	on_click ?Action
	on_confirm ?Action
	on_toggle ?Action
}

pub enum UpdateKind {
	sandbox_enabled
	allow_all_hosts
	allow_fs_write_all
	warn_confusable_unicode
	add_host
	update_host
	remove_host
	add_path
	update_path
	remove_path
}

// Equivalent to the source's owned, queued FnOnce settings update. apply()
// consumes it. Queued operations use the latest user content when executed.
pub struct PermissionsUpdate implements Owned {
pub:
	kind UpdateKind
	value bool
	old_host string
	new_host string
	old_path utilpaths.Path
	new_path utilpaths.Path
}

pub fn (cx &Context) weak_window() WeakWindow {
	return WeakWindow{generation: cx.window_generation}
}

fn (cx &Context) can_update(window WeakWindow) bool {
	return cx.window_alive && cx.window_generation == window.generation
}

fn notify_window(window WeakWindow, mut cx Context) bool {
	if !cx.can_update(window) {
		cx.logged_errors << 'SettingsWindow entity is no longer available'
		return false
	}
	cx.notifications++
	return true
}

// Both comparisons borrow the exact stored paths. No lexical normalization is
// performed while identifying a row for replacement or deletion.
fn path_equal(a &utilpaths.Path, b &utilpaths.Path) bool {
	return a.style == b.style && utilpaths.path_starts_with(a, b) && utilpaths.path_starts_with(b, a)
}
