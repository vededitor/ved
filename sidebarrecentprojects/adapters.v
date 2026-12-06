// SPDX-License-Identifier: GPL-3.0-or-later
module sidebarrecentprojects

import sync.arc

pub interface Fs {
	native_name() string
}

pub interface WorkspaceDb {
	native_name() string
}

pub interface GroupIdentity {
	matches_identity(other &GroupIdentity) bool
}

pub interface RemoteOptions {
	display_name() string
	is_ssh() bool
}

pub interface HighlightValue {
	plain_text() string
}

pub struct Path implements Drop {
pub:
	bytes []u8
}

pub fn path(value string) Path { return Path{ bytes: value.bytes() } }

pub fn (value &Path) clone() Path { return Path{ bytes: value.bytes.clone() } }

pub fn (mut value Path) drop() {
	unsafe { value.bytes.free() }
}

pub fn clone_paths(values &[]Path) []Path {
	mut result := []Path{}
	for i in 0 .. (*values).len { result << (*values)[i].clone() }
	return result
}

pub enum PathStyle {
	posix
	windows
}

pub struct RemoteConnection implements Drop {
pub:
	owner arc.Arc[RemoteOptions]
}

pub fn remote_connection(value RemoteOptions) RemoteConnection {
	return RemoteConnection{ owner: arc.new(value) }
}

pub fn (mut value RemoteConnection) drop() { value.owner.drop() }

pub fn (value &RemoteConnection) clone() RemoteConnection {
	return RemoteConnection{ owner: value.owner.clone() }
}

pub fn (value &RemoteConnection) display_name() string { return value.owner.get().display_name() }

pub fn (value &RemoteConnection) is_ssh() bool { return value.owner.get().is_ssh() }

pub enum LocationKind {
	local
	remote
}

pub struct Location implements Drop {
pub:
	kind        LocationKind
	connections []RemoteConnection
}

pub fn local_location() Location { return Location{} }

pub fn remote_location(connection RemoteConnection) Location {
	return Location{ kind: .remote, connections: [connection] }
}

pub fn (mut location Location) drop() {
	for location.connections.len > 0 { drop_owned(location.connections.pop()) }
	unsafe { location.connections.free() }
}

pub struct RecentWorkspace implements Drop {
pub:
	workspace_id   i64
	identity_paths []Path
	paths          []Path
	location       Location
	group_key      arc.Arc[GroupIdentity]
	path_style     PathStyle
}

pub fn (mut workspace RecentWorkspace) drop() {
	for workspace.identity_paths.len > 0 { drop_owned(workspace.identity_paths.pop()) }
	for workspace.paths.len > 0 { drop_owned(workspace.paths.pop()) }
	workspace.location.drop()
	workspace.group_key.drop()
	unsafe {
		workspace.identity_paths.free()
		workspace.paths.free()
	}
}

pub interface AppStateValue {
	native_name() string
}

pub struct AppState implements Drop {
pub:
	fs     arc.Arc[Fs]
	values []arc.Arc[AppStateValue]
}

pub fn (mut app AppState) drop() {
	app.fs.drop()
	for app.values.len > 0 {
		mut value := app.values.pop()
		value.drop()
	}
	unsafe { app.values.free() }
}

pub struct Workspace implements Drop {
pub:
	database_id ?i64
	app_state   arc.Arc[AppState]
}

pub fn (mut workspace Workspace) drop() { workspace.app_state.drop() }

pub struct FocusHandle implements Owned {
pub:
	id u64
}

pub struct MultiWorkspaceWindow implements Owned {
pub:
	id u64
}

pub struct WindowOption implements Drop {
pub mut:
	values []arc.Arc[MultiWorkspaceWindow]
}

pub fn (mut option WindowOption) drop() {
	for option.values.len > 0 {
		mut value := option.values.pop()
		value.drop()
	}
	unsafe { option.values.free() }
}

pub struct OpenOptions implements Drop {
pub:
	requesting_window []arc.Arc[MultiWorkspaceWindow]
}

pub fn (value &OpenOptions) clone() OpenOptions {
	mut windows := []arc.Arc[MultiWorkspaceWindow]{}
	for i in 0 .. value.requesting_window.len { windows << value.requesting_window[i].clone() }
	return OpenOptions{ requesting_window: windows }
}

pub fn (mut options OpenOptions) drop() {
	for options.requesting_window.len > 0 {
		mut value := options.requesting_window.pop()
		value.drop()
	}
	unsafe { options.requesting_window.free() }
}

pub enum OpenMode {
	activate
}

pub enum ActionKind {
	open_local
	open_remote
}

pub struct OpenAction implements Owned {
pub:
	kind                     ActionKind
	create_new_window        ?bool = false
	from_existing_connection bool
}

pub fn (action &OpenAction) clone() OpenAction {
	return OpenAction{ kind: action.kind, create_new_window: action.create_new_window, from_existing_connection: action.from_existing_connection }
}

pub struct Candidate {
pub:
	id     uint
	string string
}

pub struct StringMatch implements Drop {
pub:
	candidate_id uint
	score        f64
	positions    []uint
	string       string
}

pub fn (mut hit StringMatch) drop() {
	unsafe {
		hit.positions.free()
		hit.string.free()
	}
}

pub struct ReadyTask implements Owned {
pub:
	complete bool = true
}

pub struct PickerConfig implements Owned {
pub:
	list              bool = true
	measure_all       bool = true
	scrollbar         bool = true
	initial_width_rem f32  = 18
	popover           bool = true
}

pub struct Picker implements Drop {
pub:
	delegate      SidebarRecentProjectsDelegate
	focus         arc.Arc[FocusHandle]
	configuration PickerConfig
pub mut:
	query string
}

pub fn (mut picker Picker) drop() {
	picker.delegate.drop()
	picker.focus.drop()
	unsafe { picker.query.free() }
}

pub interface SubscriptionResource {
mut:
	cancel()
}

pub struct Subscription implements Drop {
mut:
	values []SubscriptionResource
}

pub fn subscription(resource SubscriptionResource) Subscription {
	return Subscription{ values: [resource] }
}

pub fn (mut lease Subscription) drop() {
	for lease.values.len > 0 {
		mut value := lease.values.pop()
		value.cancel()
		drop_owned(value)
	}
	unsafe { lease.values.free() }
}

pub struct HighlightResult implements Drop {
pub:
	label        arc.Arc[HighlightValue]
	matched_text string
}

pub fn (mut result HighlightResult) drop() {
	result.label.drop()
	unsafe { result.matched_text.free() }
}

pub struct MatchRow implements Drop {
pub:
	id            uint
	selected      bool
	inset         bool     = true
	spacing       string   = 'sparse'
	styles        []string = ['h_flex', 'w_full', 'min_w_0', 'gap_3', 'flex_grow_1']
	show_icon     bool
	icon          string
	icon_color    string = 'muted'
	prefix        []arc.Arc[string]
	highlighted   arc.Arc[HighlightValue]
	paths         []string
	active        bool
	tooltip_label string = 'Open Project in This Window'
	tooltip_path  arc.Arc[string]
}

pub fn (mut row MatchRow) drop() {
	for row.prefix.len > 0 {
		mut value := row.prefix.pop()
		value.drop()
	}
	row.highlighted.drop()
	row.tooltip_path.drop()
	unsafe {
		row.prefix.free()
		row.paths.free()
	}
}

pub struct MatchRowOption implements Drop {
pub mut:
	values []MatchRow
}

pub fn (mut option MatchRowOption) drop() {
	for option.values.len > 0 { drop_owned(option.values.pop()) }
	unsafe { option.values.free() }
}

pub struct FooterButton implements Drop {
pub:
	id                string
	label             string
	styles            []string = ['h_flex', 'w_full', 'gap_1', 'justify_between']
	keybinding_action OpenAction
	keybinding_focus  []arc.Arc[FocusHandle]
	binding           FooterBinding
}

pub fn (mut button FooterButton) drop() {
	for button.keybinding_focus.len > 0 {
		mut value := button.keybinding_focus.pop()
		value.drop()
	}
	button.binding.drop()
	unsafe { button.keybinding_focus.free() }
}

pub struct Footer implements Drop {
pub:
	styles  []string = ['v_flex', 'p_1p5', 'flex_1', 'gap_1', 'border_t_1', 'border_color:variant']
	buttons []FooterButton
}

pub fn (mut footer Footer) drop() {
	for footer.buttons.len > 0 { drop_owned(footer.buttons.pop()) }
	unsafe { footer.buttons.free() }
}

pub struct PopoverRender implements Drop {
pub:
	key_context string   = 'SidebarRecentProjects'
	styles      []string = ['v_flex']
	width_rem   f32      = 18
	picker      arc.Arc[Picker]
}

pub fn (mut render PopoverRender) drop() { render.picker.drop() }

// Sibling database, picker, path, fuzzy, native-window and renderer services
// require real adapters. Unavailable services always report an error.
pub interface Host {
	new_focus_handle() !arc.Arc[FocusHandle]
	new_picker(delegate SidebarRecentProjectsDelegate, configuration PickerConfig) !arc.Arc[Picker]
	subscribe_picker(picker &arc.Arc[Picker], listener PickerDismissBinding) !Subscription
	global_database() !arc.Arc[WorkspaceDb]
	schedule_load(task LoadTask) !
	recent_projects(database &arc.Arc[WorkspaceDb], fs &arc.Arc[Fs]) ![]RecentWorkspace
	log_error(message string) !
	update_picker_matches(picker &arc.Arc[Picker], query string) !
	focus(handle &arc.Arc[FocusHandle]) !
	dismiss_popover(popover &arc.Arc[SidebarRecentProjects]) !
	dismiss_picker(delegate &arc.Arc[DelegateState]) !
	compact_path(path &Path) !Path
	lossy_path_text(path &Path) !string
	fuzzy_match(candidates &[]Candidate, query string, max_results uint) ![]StringMatch
	multi_workspace_window() !WindowOption
	defer_local_open(task LocalOpenTask) !
	open_local_and_detach_log(window &arc.Arc[MultiWorkspaceWindow], paths []Path, mode OpenMode) !
	fill_ssh_settings(connection RemoteConnection) !RemoteConnection
	spawn_remote(task RemoteOpenTask, error_prompt string) !
	open_remote(connection RemoteConnection, paths []Path, app_state arc.Arc[AppState], options OpenOptions) !
	highlights_for_path(path &Path, style PathStyle, positions &[]uint, path_start_offset uint) !HighlightResult
	join_highlights(labels []arc.Arc[HighlightValue], separator string) !arc.Arc[HighlightValue]
	icon_for_connection(location &Location) !string
	dispatch_action(action OpenAction) !
	render(popover PopoverRender) !
}

pub struct MissingHost {}

pub fn (_ &MissingHost) new_focus_handle() !arc.Arc[FocusHandle] {
	return error('GPUI focus adapter unavailable')
}

pub fn (_ &MissingHost) new_picker(_ SidebarRecentProjectsDelegate, _ PickerConfig) !arc.Arc[Picker] {
	return error('Picker construction adapter unavailable')
}

pub fn (_ &MissingHost) subscribe_picker(_ &arc.Arc[Picker], _ PickerDismissBinding) !Subscription {
	return error('picker subscription adapter unavailable')
}

pub fn (_ &MissingHost) global_database() !arc.Arc[WorkspaceDb] {
	return error('workspace database adapter unavailable')
}

pub fn (_ &MissingHost) schedule_load(_ LoadTask) ! {
	return error('recent projects task scheduling adapter unavailable')
}

pub fn (_ &MissingHost) recent_projects(_ &arc.Arc[WorkspaceDb], _ &arc.Arc[Fs]) ![]RecentWorkspace {
	return error('recent project database query adapter unavailable')
}

pub fn (_ &MissingHost) log_error(_ string) ! { return error('error logging adapter unavailable') }

pub fn (_ &MissingHost) update_picker_matches(_ &arc.Arc[Picker], _ string) ! {
	return error('Picker update matches adapter unavailable')
}

pub fn (_ &MissingHost) focus(_ &arc.Arc[FocusHandle]) ! {
	return error('native focus adapter unavailable')
}

pub fn (_ &MissingHost) dismiss_popover(_ &arc.Arc[SidebarRecentProjects]) ! {
	return error('popover dismiss event adapter unavailable')
}

pub fn (_ &MissingHost) dismiss_picker(_ &arc.Arc[DelegateState]) ! {
	return error('picker dismiss event adapter unavailable')
}

pub fn (_ &MissingHost) compact_path(_ &Path) !Path {
	return error('path compaction adapter unavailable')
}

pub fn (_ &MissingHost) lossy_path_text(_ &Path) !string {
	return error('path display adapter unavailable')
}

pub fn (_ &MissingHost) fuzzy_match(_ &[]Candidate, _ string, _ uint) ![]StringMatch {
	return error('fuzzy_nucleo matching adapter unavailable')
}

pub fn (_ &MissingHost) multi_workspace_window() !WindowOption {
	return error('window handle downcast adapter unavailable')
}

pub fn (_ &MissingHost) defer_local_open(_ LocalOpenTask) ! {
	return error('deferred local project opening adapter unavailable')
}

pub fn (_ &MissingHost) open_local_and_detach_log(_ &arc.Arc[MultiWorkspaceWindow], _ []Path, _ OpenMode) ! {
	return error('local project open task adapter unavailable')
}

pub fn (_ &MissingHost) fill_ssh_settings(_ RemoteConnection) !RemoteConnection {
	return error('remote connection settings adapter unavailable')
}

pub fn (_ &MissingHost) spawn_remote(_ RemoteOpenTask, _ string) ! {
	return error('remote project task scheduling adapter unavailable')
}

pub fn (_ &MissingHost) open_remote(_ RemoteConnection, _ []Path, _ arc.Arc[AppState], _ OpenOptions) ! {
	return error('remote project opening adapter unavailable')
}

pub fn (_ &MissingHost) highlights_for_path(_ &Path, _ PathStyle, _ &[]uint, _ uint) !HighlightResult {
	return error('path highlighting adapter unavailable')
}

pub fn (_ &MissingHost) join_highlights(_ []arc.Arc[HighlightValue], _ string) !arc.Arc[HighlightValue] {
	return error('highlight joining adapter unavailable')
}

pub fn (_ &MissingHost) icon_for_connection(_ &Location) !string {
	return error('remote connection icon adapter unavailable')
}

pub fn (_ &MissingHost) dispatch_action(_ OpenAction) ! {
	return error('native action dispatch adapter unavailable')
}

pub fn (_ &MissingHost) render(_ PopoverRender) ! {
	return error('GPUI popover renderer adapter unavailable')
}
