// SPDX-License-Identifier: Apache-2.0
module linuxplatform

import sync
import sync.arc

pub struct NativeResource implements Owned, Drop {
pub:
	id      u64
	release fn (u64) = no_release
}

fn no_release(_ u64) {}

@[markused]
pub fn (mut value NativeResource) drop() { if value.id != 0 { value.release(value.id) } }

pub struct Resource implements Owned, IClone, Drop {
mut:
	owner arc.Arc[NativeResource] = arc.new(NativeResource{})
}

pub fn new_resource(id u64, release fn (u64)) Resource {
	return Resource{ owner: arc.new(NativeResource{ id: id, release: release }) }
}

pub fn (value &Resource) clone() Resource { return Resource{ owner: value.owner.clone() } }

pub fn (value &'a Resource) get['a]() &'a NativeResource { return value.owner.get() }

pub fn (value &Resource) strong_count() u64 { return value.owner.strong_count() }

pub fn (value &Resource) is_empty() bool { return value.owner.get().id == 0 }

@[markused]
pub fn (mut value Resource) drop() { value.owner.drop() }

struct Gate implements Owned, Drop {
mut:
	mutex &sync.Mutex
}

fn new_gate() Gate { return Gate{ mutex: sync.new_mutex() } }

@[markused]
fn (mut gate Gate) drop() {
	gate.mutex.destroy()
	unsafe { free(gate.mutex) }
}

// OS strings preserve arbitrary Unix bytes; UTF-8 text uses ordinary strings.
pub struct OsString implements Owned, IClone, Drop {
pub:
	bytes []u8
}

pub fn os_string(value &string) OsString { return OsString{ bytes: value.bytes() } }

fn os_text(value string) OsString { return os_string(&value) }

pub fn (value &OsString) clone() OsString { return OsString{ bytes: value.bytes.clone() } }

pub fn (value &OsString) eq(other &OsString) bool { return value.bytes == other.bytes }

@[markused]
pub fn (mut value OsString) drop() {
	unsafe { value.bytes.free() }
}

pub enum Backend {
	headless
	wayland
	x11
}

pub struct Features implements Copy {
pub:
	wayland        bool
	x11            bool
	screen_capture bool
	linux          bool = true
	freebsd        bool
}

pub fn (features Features) graphical() bool { return features.wayland || features.x11 }

pub struct WindowingModes implements Copy {
pub:
	headless bool
	wayland  bool
	x11      bool
}

pub fn (modes WindowingModes) str() string {
	mut flags := []string{}
	if modes.wayland { flags << 'WAYLAND' }
	if modes.x11 { flags << 'X11' }
	if modes.headless { flags << 'HEADLESS' }
	return 'WindowingModes(' + if flags.len == 0 { '0x0' } else { flags.join(' | ') } + ')'
}

pub struct GraphicalEnvironment implements Owned, IClone, Drop {
pub:
	values            map[string]OsString
	activation_tokens []string
}

pub fn (environment &GraphicalEnvironment) clone() GraphicalEnvironment {
	return GraphicalEnvironment{ values: environment.values.clone(), activation_tokens: environment.activation_tokens.clone() }
}

@[markused]
pub fn (mut environment GraphicalEnvironment) drop() {
	unsafe {
		environment.values.free()
		environment.activation_tokens.free()
	}
}

pub struct WindowingRequest implements Owned, IClone, Drop {
pub:
	headless    bool
	environment GraphicalEnvironment
}

pub fn (request &WindowingRequest) clone() WindowingRequest {
	return WindowingRequest{ headless: request.headless, environment: request.environment.clone() }
}

@[markused]
pub fn (mut request WindowingRequest) drop() { request.environment.drop() }

pub struct StartupEnvironment implements Owned, IClone, Drop {
pub:
	activation_tokens []string
	sockets           []Resource
}

pub fn (startup &StartupEnvironment) clone() StartupEnvironment {
	return StartupEnvironment{ activation_tokens: startup.activation_tokens.clone(), sockets: startup.sockets.clone() }
}

@[markused]
pub fn (mut startup StartupEnvironment) drop() {
	startup.sockets.clear()
	unsafe {
		startup.sockets.free()
		startup.activation_tokens.free()
	}
}

pub enum PowerMode {
	unknown
	low_power
	balanced
	high_power
}

pub enum PowerEventKind {
	sleep
	wake
	mode_changed
}

pub struct SystemPowerEvent implements Copy {
pub:
	kind PowerEventKind
	mode PowerMode
}

pub enum WindowAppearance {
	light
	dark
}

pub enum ThermalState {
	nominal
	fair
	serious
	critical
}

pub enum WindowButton {
	minimize
	maximize
	close
}

pub struct WindowButtonSlot implements Copy {
pub:
	present bool
	button  WindowButton
}

pub struct WindowButtonLayout implements Copy {
pub mut:
	left  [3]WindowButtonSlot
	right [3]WindowButtonSlot
}

pub fn linux_default_button_layout() WindowButtonLayout {
	mut layout := WindowButtonLayout{}
	layout.right[0] = WindowButtonSlot{ present: true, button: .minimize }
	layout.right[1] = WindowButtonSlot{ present: true, button: .maximize }
	layout.right[2] = WindowButtonSlot{ present: true, button: .close }
	return layout
}

pub struct PlatformInfo implements Copy {
pub:
	freebsd bool
	native  bool = true
}

pub struct Point implements Copy {
pub:
	x f32
	y f32
}

pub struct Modifiers implements Copy {
pub mut:
	shift    bool
	alt      bool
	control  bool
	platform bool
	function bool
}

pub struct Capslock implements Copy {
pub:
	on bool
}

pub const scroll_lines = f32(3)
pub const double_click_interval_ms = u64(400)
pub const double_click_distance = f32(5)
pub const pipe_read_timeout_ms = u64(4000)
pub const keyring_label = 'zed-github-account'
pub const file_picker_portal_missing = "Couldn't open file picker due to missing xdg-desktop-portal implementation."
pub const default_cursor_icon_name = 'left_ptr'

pub struct PathPromptOptions implements Owned, IClone, Drop {
pub:
	directories bool
	multiple    bool
	prompts     []string
}

pub struct Menu implements Owned, IClone, Drop {
pub:
	title string
	items []MenuItem
}

pub struct MenuItem implements Owned, IClone, Drop {
pub:
	label    string
	action   Resource
	children []MenuItem
}

pub struct WindowParams implements Owned, IClone, Drop {
pub:
	native Resource
}

pub struct ClipboardItem implements Owned, IClone, Drop {
pub:
	native Resource
	text   string
}

pub struct Notification implements Owned, IClone, Drop {
pub:
	native Resource
	tag    string
	title  string
	body   string
}

pub struct CallbackEvent implements Owned, IClone, Drop {
pub:
	urls     []string
	action   Resource
	response Resource
}

pub struct ResourceList implements Owned, IClone, Drop {
pub:
	present bool
	values  []Resource
}

pub fn (list &ResourceList) clone() ResourceList {
	return ResourceList{ present: list.present, values: list.values.clone() }
}

@[markused]
pub fn (mut list ResourceList) drop() {
	list.values.clear()
	unsafe { list.values.free() }
}

pub enum CallbackKind {
	open_urls
	quit
	reopen
	app_menu_action
	will_open_app_menu
	validate_app_menu_command
	keyboard_layout_change
	text_scale_factor_change
	system_sleep
	system_wake
	power_mode_change
	displays_changed
}
