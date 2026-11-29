// SPDX-License-Identifier: GPL-3.0-or-later
module zedapp

// Owned SettingsStore projections. Values default to the pinned source's
// defaults; native integrations replace these snapshots when settings change.
pub struct AppSettings implements IClone {
pub mut:
	on_last_window_closed   string = 'platform_default'
	window_decorations      string = 'client'
	use_system_window_tabs  bool
	use_display_p3          bool
	window_background       string = 'opaque'
	disable_ai              bool
	confirm_quit            bool
	fullscreen_mode         string = 'native'
	on_new_window           string = 'launchpad'
	default_open_behavior   string = 'existing_window'
	ui_font_size            f32    = 16
	buffer_font_size        f32    = 15
	hide_mouse              ?HideMouseMode
	reduce_motion           ?ReduceMotionMode
	base_keymap             BaseKeymap
	vim_enabled             bool
	helix_enabled           bool
	theme                   ThemeSelection = ThemeSelection{ mode: 'system', light: 'One Light', dark: 'One Dark' }
	icon_theme              ThemeSelection = ThemeSelection{ name: 'Zed (Default)' }
	system_appearance       string         = 'dark'
	active_theme_appearance string         = 'dark'
}

pub enum HideMouseMode {
	never
	on_typing
	on_typing_and_action
}

pub enum ReduceMotionMode {
	on
	off
}

pub struct CursorHideModeSetting {
pub:
	value HideMouseMode
}

pub struct ReduceMotionSetting {
pub:
	value ReduceMotionMode
}

pub struct SettingsContent implements IClone {
pub mut:
	hide_mouse    ?HideMouseMode
	reduce_motion ?ReduceMotionMode
}

pub enum BaseKeymap {
	zed
	vscode
	jetbrains
	sublime_text
	atom
	textmate
	emacs
	cursor
	none
}

pub struct ThemeSelection implements IClone {
pub mut:
	name  string
	mode  ?string
	light string
	dark  string
}

pub fn (selection &ThemeSelection) selected_name(system_appearance string) string {
	if mode := selection.mode {
		appearance := if mode == 'system' { system_appearance } else { mode.clone() }
		return if appearance == 'light' { selection.light.clone() } else { selection.dark.clone() }
	}
	return selection.name.clone()
}

pub struct KeyBinding implements IClone {
pub mut:
	native_id      u64
	action_name    string
	keystrokes     []string
	context        ?string
	native_payload string
	source         string
}

pub enum ParseStatus {
	success
	failed
	unchanged
}

pub enum MigrationStatus {
	succeeded
	not_needed
	failed
}

pub struct SettingsParseResult implements IClone {
pub mut:
	parse_status            ParseStatus
	error                   string
	error_is_local_settings bool
	migration_status        MigrationStatus = .not_needed
	migration_error         string
}

pub enum GlobalConfigEventKind {
	tasks_updated
	debug_scenarios_updated
	other
}

pub struct GlobalConfigEvent implements IClone {
pub mut:
	kind  GlobalConfigEventKind
	error ?string
}

pub enum UserAgentsMdStateKind {
	loaded
	empty
	error
}

pub struct UserAgentsMdState implements IClone {
pub mut:
	kind UserAgentsMdStateKind
	text string
}

pub struct NotificationAction implements IClone {
pub mut:
	action  string
	dismiss bool = true
}

pub struct SettingsNotification implements IClone {
pub mut:
	id                string
	message           string
	markdown          bool
	primary_message   string
	primary_icon      string
	primary_action    NotificationAction
	image_cache_id    string
	retain_all_images bool
	markdown_font     string
	text_style        string
}

pub enum KeymapLoadKind {
	success
	some_failed
	json_parse_failure
}

pub struct KeymapLoadResult implements IClone {
pub mut:
	kind          KeymapLoadKind
	key_bindings  []KeyBinding
	error_message string
}

pub struct HostKeyBindings implements IClone {
pub:
	values []KeyBinding
}

pub struct HostKeymapResult implements IClone {
pub:
	value KeymapLoadResult
}

struct KeymapLayer implements IClone {
	path      string
	source    string
	filter_ai bool = true
}

struct KeymapReload implements IClone {
mut:
	task           Task
	layers         []KeymapLayer
	next_layer     int
	request_id     u64
	user_bindings  []KeyBinding
	is_full_reload bool
	disable_ai     bool
}

enum KeymapWorkerPhase {
	initial_defaults
	waiting_event
	migrating
	parsing
	reloading
}

struct KeymapWorker implements IClone {
mut:
	id                   u64
	retained_watcher     Task
	initial_task         Task
	phase                KeymapWorkerPhase
	old_base_keymap      BaseKeymap
	old_vim_enabled      bool
	old_helix_enabled    bool
	old_disable_ai       bool
	current_layout_id    string
	current_mapping      ?map[string]string
	base_updates         int
	layout_updates       int
	user_contents        []string
	user_channel_closed  bool
	user_keymap_content  string
	pending_user_content string
	migrating_in_memory  bool
	request_id           u64
	reload_task          Task
	load_result          KeymapLoadResult
	active               bool = true
}

pub struct IconThemePath implements IClone {
pub mut:
	path            string
	icons_root_path string
}

enum ThemeLoadKind {
	theme
	icon_theme
}

enum ThemeLoadPhase {
	reading
	loading
	finished
}

struct ThemeLoadJob implements IClone {
mut:
	kind             ThemeLoadKind
	path             string
	icons_root_path  string
	request_id       u64
	phase            ThemeLoadPhase
	success          bool
	completion_order u64
}

struct ThemeLoadGroup implements IClone {
mut:
	task  Task
	fs_id u64
	jobs  []ThemeLoadJob
}

pub struct SettingsRuntime implements IClone {
pub mut:
	notifications                     map[string]SettingsNotification
	global_config_observer_registered bool
	global_config_observers           map[u64]bool
	cursor_observer_registered        bool
	appearance_observer_registered    bool
	motion_observer_registered        bool
	user_agents_watchers              []u64
	agents_file_path                  string
	settings_watchers                 []u64
	migration_notification_present    bool
	key_bindings                      []KeyBinding
	keymap_workers                    map[u64]KeymapWorker
	keymap_reloads                    map[u64]KeymapReload
	keyboard_layout_id                string
	keyboard_mapping                  ?map[string]string
	available_themes                  map[string]bool
	available_icon_themes             map[string]bool
	theme_extension_paths             map[string]string
	icon_theme_extension_paths        map[string]IconThemePath
	theme_load_groups                 map[u64]ThemeLoadGroup
}
