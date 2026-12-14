// SPDX-License-Identifier: GPL-3.0-or-later
module workspaceitem

import sync.arc

pub const leader_update_throttle_ms = u64(200)

pub struct SaveOptions implements Copy {
pub:
	format       bool = true
	force_format bool
	autosave     bool
}

pub fn default_save_options() SaveOptions { return SaveOptions{ format: true } }

pub enum ItemEvent {
	close_item
	update_tab
	update_breadcrumbs
	edit
}

pub enum Color {
	default_color
	muted
	hidden
}

pub enum ItemBufferKind {
	multibuffer
	singleton
	none
}

pub enum Capability {
	read_write
	read
	read_only
}

// Opaque sibling enum discriminant; zero is the source Hidden default.
pub struct ToolbarItemLocation implements Copy {
pub:
	value u32
}

pub enum FollowEvent {
	unfollow
}

pub enum Dedup {
	keep_existing
	replace_existing
}

pub enum CollaboratorKind {
	agent
	peer_id
}

pub struct CollaboratorId implements Copy {
pub:
	kind    CollaboratorKind
	peer_id u64
}

pub struct ViewId implements Copy {
pub:
	creator CollaboratorId
	id      u64
}

pub struct Point implements Copy {
pub:
	x f32
	y f32
}

pub struct Anchor implements Copy {
pub:
	buffer_id  u64
	offset     u64
	bias_right bool
}

pub struct ProjectPath implements IClone {
pub:
	worktree_id u64
	path        string
}

pub struct TabContentParams implements Copy {
pub:
	detail                ?int
	selected              bool
	preview               bool
	deemphasized          bool
	max_title_len         ?int
	truncate_title_middle bool
}

pub fn (params TabContentParams) text_color() Color {
	if params.deemphasized { return if params.selected { .muted } else { .hidden } }
	return if params.selected { .default_color } else { .muted }
}

pub struct HighlightedText implements IClone {
pub:
	text       string
	highlights []Highlight
}

pub struct Highlight implements Copy {
pub:
	start int
	end   int
	style u32
}

pub struct Font implements IClone {
pub:
	family string
	weight int
	italic bool
	native []Entity
}

pub struct Breadcrumbs implements IClone {
pub:
	items []HighlightedText
	font  []Font
}

pub struct Icon implements IClone {
pub:
	name   string
	native []Entity
}

pub struct Element implements IClone {
pub:
	kind        string
	text        string
	single_line bool
	color       Color
	native      []Entity
}

pub struct Action implements IClone {
pub:
	name    string
	payload []u8
	owners  []Entity
}

pub struct MenuAction implements IClone {
pub:
	label  string
	action Action
}

// The event keeps the concrete payload boxed once. Downcast eligibility uses
// its stable source type ID, and all consumers borrow the event while mapping.
pub interface EventPayload {
	type_id() u64
}

pub struct BytePayload implements IClone {
pub:
	id    u64
	bytes []u8
}

pub fn (payload &BytePayload) type_id() u64 { return payload.id }

struct PayloadBox implements Drop {
mut:
	values []EventPayload
}

@[markused]
fn (mut payload PayloadBox) drop() {
	for payload.values.len > 0 {
		value := payload.values.pop()
		drop_owned(value)
	}
	payload.values = []EventPayload{}
}

pub struct Event implements IClone, Drop {
mut:
	owner arc.Arc[PayloadBox] @[required]
}

pub fn event(payload EventPayload) Event {
	return Event{ owner: arc.new(PayloadBox{ values: [payload] }) }
}

pub fn (value &Event) clone() Event { return Event{ owner: value.owner.clone() } }

pub fn (value &Event) type_id() u64 { return value.owner.get().values[0].type_id() }

pub fn (value &'a Event) payload['a]() &'a EventPayload { return &value.owner.get().values[0] }

@[markused]
pub fn (mut value Event) drop() { value.owner.drop() }

pub struct ProtocolValue implements IClone {
pub:
	kind   string
	bytes  []u8
	owners []Entity
}

pub struct FollowerUpdate implements IClone {
pub:
	id        ?ProtoViewId
	variant   []ProtocolValue
	leader_id ?u64
}

pub struct ProtoViewId implements Copy {
pub:
	creator_peer_id u64
	id              u64
}

pub fn (id ViewId) to_proto() ?ProtoViewId {
	if id.creator.kind != .peer_id { return none }
	return ProtoViewId{ creator_peer_id: id.creator.peer_id, id: id.id }
}

pub enum AutosaveKind {
	off
	after_delay
	on_focus_change
	on_window_change
}

pub struct AutosaveSetting implements Copy {
pub:
	kind         AutosaveKind
	milliseconds u64
}

pub struct WorkspaceSettings implements Copy {
pub:
	autosave             AutosaveSetting
	close_on_file_delete bool
}

pub struct SettingsSnapshot implements IClone {
pub:
	global WorkspaceSettings
	scoped map[string]WorkspaceSettings
}

fn location_key(path &ProjectPath) string { return '${path.worktree_id}:${path.path}' }

pub struct Window implements Copy {
pub:
	id u64
}

pub struct App implements Drop, IClone {
pub mut:
	settings     SettingsSnapshot
	context_item []WeakItemHandle
mut:
	runtime arc.Arc[Runtime] @[required]
}

pub fn app(runtime &arc.Arc[Runtime], settings SettingsSnapshot) App {
	return App{ runtime: runtime.clone(), settings: settings }
}

pub fn (cx &App) clone() App {
	return App{ runtime: cx.runtime.clone(), settings: cx.settings.clone(), context_item: cx.context_item.clone() }
}

fn (cx &App) for_item(item &ItemHandle) App {
	return App{ runtime: cx.runtime.clone(), settings: cx.settings.clone(), context_item: [item.downgrade_item()] }
}

pub fn (cx &App) entity_id() ?u64 {
	if cx.context_item.len > 0 { return cx.context_item[0].id() }
	return none
}

pub fn (cx &App) entity() ?ItemHandle {
	if cx.context_item.len > 0 { return cx.context_item[0].upgrade() }
	return none
}

pub fn (cx &'a App) host['a]() &'a Host { return cx.runtime.get().host() }

pub fn (cx &'a App) settings_for['a](path &[]ProjectPath) &'a WorkspaceSettings {
	if path.len > 0 {
		key := location_key(path[0])
		if key in cx.settings.scoped { return unsafe { &cx.settings.scoped[key] } }
	}
	return &cx.settings.global
}

@[markused]
pub fn (mut cx App) drop() {
	cx.runtime.drop()
	cx.settings = SettingsSnapshot{}
	cx.context_item = []WeakItemHandle{}
}

pub interface TooltipRenderer {
	render(window &Window, cx &App) AnyView
}

pub struct TabTooltipContent implements Drop {
pub mut:
	text string
mut:
	custom []TooltipRenderer
}

pub fn text_tooltip(text string) TabTooltipContent { return TabTooltipContent{ text: text } }

pub fn custom_tooltip(renderer TooltipRenderer) TabTooltipContent {
	return TabTooltipContent{ custom: [renderer] }
}

pub fn (value &TabTooltipContent) is_custom() bool { return value.custom.len > 0 }

pub fn (value &TabTooltipContent) render(window &Window, cx &App) ?AnyView {
	if value.custom.len == 0 { return none }
	return value.custom[0].render(window, cx)
}

@[markused]
pub fn (mut value TabTooltipContent) drop() {
	for value.custom.len > 0 {
		callback := value.custom.pop()
		drop_owned(callback)
	}
	value.custom = []TooltipRenderer{}
	value.text = ''
}
