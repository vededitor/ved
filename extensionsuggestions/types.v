module extensionsuggestions

import sync.arc

pub struct File implements IClone { pub: path string }
pub struct Language implements IClone { pub: name string plain_text bool }
pub struct Buffer {
pub:
	id u64
	file ?File
	language ?Language
	rope string
}

pub enum ItemKind { other editor }

// A singleton editor has exactly one stored buffer; other items have no entry.
pub struct Item {
pub:
	kind ItemKind
	buffer_count int
	buffers []arc.Arc[Buffer]
}

pub fn editor_item(buffer arc.Arc[Buffer]) Item {
	return Item{kind: .editor, buffer_count: 1, buffers: [buffer]}
}

pub fn multi_buffer_editor() Item { return Item{kind: .editor} }

pub struct Pane { pub: active_item Item }

pub struct AdditionalSuggestion implements IClone {
pub:
	extension_id string
	description string
	title string
	docs_url string
	install_message string
}

pub struct SuggestedExtension implements IClone {
pub:
	extension_id string
	file_name_or_extension string
}

pub struct NotificationId implements IClone {
pub:
	namespace string = 'ExtensionSuggestionNotification'
	extension_id string
}

pub struct Markdown {
pub:
	text string
}

pub enum BodyKind { plain markdown }

pub struct NotificationBody {
pub:
	kind BodyKind
	text string
	markdown []arc.Arc[Markdown]
}

pub struct NotificationContent {
pub:
	body NotificationBody
	title string
	more_info_message string
	more_info_url string
	primary_message string
	secondary_message string
}

pub interface NotificationBuilder {
	build() NotificationContent
}

pub struct ExtensionAction {
pub:
	extension_id arc.Arc[string]
	dismiss bool
}

pub enum SuggestionMenuAction { disable_suggestions }

pub struct Notification {
pub:
	id NotificationId
	content NotificationContent
	primary_icon string = 'Check'
	primary_icon_color string = 'Success'
	secondary_icon string = 'Close'
	secondary_icon_color string = 'Error'
	secondary_menu_entry string = 'Disable Suggestions'
	secondary_menu_action SuggestionMenuAction = .disable_suggestions
	primary ExtensionAction
	secondary ExtensionAction
}

pub struct Workspace {
pub:
	id u64
pub mut:
	panes []Pane
	notifications []Notification
}

pub struct ExtensionSettings implements IClone {
pub mut:
	suggest_extensions bool = true
	auto_install_extensions map[string]bool
}

pub struct ExtensionStore implements IClone {
pub mut:
	installed_extensions []string
	outstanding_operations []string
}

pub struct KvpValue implements IClone { pub: value ?string }
pub struct Window { pub: id u64 }
pub struct MarkdownStyle { pub: native_id u64 }
pub struct MarkdownElement {
pub:
	markdown arc.Arc[Markdown]
	style MarkdownStyle
	text_size_rem f32
}

pub enum ObserverKind { new_workspace language_detected item_added extensions_updated }
pub enum EventKind { language_detected item_added extensions_updated other }

pub struct Event {
pub:
	kind EventKind
	buffers []arc.Arc[Buffer]
	item Item
}

// The GPUI adapter retains this detached observer and invokes the supplied
// handlers with its live workspace/context. The handlers own no borrowed state.
pub struct Observer {
pub:
	kind ObserverKind
	workspace_id u64
	on_new_workspace fn (mut Workspace, bool, mut App) = observe_new_workspace
	on_event fn (mut Workspace, Event, mut App) = dispatch_event
}

// Native services own one adapter handle. Pending writes/settings tasks keep a
// real Arc owner, so cancellation and caller scope exit release it exactly once.
pub struct Services implements Drop {
pub:
	id u64
	release fn (u64) = missing_release
	register_observer fn (u64, Observer) ! = missing_register
	read_kvp fn (u64, &string) !KvpValue = missing_read
	write_kvp fn (u64, &string, &string) ! = missing_write
	workspace_ids fn (u64) []u64 = missing_workspaces
	dismiss_workspace fn (u64, u64, &NotificationId) ! = missing_dismiss
	additional_suggestion fn (u64, &string) ?AdditionalSuggestion = no_additional
	file_suggestion fn (u64, &string) ?SuggestedExtension = no_file_suggestion
	language_for_file fn (u64, &File, &string) bool = missing_language
	install_latest_extension fn (u64, arc.Arc[string]) ! = missing_install
	update_settings_file fn (u64, bool) ! = missing_settings
	markdown_style fn (u64, Window) MarkdownStyle = missing_markdown_style
	default_text_size_rem fn (u64) f32 = missing_text_size
}

pub fn (mut services Services) drop() {
	if services.id != 0 { services.release(services.id) }
}

pub fn new_services(services Services) arc.Arc[Services] { return arc.new(services) }

fn missing_release(id u64) { panic('native service release is not connected: ${id}') }
fn missing_register(id u64, observer Observer) ! { return error('GPUI observer registration is not connected') }
fn missing_read(id u64, key &string) !KvpValue { return error('KeyValueStore.read_kvp is not connected') }
fn missing_write(id u64, key &string, value &string) ! { return error('KeyValueStore.write_kvp is not connected') }
fn missing_workspaces(id u64) []u64 { panic('workspace store is not connected') }
fn missing_dismiss(id u64, workspace u64, key &NotificationId) ! { return error('workspace update is not connected') }
fn no_additional(id u64, language &string) ?AdditionalSuggestion { return none }
fn no_file_suggestion(id u64, path &string) ?SuggestedExtension { return none }
fn missing_language(id u64, file &File, rope &string) bool { panic('language registry is not connected') }
fn missing_install(id u64, extension arc.Arc[string]) ! { return error('extension installation is not connected') }
fn missing_settings(id u64, enabled bool) ! { return error('settings file update is not connected') }
fn missing_markdown_style(id u64, window Window) MarkdownStyle { panic('notification markdown style is not connected') }
fn missing_text_size(id u64) f32 { panic('default UI text size is not connected') }

pub struct WriteTask {
	services arc.Arc[Services]
	key string
	value string
}

pub struct SettingsTask { services arc.Arc[Services] }

pub struct App {
pub:
	services arc.Arc[Services]
pub mut:
	settings ExtensionSettings
	store ExtensionStore
	errors []string
	pending_writes []WriteTask
	pending_settings []SettingsTask
}

pub fn run_pending_writes(mut app App) {
	for app.pending_writes.len > 0 {
		task := app.pending_writes.pop_left()
		run_write_task(task) or { app.errors << err.msg() }
	}
}

pub fn run_pending_settings(mut app App) {
	for app.pending_settings.len > 0 {
		task := app.pending_settings.pop_left()
		run_settings_task(task) or { app.errors << err.msg() }
	}
}

pub fn run_write_task(task WriteTask) ! {
	services := task.services.get()
	services.write_kvp(services.id, &task.key, &task.value)!
}

pub fn run_settings_task(task SettingsTask) ! {
	services := task.services.get()
	services.update_settings_file(services.id, false)!
}
