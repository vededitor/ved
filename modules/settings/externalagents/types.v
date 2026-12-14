// SPDX-License-Identifier: GPL-3.0-or-later
module externalagents

import sync.arc

// Typed stand-ins for the imported GPUI, editor and settings APIs. Native
// entities share a real Arc; dropping the final owner releases the native lease.
pub struct NativeLease implements Owned, Drop {
pub:
	id      u64
	release fn (u64) @[required]
}

pub fn (mut value NativeLease) drop() { value.release(value.id) }

pub struct Entity implements Owned, IClone, Drop {
	owner arc.Arc[NativeLease] @[required]
}

pub type WeakEntity = arc.Weak[NativeLease]

pub fn entity(lease NativeLease) Entity { return Entity{ owner: arc.new(lease) } }

pub fn (value &Entity) clone() Entity { return Entity{ owner: value.owner.clone() } }

pub fn (value &Entity) id() u64 { return value.owner.get().id }

pub fn (value &Entity) downgrade() WeakEntity { return value.owner.downgrade() }

pub fn (value &Entity) strong_count() int { return value.owner.strong_count() }

pub fn (value &'a Entity) borrowed_resource['a]() &'a NativeLease { return value.owner.get() }

pub fn (mut value Entity) drop() { value.owner.drop() }

pub struct AgentId implements Owned, IClone, Drop {
	owner arc.Arc[string] @[required]
}

pub fn agent_id(text string) AgentId { return AgentId{ owner: arc.new(text) } }

pub fn (id &AgentId) clone() AgentId { return AgentId{ owner: id.owner.clone() } }

pub fn (id &AgentId) text() string { return id.owner.get().clone() }

pub fn (id &'a AgentId) borrowed_text['a]() &'a string { return id.owner.get() }

pub fn (mut id AgentId) drop() { id.owner.drop() }

pub enum ExternalAgentSource {
	custom
	registry
}

pub type AgentConfigOptionValue = bool | string

// The imported enum is represented by its discriminant plus exactly its fields.
// Registry values have no command/arguments; validation only creates Custom.
pub struct CustomAgentServerSettings implements Owned, IClone {
pub:
	source                        ExternalAgentSource
	path                          string
	args                          []string
	env                           map[string]string
	default_mode                  ?string
	default_config_options        map[string]AgentConfigOptionValue
	favorite_config_option_values map[string][]string
}

pub struct SettingsFile implements Owned, IClone {
pub mut:
	has_agent_servers bool
	agent_servers     map[string]CustomAgentServerSettings
}

pub struct WindowHandle {
pub:
	id u64
}

pub struct SettingsWindow implements Owned {
pub:
	entity                          Entity @[required]
	original_window                 ?WindowHandle
	external_agent_add_focus_handle Entity @[required]
pub mut:
	// Zero or one element models Option<CustomAgentForm> without borrowing a
	// temporary option payload during mutable editor callbacks.
	custom_agent_form []CustomAgentForm
}

/// An external agent listed on the page, paired with the data needed to render
/// its row: the optional extension-provided icon path, a human-readable name,
/// and where the agent came from.
pub struct AgentRow implements Owned {
pub:
	id           AgentId @[required]
	icon         ?string
	display_name string
	sort_key     string
	source       ExternalAgentSource
}

pub struct ExistingAgent implements Owned {
pub:
	id       AgentId @[required]
	settings CustomAgentServerSettings
}

pub struct KeyValueRow implements Owned {
pub:
	key   Entity @[required]
	value Entity @[required]
}

/// Editor-backed state for the custom external agent add/edit form.
pub struct CustomAgentForm implements Owned {
pub:
	/// `Some` when editing an existing agent (used to remove the old entry on rename).
	original_id ?AgentId
	name        Entity @[required]
	command     Entity @[required]
	args        Entity @[required]
	/// Advanced fields not surfaced by the form. They're preserved verbatim so
	/// editing the basic settings doesn't drop a user's hand-written config.
	default_mode                  ?string
	default_config_options        map[string]AgentConfigOptionValue
	favorite_config_option_values map[string][]string
	/// Stable handles for the Cancel/Save buttons so they can render a focus
	/// ring. `Filled`/`Subtle` buttons only get a subtle `focus_visible`
	/// background change otherwise, which is hard to see.
	cancel_focus_handle Entity @[required]
	save_focus_handle   Entity @[required]
pub mut:
	env   []KeyValueRow
	error ?string
}

pub struct KeyValue implements Owned, IClone {
pub:
	key   string
	value string
}

/// Plain (editor-free) snapshot of the form's contents, so the validation /
/// build logic can be exercised without a GPUI context.
pub struct CustomAgentFormValues implements Owned {
pub:
	original_id                   ?AgentId
	name                          string
	command                       string
	args                          string
	env                           []KeyValue
	default_mode                  ?string
	default_config_options        map[string]AgentConfigOptionValue
	favorite_config_option_values map[string][]string
}

pub struct BuiltSettings implements Owned {
pub:
	id          AgentId @[required]
	original_id ?AgentId
	content     CustomAgentServerSettings
}

pub enum EditKind {
	remove
	save
}

pub struct SettingsEdit implements Owned {
pub mut:
	kind        EditKind
	id          AgentId @[required]
	source      ExternalAgentSource
	original_id ?AgentId
	content     CustomAgentServerSettings
}

pub struct DynamicPage {
pub:
	title       string
	section     string
	setting_key string
	is_root     bool
}

pub struct BufferRange {
pub:
	start int
	end   int
}

pub struct BufferEdit implements Owned {
pub:
	range       BufferRange
	replacement string
}

pub struct BufferSnapshot implements Owned {
pub:
	text string
}

pub struct OpenedItem implements Owned {
pub:
	entity    Entity @[required]
	is_editor bool
}

pub struct OpenFilePoll implements Owned {
pub mut:
	items []OpenedItem
}

pub fn (mut result OpenFilePoll) release() { result.items = []OpenedItem{} }

pub fn (mut edit SettingsEdit) release() {
	edit.id.drop()
	edit.original_id = none
	edit.content = CustomAgentServerSettings{}
}

// Source-local choices, sorting, mutations, validation, UI callbacks and task
// continuations stay in this module. Only imported services cross this boundary.
pub interface Host {
mut:
	active_project(window &Entity) ?Entity
	project_agent_store(project &Entity) Entity
	external_agents(store &Entity) []AgentId
	agent_icon(store &Entity, id &AgentId) ?string
	agent_display_name(store &Entity, id &AgentId) ?string
	agent_source(store &Entity, id &AgentId) ?ExternalAgentSource
	unicode_lowercase(text string) string
	user_settings() ?SettingsFile
	global_fs() Entity
	update_settings_file(fs Entity, edit SettingsEdit)
	new_single_line_editor() Entity
	set_placeholder(editor &Entity, value string)
	set_text(editor &Entity, value string)
	editor_text(editor &Entity) string
	editor_focus(editor &Entity) Entity
	new_focus() Entity
	focus(focus &Entity)
	is_focused(focus &Entity) bool
	notify()
	push_dynamic_sub_page(page DynamicPage)
	pop_sub_page()
	activate(ignore_other_apps bool)
	activate_window(window WindowHandle) !
	dispatch_acp_registry(window WindowHandle)
	open_url(url string)
	log_error(message string)
	window_workspace(window WindowHandle) !Entity
	settings_file() string
	initial_user_settings_content() string
	create_and_open_local_file(workspace &NativeLease, path string, initial string) !Entity
	poll_open_file(task &Entity) !OpenFilePoll
	spawn_settings_entry(task AddSettingsEntryTask)
	editor_buffer_text(editor &NativeLease) string
	parse_user_settings(text string) !SettingsFile
	edits_for_update(text string, settings &SettingsFile) ![]BufferEdit
	edit_buffer(editor &NativeLease, edits []BufferEdit)
	singleton_snapshot(editor &NativeLease) ?BufferSnapshot
	select_ranges_newest(editor &NativeLease, ranges []BufferRange)
}
