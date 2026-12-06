// SPDX-License-Identifier: GPL-3.0-or-later
module webevents

import sync.arc

pub struct Point {
pub:
	x f32
	y f32
}

pub struct Bounds {
pub:
	origin Point
	width  f32
	height f32
}

pub fn (b Bounds) contains(p Point) bool {
	return p.x >= b.origin.x && p.y >= b.origin.y && p.x <= b.origin.x + b.width && p.y <= b.origin.y + b.height
}

pub struct Modifiers {
pub mut:
	control  bool
	alt      bool
	shift    bool
	platform bool
	function bool
}

pub enum MouseButton {
	left
	middle
	right
	back
	forward
}

pub enum TouchPhase {
	started
	moved
	ended
	cancelled
}

pub struct Sample {
pub:
	time     f64
	client_x int
	client_y int
}

pub struct BlobOwner implements Drop {
pub:
	id      u64
	release fn (u64) @[required]
}

fn (mut value BlobOwner) drop() { value.release(value.id) }

pub struct ImageFile {
pub:
	format string
	owner  arc.Arc[BlobOwner]
}

pub fn new_image_file(format string, id u64, release fn (u64)) ImageFile {
	return ImageFile{format, arc.new(BlobOwner{id, release})}
}

pub fn (file &ImageFile) clone() ImageFile {
	return ImageFile{file.format.clone(), file.owner.clone()}
}

pub struct ClipboardEntry {
pub:
	text   ?string
	format ?string
	bytes  []u8
}

pub struct DomEvent {
pub:
	name                string
	key                 string
	pointer_type        string
	pointer_id          int
	button              int
	position            Point
	client_x            int
	client_y            int
	time                f64
	predictions         []Sample
	modifiers           Modifiers
	capslock            bool
	repeat              bool
	composing           bool
	cancelable          bool = true
	delta_x             f64
	delta_y             f64
	delta_mode          int
	input_type          string
	data                string
	clipboard_available bool
	clipboard_text      ?string
	images              []ImageFile
}

pub struct Input {
pub:
	kind                   string
	position               Point
	predicted_position     ?Point
	modifiers              Modifiers
	capslock               bool
	button                 MouseButton
	pressed_button         ?MouseButton
	click_count            int
	touch_id               u64
	phase                  TouchPhase
	delta                  Point
	delta_lines            bool
	key                    string
	key_char               ?string
	is_held                bool
	prefer_character_input bool
	first_mouse            bool
}

pub struct DispatchResult {
pub:
	propagate         bool = true
	default_prevented bool
}

pub struct Range {
pub:
	start int
	end   int
}

pub struct Snapshot implements IClone {
pub:
	visual_height       f64
	visual_scale        f64 = 1
	has_visual_viewport bool
	keyboard_height     ?f64
	viewport_meta       string
	mirror_enabled      bool
	mirror_focused      bool
	input_handler       bool
	accepts_text        bool
	bounds              ?Bounds
	mirror_value        string
	mirror_stored       string
	selection_start     ?int
	selection_end       ?int
	stored_selection    Range
	selected_range      ?Range
	marked_range        ?Range
	user_agent          string
	platform            string
	max_touch_points    int
	has_document        bool
	has_viewport        bool
	canvas_target       u64
	input_target        u64
	window_target       u64
	document_target     u64
	viewport_target     u64
	touch_slop          f32 = 10
}

pub enum ActionKind {
	prevent_default
	capture_pointer
	set_keyboard
	hold_canvas
	release_canvas
	mirror_focus
	mirror_blur
	schedule_sync
	refresh_active
	defer_refresh
	viewport_changed
	hover_changed
	replace_text
	replace_marked
	unmark
	adopt_mirror
	set_selection
	reject_selection
	log_error
	paste
}

pub struct Action {
pub:
	kind       ActionKind
	enabled    bool
	pointer_id int
	text       string
	range      ?Range
	entries    []ClipboardEntry
}

// Missing DOM, GPUI input handler, viewport and executor APIs are explicit
// typed adapter calls. Implementations must execute dispatch synchronously;
// query returns the live selection for each import, never a cached document offset.
pub interface Services {
mut:
 query() Snapshot
 perform(action Action)
 dispatch(input Input) ?DispatchResult
 read_blob(id u64) ![]u8
}

pub struct NativeWindow implements Drop {
pub:
	id              u64
	add_listener    fn (u64, u64, string, bool) u64 @[required]
	remove_listener fn (u64, u64, string, u64)      @[required]
	release         fn (u64)                        @[required]
}

fn (mut value NativeWindow) drop() { value.release(value.id) }

pub struct Window {
pub:
	owner       arc.Arc[NativeWindow]
	snapshot    Snapshot
	touch_input bool
	is_mac      bool
}

pub fn new_window(native NativeWindow, snapshot Snapshot, touch bool) Window {
	mac := is_mac_platform(&snapshot)
	return Window{arc.new(native), snapshot, touch, mac}
}

pub fn (window &Window) clone() Window {
	return Window{window.owner.clone(), window.snapshot.clone(), window.touch_input, window.is_mac}
}

pub struct EventListenerHandle implements Drop {
pub mut:
	owner       arc.Arc[NativeWindow]
	target      u64
	event_name  string
	token       u64
	non_passive bool
}

pub fn add(window &Window, target u64, name string) EventListenerHandle {
	native := window.owner.get()
	token := native.add_listener(native.id, target, name.clone(), false)
	return EventListenerHandle{window.owner.clone(), target, name, token, false}
}

pub fn add_non_passive(window &Window, target u64, name string) EventListenerHandle {
	native := window.owner.get()
	token := native.add_listener(native.id, target, name.clone(), true)
	return EventListenerHandle{window.owner.clone(), target, name, token, true}
}

@[markused]
pub fn (mut handle EventListenerHandle) drop() {
	native := handle.owner.get()
	native.remove_listener(native.id, handle.target, handle.event_name.clone(), handle.token)
	handle.owner.drop()
	handle.event_name = ''
}

pub struct WebEventListeners {
pub:
	handles []EventListenerHandle
}

pub struct TouchIds {
pub mut:
	next       u64
	active_ids map[int]u64
}

pub fn (mut ids TouchIds) start(pointer_id int) ?u64 {
	if ids.next == ~u64(0) { return none }
	id := ids.next
	ids.next++
	ids.active_ids[pointer_id] = id
	return id
}

pub fn (ids &TouchIds) active(pointer_id int) ?u64 {
	return ids.active_ids[pointer_id] or { return none }
}

pub fn (mut ids TouchIds) end(pointer_id int) ?u64 {
	id := ids.active_ids[pointer_id] or { return none }
	ids.active_ids.delete(pointer_id)
	return id
}

pub struct ClickState {
pub mut:
	last_position Point
	last_time     f64
	current_count int
}

pub fn default_click_state() ClickState { return ClickState{} }

pub struct Tap {
pub:
	pointer_id int
	position   Point
}

pub struct WindowState {
pub mut:
	touches        TouchIds
	clicks         ClickState
	modifiers      Modifiers
	capslock       bool
	mouse_position Point
	pressed_button ?MouseButton
	tap            ?Tap
	gesture_height f64
	composing      bool
	suppress_focus bool
	hovered        bool
}

pub struct PasteWork {
pub:
	window Window
	text   ?string
	images []ImageFile
}

pub fn (work PasteWork) run(mut services Services) {
	mut entries := []ClipboardEntry{}
	if text := work.text { entries << ClipboardEntry{ text: text } }
	for file in work.images {
		bytes := services.read_blob(file.owner.get().id) or {
			services.perform(Action{ kind: .log_error, text: 'failed to read pasted image: ${err}' })
			continue
		}
		entries << ClipboardEntry{ format: file.format.clone(), bytes: bytes }
	}
	if entries.len > 0 { services.perform(Action{ kind: .paste, entries: entries }) }
}
