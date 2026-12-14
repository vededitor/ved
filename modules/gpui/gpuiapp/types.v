// SPDX-License-Identifier: Apache-2.0
// V translation of crates/gpui/src/app.rs at the pin in docs/gpui_app_upstream.json.
module gpuiapp

import sync.arc
import modules.gpui.gpuiplatform
import modules.gpui.gpuihotreload

pub const shutdown_timeout_ms = 200

pub struct Point implements Copy {
pub:
	x f32
	y f32
}

pub struct Bounds implements Copy {
pub:
	x      f32
	y      f32
	width  f32
	height f32
}

pub enum WindowBoundsKind {
	windowed
	maximized
	fullscreen
}

pub struct WindowBounds implements Copy {
pub:
	kind   WindowBoundsKind
	bounds Bounds
}

pub struct WindowHandle implements Copy {
pub:
	id        u64
	root_type u64
}

pub struct DisplayState {
pub:
	bounds              Bounds
	refresh_interval_ns ?i64
}

pub struct Display implements IClone {
pub:
	id             u64
	state          DisplayState
	visible_bounds Bounds
	uuid           string
}

pub enum DisplayEventKind {
	removed
	added
	changed
}

@[flag]
pub enum DisplayChanges {
	bounds
	refresh_interval
}

pub struct DisplayEvent {
pub:
	kind    DisplayEventKind
	id      u64
	changes DisplayChanges
}

pub enum QuitMode {
	default_mode
	last_window_closed
	explicit
}

pub enum CursorHideMode {
	never
	on_typing
	on_typing_and_action
}

pub enum InputPreference {
	character_input
	key_bindings
}

pub enum DispatchPhase {
	capture
	bubble
}

pub type PowerMode = gpuiplatform.PowerMode
pub type ThermalState = gpuiplatform.ThermalState
pub type WindowAppearance = gpuiplatform.WindowAppearance
pub type CursorStyle = gpuiplatform.CursorStyle
pub type AppLifecyclePhase = gpuiplatform.AppLifecyclePhase

pub enum Priority {
	high
	default_priority
	low
}

pub type TextRenderingMode = gpuiplatform.TextRenderingMode
pub type ActivationPolicy = gpuiplatform.ActivationPolicy

pub enum PlatformFamily {
	macos
	linux
	freebsd
	windows
	wasm
	other
}

pub enum GpuiMode {
	production
}

// Values admitted to retained storage are closed, ownership-checked variants.
// Missing sibling modules retain arbitrary concrete state through ResourceValue:
// its handle owns that state's native allocation and its type_id preserves Any's
// dynamic type identity. An open interface could erase a local borrowed lifetime
// in this compiler, so it is deliberately not used as a retained Any container.
pub type Value = EmptyValue
	| StringValue
	| IntValue
	| GlobalColors
	| SystemWindowTabControllerValue
	| ResourceValue

pub struct ResourceValue implements Owned, Drop {
pub:
	type_id  string
	resource Resource
}

pub fn (value &ResourceValue) type_key() string { return value.type_id.clone() }

pub fn (value &Value) type_key() string {
	return match value {
		EmptyValue { '()' }
		StringValue { 'string' }
		IntValue { 'i64' }
		GlobalColors { 'GlobalColors' }
		SystemWindowTabControllerValue { 'SystemWindowTabController' }
		ResourceValue { value.type_id.clone() }
	}
}

pub struct EmptyValue {}

pub fn (_ &EmptyValue) type_key() string { return '()' }

pub struct StringValue {
pub:
	value string
}

pub fn (_ &StringValue) type_key() string { return 'string' }

pub struct IntValue {
pub:
	value i64
}

pub fn (_ &IntValue) type_key() string { return 'i64' }

pub struct GlobalColors {
pub:
	colors map[string]u32
}

pub fn (_ &GlobalColors) type_key() string { return 'GlobalColors' }

pub struct ResourceCore implements Drop {
	id      u64
	release fn (u64) = no_release
}

pub struct Resource implements Owned, IClone, Drop {
pub:
	id   u64
	core arc.Arc[ResourceCore]
}

pub struct WeakResource implements Owned, IClone, Drop {
pub:
	id   u64
	core arc.Weak[ResourceCore]
}

pub struct Entity implements Owned, IClone, Drop {
pub:
	id      u64
	type_id string
	owner   Resource
}

pub struct WeakEntity implements Owned, IClone, Drop {
pub:
	id      u64
	type_id string
	owner   WeakResource
}

pub struct Reservation implements Owned {
pub:
	entity Entity
}

pub struct FocusHandle implements Owned, IClone, Drop {
pub:
	id    u64
	owner Resource
}

pub struct Action implements IClone {
pub:
	type_id string
	name    string
	data    string
}

pub struct KeyBinding implements IClone {
pub:
	keystrokes []string
	action     Action
	context    string
}

pub struct KeystrokeEvent {
pub:
	keystroke        string
	input_preference InputPreference
	action           []Action
	context_stack    []string
}

pub struct AnyTooltip implements IClone {
pub:
	view            Entity
	mouse_position  Point
	shared_callback []SharedTooltipCallback
	// The shared owning callback is supplied by new_tooltip.

	// The stateless fallback is private and errors if no callback was installed.
mut:
	check_visible_and_update fn (Bounds, mut Window, mut App) bool = tooltip_visible
}

pub struct AnyDrag implements Owned {
pub mut:
	view          Entity
	value         Resource
	cursor_offset Point
	cursor_style  ?CursorStyle
mut:
	external_payload_source fn (mut Window, mut App) ?string = no_external_payload
pub mut:
	owned_external_payload []OwnedDragPayloadCallback
}

pub enum PlatformOwnedDragState {
	suspended
	restored_in_source_window
}

pub struct PlatformOwnedDrag implements Owned {
pub mut:
	source_window u64
	state         PlatformOwnedDragState
	drag          []AnyDrag
}

pub struct WindowUpdateEntry implements Copy {
pub mut:
	window_id  u64
	bounds     WindowBounds
	display_id ?u64
}

// Window methods, arenas, render trees and native drawing live in sibling modules.
// This typed adapter exposes the state consumed by app.rs without replacing its logic.
pub struct Window implements Owned, Drop {
pub mut:
	handle                WindowHandle
	root                  []Entity
	bounds                WindowBounds
	display_id            ?u64
	removed               bool
	dirty                 bool
	refreshing            bool
	needs_present         bool
	next_frame_callbacks  int
	focus                 ?u64
	rendered_views        []u64
	available_actions     []string
	pending_keystrokes    []string
	dropped_images        []u64
	frames_drawn          int
	display_notifications int
	operations            []WindowOperation
}

pub enum WindowOperationKind {
	draw
	clear_frame
	appearance_changed
	schedule_frame
	activate
	blur
	refresh
	invalidate_view
	dispatch_action
	drop_image
}

pub struct WindowOperation {
pub:
	kind      WindowOperationKind
	entity_id u64
	action    []Action
}

pub type WindowOptions = gpuiplatform.WindowOptions

pub struct EntityEntry implements Owned {
pub mut:
	value  []Value
	lease  bool
	handle WeakEntity
}

pub struct GlobalLease implements Owned {
pub mut:
	global  []Value
	type_id string
}

pub struct GpuiBorrow implements Owned, Drop {
mut:
	entity Entity
	lease  []Value
}

pub enum ObserverKind {
	entity
	event
	global
	new_entity
	release
	keyboard_layout
	text_scale
	thermal
	display
	sleep
	wake
	lifecycle
	memory_warning
	restart
	window_closed
	keystroke
	interceptor
	quit
}

pub struct ObserverEvent {
pub:
	entity_id u64
	type_id   string
	event     []Value
	display   DisplayEvent
	phase     AppLifecyclePhase
	window_id ?u64
	keystroke []KeystrokeEvent
}

pub type ObserverCallback = fn (&ObserverEvent, &[]Value, mut App) bool
pub type DeferCallback = fn (mut App)
pub type QuitCallback = fn (mut App) Task

pub struct Subscription implements Owned, Drop {
mut:
	active         arc.Atomic[int]
	detached       bool
	capture_owners []CallbackOwner
}

struct Observer implements Owned {
	id                  u64
	kind                ObserverKind
	key                 u64
	type_id             string
	active              arc.Atomic[int]
	callback            ObserverCallback = keep_observer
	owned_callback      []OwnedObserverCallback
	release_callback    []OwnedReleaseCallback
	release_in_callback []OwnedReleaseInCallback
mut:
	window_id ?u64
}

struct QuitObserver implements Owned {
	id             u64
	active         arc.Atomic[int]
	callback       QuitCallback = ready_quit
	owned_callback []OwnedQuitCallback
}

pub enum EffectKind {
	notify
	emit
	refresh_windows
	notify_global_observers
	deferred
	entity_created
	activate_subscription
}

pub struct Effect implements Owned, Drop {
pub:
	kind        EffectKind
	emitter     u64
	event_type  string
	event       []Value
	global_type string
mut:
	callback DeferCallback = no_defer
pub:
	owned_callback []OwnedAppCallback
	entity         []Entity
	window         ?u64
	activation     []arc.Atomic[int]
}

pub struct ActionListener implements Owned {
pub:
	action_type    string
	bubble_only    bool
	owned_callback []OwnedActionCallback
mut:
	callback        fn (&Action, DispatchPhase, mut App) = no_action
	bubble_callback fn (&Action, mut App)                = no_bubble_action
}

pub struct MissingGlyph {
pub:
	grapheme string
	font     string
}

pub type MissingGlyphCallback = fn (&[]MissingGlyph, mut App)

struct MissingGlyphEntry {
mut:
	id             u64
	callback       []MissingGlyphCallback
	owned_callback []OwnedGlyphCallback
	active         arc.Atomic[int]
}

pub struct MissingGlyphCallbackSlot {
mut:
	entry   []MissingGlyphEntry
	next_id u64
	current arc.Atomic[u64]
}

pub struct MissingGlyphSubscription implements Owned, Drop {
mut:
	active         arc.Atomic[int]
	current        arc.Atomic[u64]
	id             u64
	platform       PlatformHost
	detached       bool
	capture_owners []CallbackOwner
}

pub struct AppBorrowError {
pub:
	attempted     string
	kind          string
	origin        string
	existing_kind string
}

struct BorrowOrigin {
mut:
	location string
	kind     string
}

struct AppCore implements Owned, Drop {
	state        shared App
	borrow_count arc.Atomic[int]
	origin       shared BorrowOrigin
}

pub struct AppCell implements Owned, IClone, Drop {
	core arc.Arc[AppCore]
}

pub struct AppRef implements Owned, Drop {
	core arc.Arc[AppCore]
mut:
	active bool = true
}

pub struct AppRefMut implements Owned, Drop {
	core arc.Arc[AppCore]
mut:
	active bool = true
}

pub struct Application implements Owned {
mut:
	cells []AppCell
}

pub struct ApplicationHandle implements Owned, Drop {
pub:
	cell AppCell
}

pub struct AsyncApp implements Owned, IClone, Drop {
	core arc.Weak[AppCore]
pub:
	background Resource
	foreground Resource
}

pub struct SystemWindowTab implements IClone {
pub mut:
	id             u64
	title          string
	handle         WindowHandle
	last_active_at i64
}

@[heap]
pub struct SystemWindowTabController {
pub mut:
	visible ?bool
	groups  map[int][]SystemWindowTab
}

struct EntityAccessScopes {
mut:
	scopes [][]u64
}

pub struct LeakDetectorSnapshot {
pub:
	entities []u64
}

@[heap]
pub struct App implements Owned {
pub mut:
	hot_reload gpuihotreload.HotReload
	platform PlatformHost
mut:
	window_new     fn (WindowHandle, WindowOptions, mut App) !Window = missing_window_new
	window_debug   fn (&Window) string = missing_window_debug_state
	colors_default fn () GlobalColors  = missing_colors_default
pub mut:
	app_weak                       []arc.Weak[AppCore]
	text_system_resource           Resource
	background                     Resource
	foreground                     Resource
	asset_source_resource          Resource
	svg_renderer_resource          Resource
	http_client_resource           Resource
	text_rendering                 TextRenderingMode
	keyboard_layout_name           string
	keyboard_mapper_name           string
	actions                        map[string]Action
	action_schema_values           map[string][]string
	action_deprecated              map[string]string
	action_deprecations            map[string]string
	action_docs                    map[string]string
	active_drag                    []AnyDrag
	platform_owned_drag            []PlatformOwnedDrag
	entities                       map[u64]EntityEntry
	next_entity_id                 u64 = 1
	windows_by_id                  map[u64][]Window
	window_handles                 map[u64]WindowHandle
	next_window_id                 u64 = 1
	focus_handles                  map[u64]WeakResource
	next_focus_id                  u64 = 1
	keymap                         []KeyBinding
	global_action_listeners        map[string][]ActionListener
	pending_effects                []Effect
	observers                      []Observer
	quit_observers                 []QuitObserver
	next_observer_id               u64 = 1
	missing_glyph_callback         MissingGlyphCallbackSlot
	missing_glyph_receiver_started bool
	missing_glyph_reporting        bool
	displays_by_id                 map[u64]DisplayState
	globals_by_type                map[string][]Value
	loading_assets                 map[string]CachedLoad
	pending_notifications          map[u64]bool
	pending_global_notifications   map[string]bool
	restart_path                   []string
	restart_arguments              []string
	layout_id_buffer               []u64
	propagate_event                bool = true
mut:
	prompt_builder []PromptRenderer
pub mut:
	prompt_default                bool = true
	window_invalidators_by_entity map[u64][]u64
	tracked_entities              map[u64][]u64
	current_window_by_entity      map[u64]u64
	access_tracker                shared EntityAccessScopes
	window_update_stack           []WindowUpdateEntry
	cursor_mode                   CursorHideMode = .on_typing_and_action
	reduced_motion                bool
	synced_animation_epoch        i64
	cached_power                  PowerMode
	accessibility_force_disabled  bool
	pending_updates               int
	quit_mode                     QuitMode
	quitting                      bool
	event_arena_generation        u64
	element_arena_bytes           int = 1024 * 1024
	event_arena_bytes             int = 1024 * 1024
	name                          []string
	profiler_enabled              bool
	foreground_journal_id         u64
	hang_monitor_task             []Task
mut:
	inspector_renderer     []InspectorRenderer
	inspector_elements     map[string]InspectorRenderer
	reopen_callbacks       []DeferCallback
	open_urls_callbacks    []fn (&[]string)
	notification_callbacks []fn (&SystemNotificationResponse, mut App)
pub mut:
	owned_reopen_callbacks       []OwnedAppCallback
	owned_open_urls_callbacks    []OwnedUrlsCallback
	owned_notification_callbacks []OwnedNotificationCallback
	owned_prompt_builder         []OwnedPromptCallback
	owned_inspector_renderer     []OwnedInspectorCallback
	owned_inspector_elements     map[string][]OwnedInspectorCallback
	reopen_generation            u64
	open_urls_generation         u64
	notification_generation      u64
	logs                         []string
}

pub type PromptRenderer = fn (string, string, string, []string, u64, mut Window, mut App) u64
pub type InspectorRenderer = fn (u64, &Value, mut Window, mut App) u64

pub struct CachedLoad {
pub mut:
	task   Task
	output []Value
mut:
	copy_output fn (&Value) Value = missing_asset_clone
}

fn no_release(_ u64) {}

fn no_defer(mut _ App) {}

fn keep_observer(_ &ObserverEvent, _ &[]Value, mut _ App) bool { return true }

fn ready_quit(mut _ App) Task { return Task{ ready: true } }

fn no_action(_ &Action, _ DispatchPhase, mut _ App) {}

fn tooltip_visible(_ Bounds, mut _ Window, mut _ App) bool {
	panic('tooltip callback unavailable: construct through new_tooltip')
}

fn no_external_payload(mut _ Window, mut _ App) ?string { return none }
