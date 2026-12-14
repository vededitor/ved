// SPDX-License-Identifier: Apache-2.0
module macosplatform

import sync.arc

pub struct Resource implements Owned, Drop {
pub:
	id      u64
	release fn (u64) = no_release
mut:
	released bool
}

@[markused]
fn (mut value Resource) drop() {
	if !value.released {
		value.released = true
		value.release(value.id)
	}
}

fn no_release(_ u64) {}

pub enum ActivationPolicy {
	regular
	accessory
}

pub enum WindowingRequest {
	headless
	windowed
}

pub enum WindowKind {
	normal
	popup
	anchored_popup
}

pub enum WindowAppearance {
	light
	dark
	vibrant_light
	vibrant_dark
}

pub enum ThermalState {
	nominal
	fair
	serious
	critical
}

pub enum PowerMode {
	unknown
	low_power
	balanced
	high_power
}

pub enum ExecutorKind {
	foreground
	background
	main_queue
}

pub enum HandlerKind {
	will_finish_launching
	did_finish_launching
	reopen
	terminate
	menu_item
	validate_menu_item
	menu_open
	dock_menu
	open_urls
	keyboard_layout
	screen_parameters
	sleep
	wake
}

pub enum NativeSignature {
	notification
	reopen
	item_bool
	item_void
	urls
	object
}

pub struct Classes implements Owned {
pub:
	application arc.Arc[macosplatform.Resource]
	delegate    arc.Arc[macosplatform.Resource]
}

pub enum CursorStyle {
	arrow
	ibeam
	crosshair
	closed_hand
	open_hand
	pointing_hand
	resize_left
	resize_right
	resize_left_right
	resize_up
	resize_down
	resize_up_down
	resize_up_left_down_right
	resize_up_right_down_left
	resize_column
	resize_row
	ibeam_cursor_for_vertical_layout
	operation_not_allowed
	drag_link
	drag_copy
	contextual_menu
}

pub struct Version implements Copy {
pub:
	major u64
	minor u64
	patch u64
}

pub fn (version Version) at_least(major u64, minor u64, patch u64) bool {
	if version.major != major { return version.major > major }
	if version.minor != minor { return version.minor > minor }
	return version.patch >= patch
}

pub struct PlatformInfo implements Copy {
pub:
	mac    bool = true
	native bool = true
}

pub struct WindowParams implements IClone {
pub:
	kind WindowKind
	wire []u8
}

pub struct ClipboardItem implements IClone {
pub:
	bytes    []u8
	metadata []u8
}

pub struct NotificationAction implements IClone {
pub:
	id    string
	label string
}

pub struct Notification implements IClone {
pub:
	tag     string
	title   string
	body    string
	actions []NotificationAction
	wire    []u8
}

pub struct NotificationResponse implements IClone {
pub:
	tag       string
	action_id []string
}

pub struct PathPromptOptions implements IClone {
pub:
	directories bool
	files       bool
	multiple    bool
	prompt      []string
}

pub struct NativeUrl implements IClone {
pub:
	is_file bool
	// Zero or one value represents nullable native NSString/file-path results.
	absolute                   []string
	file_path                  []string
	file_system_representation []string
}

pub struct Action implements IClone {
pub:
	name         string
	data         []u8
	native       Resource
	clone_native fn (&Resource) Resource = missing_action_clone
}

fn missing_action_clone(_ &Resource) Resource { panic('missing Action::boxed_clone adapter') }

fn (action &Action) clone() Action {
	return Action{ name: action.name.clone(), data: action.data.clone(), native: action.clone_native(&action.native), clone_native: action.clone_native }
}

pub enum OsAction {
	cut
	copy
	paste
	select_all
	undo
	redo
}

pub enum MenuItemKind {
	separator
	action
	submenu
	system_menu
}

pub enum SystemMenuType {
	services
}

pub struct MenuItem implements IClone {
pub:
	kind             MenuItemKind
	name             string
	actions          []Action
	os_action        ?OsAction
	checked          bool
	disabled         bool
	items            []MenuItem
	system_menu_type SystemMenuType
}

fn (item &MenuItem) clone() MenuItem {
	mut actions := []Action{}
	for i := 0; i < item.actions.len; i++ { actions << item.actions[i].clone() }
	mut items := []MenuItem{}
	for i := 0; i < item.items.len; i++ { items << item.items[i].clone() }
	return MenuItem{ kind: item.kind, name: item.name.clone(), actions: actions, os_action: item.os_action, checked: item.checked, disabled: item.disabled, items: items, system_menu_type: item.system_menu_type }
}

pub struct Menu implements IClone {
pub:
	name     string
	items    []MenuItem
	disabled bool
}

fn (menu &Menu) clone() Menu {
	mut items := []MenuItem{}
	for i := 0; i < menu.items.len; i++ { items << menu.items[i].clone() }
	return Menu{ name: menu.name.clone(), items: items, disabled: menu.disabled }
}

pub struct Modifiers implements Copy {
pub:
	platform bool
	control  bool
	alt      bool
	shift    bool
}

pub struct Keystroke implements IClone {
pub:
	key       string
	modifiers Modifiers
}

pub struct KeyContext implements IClone {
pub:
	os   string = 'macos'
	tags []string
}

pub struct Predicate implements Owned {
pub:
	native   Resource
	evaluate fn (&Resource, &[]KeyContext) bool = missing_predicate
}

fn missing_predicate(_ &Resource, _ &[]KeyContext) bool {
	panic('missing keymap predicate adapter')
}

pub struct Binding implements Owned {
pub:
	strokes    []Keystroke
	predicates []Predicate
}

pub enum CallbackKind {
	finish_launching
	reopen
	quit
	keyboard_layout
	displays_changed
	system_sleep
	system_wake
	menu_command
	validate_menu_command
	will_open_menu
	open_urls
	notification_response
	thermal
	power
}

pub struct CallbackArgs implements Owned {
pub:
	urls     []string
	actions  []Action
	response NotificationResponse
	thermal  ThermalState
	power    PowerMode
}

pub struct Callback implements Owned {
pub:
	native Resource
	invoke fn (&Resource, &Platform, &CallbackArgs) bool = missing_callback
	// URL vectors and notification responses are moved into the source callback.
	invoke_owned fn (&Resource, &Platform, CallbackArgs) bool = missing_owned_callback
}

fn missing_callback(_ &Resource, _ &Platform, _ &CallbackArgs) bool {
	panic('missing application callback')
}

fn missing_owned_callback(_ &Resource, _ &Platform, args CallbackArgs) bool {
	drop_owned(args)
	panic('missing owning application callback')
}

struct CallbackEntry implements Owned {
	kind CallbackKind
mut:
	callbacks []Callback
}

pub struct IvarInfo implements IClone {
pub:
	exists              bool
	encoding            string
	encoding_is_pointer bool
}

// A weak registration and an upgraded owner's borrow replace the source's
// process-lifetime raw platform pointer at the Objective-C boundary.
pub struct PlatformObject implements Owned, Drop {
pub:
	ivar     IvarInfo
	platform arc.Weak[macosplatform.PlatformCell]
mut:
	released bool
}

@[markused]
fn (mut object PlatformObject) drop() {
	if object.released { return }
	object.released = true
	object.platform.drop()
	// Drop has exclusive access to the registration; destroy its metadata in
	// place instead of cloning a borrowed field into a temporary destructor.
	mut info := unsafe { &object.ivar }
	release_ivar_info(mut info)
}

fn release_ivar_info(mut info IvarInfo) { drop_owned(info) }

pub struct DebugSnapshot implements Copy {
pub:
	current_cursor_style        ?CursorStyle
	app_is_active               bool
	app_is_hidden               bool
	app_occlusion_state_visible bool
	key_window_number           ?i64
	main_window_number          ?i64
	low_power_mode              bool
}

pub struct TranslationRequest implements IClone {
pub:
	key_layout         []u8
	virtual_key_code   u16
	key_action         u16
	modifier_key_state u32
	keyboard_type      u32
	options            u32
	dead_key_state     u32
	max_string_length  uint
}

pub struct TranslationReply implements IClone {
pub:
	code                 u32
	dead_key_state       u32
	actual_string_length uint
	unicode              []u16
}

pub enum NotificationCommandKind {
	show
	dismiss
}

pub struct NotificationCommand implements Owned {
pub:
	kind         NotificationCommandKind
	notification Notification
	tag          string
}

pub struct NotificationRequest implements Owned {
pub:
	state      arc.Arc[macosplatform.Resource]
	foreground arc.Arc[macosplatform.Resource]
	background arc.Arc[macosplatform.Resource]
	command    NotificationCommand
}
