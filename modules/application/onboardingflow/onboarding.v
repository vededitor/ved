module onboardingflow

import modules.application.onboardingbasics
import sync.arc

// Imports settings from Visual Studio Code.
pub struct ImportVsCodeSettings { pub: skip_prompt bool }
// Imports settings from Cursor editor.
pub struct ImportCursorSettings { pub: skip_prompt bool }
pub const first_open = 'first_open'
pub enum Action {
	// Finish the onboarding process.
	finish
	// Sign in while in the onboarding flow.
	sign_in
	// Open the user account in zed.dev while in the onboarding flow.
	open_account
	// Resets the welcome screen hints to their initial state.
	reset_hints
	open_onboarding
	show_welcome
	import_vscode
	import_cursor
	select_next
	select_previous
}
pub enum Plan { free pro trial business vip student }
pub enum Source { vscode cursor }
pub fn (source Source) label() string { return if source == .vscode { 'VS Code' } else { 'Cursor' } }
pub struct WorkspaceIdentity { pub: id u64 }
pub struct UserStoreIdentity { pub: id u64 }
pub struct AppStateIdentity { pub: id u64 }
pub struct FsIdentity { pub: id u64 }
fn no_release(_ u64) {}
pub struct Subscription implements Drop { pub: id u64 release fn (u64) = no_release }
fn (mut subscription Subscription) drop() { if subscription.id != 0 { subscription.release(subscription.id) } }

pub struct Initialization {
pub:
	actions []Action
	serializable_items []string
	initialize_base_keymap_picker bool
	observe_new_workspaces bool
}
pub fn initialize() Initialization {
	return Initialization{actions: [.open_onboarding, .show_welcome, .reset_hints, .import_vscode, .import_cursor] serializable_items: ['OnboardingPage', 'WelcomePage'] initialize_base_keymap_picker: true observe_new_workspaces: true}
}

pub interface AppBackend {
mut:
	telemetry(name string, agent_state string, installed []string)
	new_workspace(app_state &arc.Arc[AppStateIdentity]) !arc.Arc[WorkspaceIdentity]
	toggle_left_dock(workspace_id u64)
	add_center(workspace_id u64, page &Onboarding)
	focus(handle u64)
	notify()
	write_kvp(key string, value string)
	prefetch_fonts()
	subscribe_settings() Subscription
	new_focus_handle() u64
	sign_in_with_optional_connect(connect bool) !
	notify_workspace_error(workspace_id u64, message string)
	account_url() string
	open_url(url string)
	focus_next()
	focus_previous()
}

pub struct Onboarding {
pub:
	workspace arc.Weak[WorkspaceIdentity]
	focus u64
	user_store arc.Arc[UserStoreIdentity]
	settings_subscription Subscription
pub mut:
	scroll_offset f32
}

pub struct OpenedOnboarding {
pub:
	workspace arc.Arc[WorkspaceIdentity]
	page Onboarding
}

pub fn show_onboarding_view(app_state arc.Arc[AppStateIdentity], user_store arc.Arc[UserStoreIdentity], status onboardingbasics.ClientStatus, plan ?Plan, installed &map[string]bool, mut backend AppBackend) !OpenedOnboarding {
	backend.telemetry('Onboarding Page Opened', '', []string{})
	workspace := backend.new_workspace(&app_state)!
	backend.toggle_left_dock(workspace.get().id)
	page := new_onboarding(&workspace, user_store, status, plan, installed, mut backend)
	backend.add_center(workspace.get().id, &page)
	backend.focus(page.focus_handle())
	backend.notify()
	backend.write_kvp(first_open, 'false')
	return OpenedOnboarding{workspace: workspace page: page}
}

pub fn new_onboarding(workspace &arc.Arc[WorkspaceIdentity], user_store arc.Arc[UserStoreIdentity], status onboardingbasics.ClientStatus, plan ?Plan, installed &map[string]bool, mut backend AppBackend) Onboarding {
	state := if status in [.signed_out, .authentication_error, .connection_error] { 'signed_out' } else if status == .signing_in { 'signing_in' } else { (plan or { Plan.free }).str() }
	mut agents := []string{}
	for id in onboardingbasics.featured_agent_ids { if id in *installed { agents << id } }
	backend.telemetry('Welcome Agent Setup Viewed', state, agents)
	backend.prefetch_fonts()
	return Onboarding{workspace: workspace.downgrade() focus: backend.new_focus_handle() user_store: user_store settings_subscription: backend.subscribe_settings()}
}

pub fn (page &Onboarding) fonts_prefetched(mut backend AppBackend) { backend.notify() }
pub fn (page &Onboarding) settings_changed(mut backend AppBackend) { backend.notify() }
pub fn on_finish(mut pane Pane, welcome_id u64, mut backend AppBackend) {
	backend.telemetry('Finish Setup', '', []string{})
	go_to_welcome_page(mut pane, welcome_id)
}
pub fn (page &Onboarding) handle_sign_in(mut backend AppBackend) { sign_in_page(page, mut backend) }

fn sign_in_page(page &Onboarding, mut backend AppBackend) {
	backend.sign_in_with_optional_connect(true) or {
		if workspace := page.workspace.upgrade() { backend.notify_workspace_error(workspace.get().id, err.msg()) }
	}
}

pub fn handle_open_account(mut backend AppBackend) { backend.open_url(backend.account_url()) }
pub fn (page &Onboarding) render_page(context &onboardingbasics.Context) onboardingbasics.Node { return onboardingbasics.render_basics_page(context) }

// The pinned header and the scrolling body share this so they stay aligned.
pub struct ContentColumn {
pub:
	minimum_width f32
	maximum_width f32 = 780
	full_width bool = true
	auto_horizontal_margin bool = true
	horizontal_padding f32 = 48
}
pub fn content_column() ContentColumn { return ContentColumn{} }
pub struct OnboardingView {
pub:
	column ContentColumn
	key_context []string
	image_cache string
	background string
	header_title string
	header_subtitle string
	header_style string
	finish_label string
	finish_width f32
	finish_action Action
	body_id string
	body_style string
	scroll_offset f32
	page onboardingbasics.Node
}
pub fn (page &Onboarding) render(context &onboardingbasics.Context) OnboardingView {
	return OnboardingView{column: content_column() key_context: ['Onboarding', 'menu']
		image_cache: 'onboarding-page:retain-all' background: 'editor_background'
		header_title: 'Welcome to Zed' header_subtitle: "The editor for what's next"
		header_style: 'pinned pt-48 gap-6 ZedLogo-square-2.5rem small-headline muted-small-italic-subtitle horizontal-divider-border-variant'
		finish_label: 'Finish Setup' finish_width: 200 finish_action: .finish
		body_id: 'page-content' body_style: 'relative flex-1 min-height-0 full-width vertical-scrollbar full-size overflow-y-scroll column-pt-24-pb-48'
		scroll_offset: page.scroll_offset page: page.render_page(context)}
}
pub fn (page &Onboarding) focus_handle() u64 { return page.focus }
pub fn (page &Onboarding) tab_content_text() string { return 'Onboarding' }
pub fn (page &Onboarding) telemetry_event_text() ?string { return 'Onboarding Page Opened' }
pub fn (page &Onboarding) show_toolbar() bool { return false }
pub fn (page &Onboarding) can_split() bool { return true }
pub fn (page &Onboarding) clone_on_split(mut backend AppBackend) Onboarding {
	return Onboarding{workspace: page.workspace.clone() user_store: page.user_store.clone() focus: backend.new_focus_handle() settings_subscription: backend.subscribe_settings()}
}
pub fn to_item_events(event int, emit fn (int)) { emit(event) }
pub fn (page &Onboarding) move_focus(next bool, mut backend AppBackend) { if next { backend.focus_next() } else { backend.focus_previous() }; backend.notify() }

pub enum ItemKind { onboarding welcome other }
pub struct PaneItem { pub: id u64 kind ItemKind }
pub struct Pane { pub mut: items []PaneItem active_id u64 hints_count int }
pub fn open_page(mut pane Pane, kind ItemKind, new_id u64) {
	for item in pane.items { if item.kind == kind { pane.active_id = item.id; return } }
	pane.items << PaneItem{id: new_id kind: kind}
	pane.active_id = new_id
}
pub fn reset_hints(mut pane Pane) { pane.hints_count = 0 }
pub fn go_to_welcome_page(mut pane Pane, welcome_id u64) {
	mut onboarding_index := -1
	mut onboarding_id := u64(0)
	for i, item in pane.items { if item.kind == .onboarding { onboarding_index = i; onboarding_id = item.id; break } }
	if onboarding_index < 0 { return }
	// Get the index here to get around the borrow checker
	mut existing_welcome := -1
	for i, item in pane.items { if item.kind == .welcome { existing_welcome = i; break } }
	if existing_welcome >= 0 { pane.active_id = pane.items[existing_welcome].id } else {
		pane.items.insert(onboarding_index, PaneItem{id: welcome_id kind: .welcome})
		pane.active_id = welcome_id
	}
	for i, item in pane.items { if item.id == onboarding_id { pane.items.delete(i); break } }
}

pub struct ImportedSettings { pub: source Source path string contents string }
pub struct Toast { pub: message string icon string color string dismiss_button bool = true action string }
pub interface ImportBackend {
mut:
	load_user_settings(source Source, fs arc.Arc[FsIdentity]) !ImportedSettings
	log_error(message string)
	prompt_info(message string)
	confirm_import(message string) ?int
	context_available() bool
	import_settings(fs arc.Arc[FsIdentity], settings ImportedSettings) !
	log_info(message string)
	toast(workspace_id u64, toast Toast)
}

pub fn handle_import_vscode_settings(workspace arc.Weak[WorkspaceIdentity], source Source, skip_prompt bool, fs arc.Arc[FsIdentity], mut globals Globals, mut backend ImportBackend) {
	settings := backend.load_user_settings(source, fs.clone()) or {
		backend.log_error(err.msg())
		backend.prompt_info('Could not find or load a ${source.label()} settings file')
		return
	}
	if !skip_prompt {
		path := truncate_front(&settings.path, 128)
		answer := backend.confirm_import('Importing ${settings.source.label()} settings may overwrite your existing settings. Will import settings from ${path}') or { return }
		if answer != 0 { return }
	}
	if !backend.context_available() { return }
	backend.log_info('Imported ${settings.source.label()} settings from ${settings.path}')
	mut success := true
	backend.import_settings(fs, settings) or { success = false }
	strong := workspace.upgrade() or { return }
	if success {
		mut state := global(&globals)
		match source { .vscode { state.vscode = true } .cursor { state.cursor = true } }
		globals.import_state = state
		backend.toast(strong.get().id, Toast{message: 'Your ${source.label()} settings were successfully imported.' icon: 'Check' color: 'Success'})
	} else {
		backend.toast(strong.get().id, Toast{message: 'Failed to import settings. See log for details' icon: 'Close' color: 'Error' action: 'Open Log'})
	}
}

fn truncate_front(text &string, max_chars int) string {
	chars := text.runes()
	if chars.len <= max_chars { return text.clone() }
	return '…' + chars[chars.len - max_chars..].string()
}
pub struct SettingsImportState { pub mut: cursor bool vscode bool }
pub struct Globals { pub mut: import_state ?SettingsImportState }
pub fn global(globals &Globals) SettingsImportState { return globals.import_state or { SettingsImportState{} } }
pub fn update[R](mut globals Globals, updater fn (mut SettingsImportState) R) R {
	mut state := global(&globals)
	result := updater(mut state)
	globals.import_state = state
	return result
}

pub const migrations = [
	'CREATE TABLE onboarding_pages (workspace_id INTEGER, item_id INTEGER UNIQUE, page_number INTEGER, PRIMARY KEY(workspace_id, item_id), FOREIGN KEY(workspace_id) REFERENCES workspaces(workspace_id) ON DELETE CASCADE) STRICT;',
	'CREATE TABLE onboarding_pages_2 (workspace_id INTEGER, item_id INTEGER UNIQUE, PRIMARY KEY(workspace_id, item_id), FOREIGN KEY(workspace_id) REFERENCES workspaces(workspace_id) ON DELETE CASCADE) STRICT; INSERT INTO onboarding_pages_2 SELECT workspace_id, item_id FROM onboarding_pages; DROP TABLE onboarding_pages; ALTER TABLE onboarding_pages_2 RENAME TO onboarding_pages;',
]!

pub struct PageLookup { pub: found bool item_id i64 }
pub interface Database {
mut:
	execute(statement string, parameters []i64) !
	query_item(statement string, parameters []i64) !PageLookup
	delete_unloaded(table string, workspace_id i64, alive_items []i64) !
}
pub fn serialized_item_kind() string { return 'OnboardingPage' }
pub fn cleanup(workspace_id i64, alive_items []i64, mut database Database) ! { database.delete_unloaded('onboarding_pages', workspace_id, alive_items)! }
pub fn deserialize(workspace &arc.Weak[WorkspaceIdentity], workspace_id i64, item_id i64, user_store arc.Arc[UserStoreIdentity], status onboardingbasics.ClientStatus, plan ?Plan, installed &map[string]bool, mut database Database, mut backend AppBackend) !Onboarding {
	lookup := get_onboarding_page(item_id, workspace_id, mut database)!
	if !lookup.found { return error('No onboarding page to deserialize') }
	strong := workspace.upgrade() or { return error('workspace gone') }
	return new_onboarding(&strong, user_store, status, plan, installed, mut backend)
}
pub fn (page &Onboarding) serialize(workspace_id ?i64, item_id i64, mut database Database) !bool {
	id := workspace_id or { return false }
	save_onboarding_page(item_id, id, mut database)!
	return true
}
pub enum ItemEvent { update_tab other }
pub fn (page &Onboarding) should_serialize(event ItemEvent) bool { return event == .update_tab }
pub fn save_onboarding_page(item_id i64, workspace_id i64, mut database Database) ! { database.execute('INSERT OR REPLACE INTO onboarding_pages(item_id, workspace_id) VALUES (?, ?)', [item_id, workspace_id])! }
pub fn get_onboarding_page(item_id i64, workspace_id i64, mut database Database) !PageLookup { return database.query_item('SELECT item_id FROM onboarding_pages WHERE item_id = ? AND workspace_id = ?', [item_id, workspace_id]) }
