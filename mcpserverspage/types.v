module mcpserverspage

import sync.arc

@[noinit]
pub struct Resource implements Drop {
pub:
	id      u64
	release fn (u64) @[required]
}

@[markused]
pub fn (mut value Resource) drop() { value.release(value.id) }

pub fn resource(id u64, release fn (u64)) arc.Arc[Resource] {
	return arc.new(Resource{ id: id, release: release })
}

// === Custom (Stdio/HTTP) MCP server add/edit form ===
/// Local server launched via stdin/stdout.
/// Remote server connected over HTTP.
/// Editor-backed state for the custom MCP server add/edit form.
/// `Some` when editing an existing server (used to remove the old entry on rename).
/// Plain (editor-free) snapshot of the form's contents, so the validation /
/// build logic can be exercised without a GPUI context.
pub enum McpTransport {
	stdio
	http
}

pub enum McpKvKind {
	env
	header
}

pub enum SettingsKind {
	stdio
	http
	extension
}

pub enum StatusKind {
	starting
	running
	stopped
	error
	auth_required
	client_secret_required
	authenticating
}

pub enum ToggleState {
	unselected
	indeterminate
	selected
}

pub struct ServerStatus implements IClone {
pub:
	kind    StatusKind
	message string
}

pub struct OAuthSettings implements IClone {
pub:
	client_id     string
	client_secret ?string
}

pub struct ServerCommand implements IClone {
pub:
	path    string
	args    []string
	env     ?map[string]string
	timeout ?u64
}

pub struct ServerSettings implements IClone {
pub mut:
	kind               SettingsKind
	enabled            bool = true
	remote             bool
	command            ServerCommand
	url                string
	headers            map[string]string
	timeout            ?u64
	oauth              ?OAuthSettings
	extension_settings string = '{}'
}

pub struct ExistingSettings implements IClone {
pub:
	id       string
	settings ServerSettings
}

pub struct ServerInfo implements IClone {
pub:
	status                ?ServerStatus
	enabled               bool
	extension_provided    bool
	configuration_present bool
	runtime_http          bool
	static_auth_header    bool
	settings              ?ServerSettings
}

pub struct ExtensionManifest {
pub:
	name             string
	context_servers  []string
	themes           []string
	icon_themes      []string
	languages        []string
	grammars         []string
	language_servers []string
	slash_commands   []string
	snippets         ?string
	debug_locators   []string
}

pub struct ExtensionMatch implements Drop {
pub mut:
	id       arc.Arc[string]
	manifest arc.Arc[ExtensionManifest]
}

@[markused]
pub fn (mut entry ExtensionMatch) drop() {
	entry.id.drop()
	entry.manifest.drop()
}

pub struct KeyValueRow implements Drop {
pub mut:
	key   arc.Arc[Resource]
	value arc.Arc[Resource]
}

@[markused]
pub fn (mut row KeyValueRow) drop() {
	row.key.drop()
	row.value.drop()
}

pub struct McpServerForm implements Drop {
pub mut:
	transport       McpTransport
	original_id     ?string
	name            arc.Arc[Resource]
	command         arc.Arc[Resource]
	args            arc.Arc[Resource]
	url             arc.Arc[Resource]
	timeout         arc.Arc[Resource]
	oauth_client_id arc.Arc[Resource]
	env             []KeyValueRow
	headers         []KeyValueRow
	error_message   ?string
}

@[markused]
pub fn (mut form McpServerForm) drop() {
	form.name.drop()
	form.command.drop()
	form.args.drop()
	form.url.drop()
	form.timeout.drop()
	form.oauth_client_id.drop()
	form.env = []KeyValueRow{}
	form.headers = []KeyValueRow{}
	form.original_id = none
	form.error_message = none
}

pub struct SettingsWindow implements Drop {
pub mut:
	identity         arc.Arc[Resource]
	add_server_focus arc.Arc[Resource]
	original_window  ?u64
	forms            []McpServerForm
}

@[markused]
pub fn (mut window SettingsWindow) drop() {
	window.forms = []McpServerForm{}
	window.identity.drop()
	window.add_server_focus.drop()
}

pub struct Pair implements IClone {
pub:
	key   string
	value string
}

pub struct McpServerFormValues implements IClone {
pub:
	transport       McpTransport
	original_id     ?string
	name            string
	command         string
	args            string
	url             string
	timeout         string
	oauth_client_id string
	env             []Pair
	headers         []Pair
}

pub struct BuiltSettings {
pub:
	id          string
	original_id ?string
	content     ServerSettings
}

pub enum WriteKind {
	save
	remove
	set_enabled
	timeout
}

// Owns the Rust settings-file callback and its captured filesystem identity.
// The native settings writer invokes apply against the project settings map.
pub struct SettingsWrite implements Drop {
pub mut:
	fs          arc.Arc[Resource]
	kind        WriteKind
	id          string
	original_id ?string
	content     []ServerSettings
	enabled     bool
	timeout     ?u64
}

@[markused]
pub fn (mut write SettingsWrite) drop() {
	write.fs.drop()
	write.id = ''.to_owned()
	write.original_id = none
	write.content = []ServerSettings{}
}

pub struct ProjectSettings {
pub mut:
	servers                map[string]ServerSettings
	context_server_timeout ?u64
}

pub fn (mut write SettingsWrite) apply(mut project ProjectSettings) {
	match write.kind {
		.remove { project.servers.delete(write.id) }
		.set_enabled {
			if write.id in project.servers {
				project.servers[write.id].enabled = write.enabled
			} else {
				project.servers[write.id.clone()] = ServerSettings{ kind: .extension, enabled: write.enabled, remote: false, extension_settings: '{}' }
			}
		}
		.timeout { project.context_server_timeout = write.timeout }
		.save {
			if original := write.original_id {
				if original != write.id { project.servers.delete(original) }
			}
			assert write.content.len == 1, 'Settings writes are invoked once.'
			project.servers[write.id.clone()] = write.content.pop()
		}
	}
}

// Native GPUI consumes this complete tree. Owners keep entities, focus handles,
// and callback captures alive; weak windows preserve listener lifetimes.
pub struct Element implements Drop {
pub mut:
	kind            string
	id              string
	text            string
	description     string
	attrs           []string
	children        []Element
	owners          []arc.Arc[Resource]
	windows         []arc.Weak[Resource]
	action          string
	server_id       string
	settings        []ServerSettings
	flag            bool
	disabled        bool
	kv_kind         McpKvKind
	row_index       int
	transport       McpTransport
	original_window ?u64
}

@[markused]
pub fn (mut element Element) drop() {
	element.children = []Element{}
	element.owners = []arc.Arc[Resource]{}
	element.windows = []arc.Weak[Resource]{}
	element.settings = []ServerSettings{}
	element.kind = ''.to_owned()
	element.id = ''.to_owned()
	element.text = ''.to_owned()
	element.description = ''.to_owned()
	element.attrs = []string{}
	element.action = ''.to_owned()
	element.server_id = ''.to_owned()
}

// Required missing-module adapters. Returned operations own native work and
// release/cancel it on final Drop. The scheduler consumes callbacks and owners.
pub interface Host {
mut:
	active_project(window &Resource) []arc.Arc[Resource]
	context_server_store(project &Resource) arc.Arc[Resource]
	server_ids(store &Resource) []string
	server_info(store &Resource, id &string) ServerInfo
	installed_extensions() []ExtensionMatch
	new_editor(placeholder string, initial ?string) arc.Arc[Resource]
	editor_text(editor &Resource) string
	validate_url(url &string) !
	is_focused(focus &Resource) bool
	push_subpage(window &Resource, title string, parent string, path string, scroll bool, render_id string)
	pop_subpage(window &Resource)
	notify(window_id u64)
	fs() arc.Arc[Resource]
	schedule_settings_write(write SettingsWrite)
	stop_server(store &Resource, id &string) !
	get_server(store &Resource, id &string) []arc.Arc[Resource]
	start_server(store &Resource, server arc.Arc[Resource])
	logout_server(store &Resource, id &string) !
	authenticate_server(store &Resource, id &string) !
	begin_uninstall(extension_id arc.Arc[string]) arc.Arc[Resource]
	detach_operation(operation arc.Arc[Resource])
	activate_application(ignore_other_apps bool)
	activate_window(window_id u64) !
	show_context_server_extensions(window_id u64) !
	log_error(message string)
}
