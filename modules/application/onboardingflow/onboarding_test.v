module onboardingflow

import modules.application.onboardingbasics
import sync.arc

struct Host {
mut:
	events []string
	agent_states []string
	installed []string
	focus u64
	next_focus u64 = 10
	notifications int
	font_requests int
	left_toggled bool
	center_added bool
	first_open_written bool
	sign_in_fails bool
	workspace_errors []string
	url string
	focus_delta int
	load_fails bool
	confirm ?int = 0
	available bool = true
	import_fails bool
	imports int
	prompt string
	path string = '/settings.json'
	toasts []Toast
	db_found bool = true
	db_sql string
	db_args []i64
	deleted_table string
	deleted_items []i64
}
fn (mut h Host) telemetry(name string, state string, installed []string) { h.events << name; h.agent_states << state; h.installed = installed }
fn (mut h Host) new_workspace(_ &arc.Arc[AppStateIdentity]) !arc.Arc[WorkspaceIdentity] { return arc.new(WorkspaceIdentity{id: 1}) }
fn (mut h Host) toggle_left_dock(_ u64) { h.left_toggled = true }
fn (mut h Host) add_center(_ u64, _ &Onboarding) { h.center_added = true }
fn (mut h Host) focus(handle u64) { h.focus = handle }
fn (mut h Host) notify() { h.notifications++ }
fn (mut h Host) write_kvp(key string, value string) { h.first_open_written = key == first_open && value == 'false' }
fn (mut h Host) prefetch_fonts() { h.font_requests++ }
fn (mut h Host) subscribe_settings() Subscription { return Subscription{id: 9} }
fn (mut h Host) new_focus_handle() u64 { h.next_focus++; return h.next_focus }
fn (mut h Host) sign_in_with_optional_connect(connect bool) ! { assert connect; if h.sign_in_fails { return error('auth failed') } }
fn (mut h Host) notify_workspace_error(_ u64, message string) { h.workspace_errors << message }
fn (mut h Host) account_url() string { return 'https://zed.dev/account' }
fn (mut h Host) open_url(url string) { h.url = url }
fn (mut h Host) focus_next() { h.focus_delta++ }
fn (mut h Host) focus_previous() { h.focus_delta-- }
fn (mut h Host) load_user_settings(source Source, _ arc.Arc[FsIdentity]) !ImportedSettings { if h.load_fails { return error('not found') }; return ImportedSettings{source: source path: h.path.clone() contents: '{}'} }
fn (mut h Host) log_error(_ string) {}
fn (mut h Host) prompt_info(message string) { h.prompt = message }
fn (mut h Host) confirm_import(message string) ?int { h.prompt = message; return h.confirm }
fn (mut h Host) context_available() bool { return h.available }
fn (mut h Host) import_settings(_ arc.Arc[FsIdentity], _ ImportedSettings) ! { h.imports++; if h.import_fails { return error('import failure') } }
fn (mut h Host) log_info(_ string) {}
fn (mut h Host) toast(_ u64, toast Toast) { h.toasts << toast }
fn (mut h Host) execute(statement string, parameters []i64) ! { h.db_sql = statement; h.db_args = parameters }
fn (mut h Host) query_item(statement string, parameters []i64) !PageLookup { h.db_sql = statement; h.db_args = parameters; return PageLookup{found: h.db_found item_id: 42} }
fn (mut h Host) delete_unloaded(table string, _ i64, items []i64) ! { h.deleted_table = table; h.deleted_items = items }

fn test_init_open_view_agent_state_and_split_ownership() {
	initialization := initialize()
	assert initialization.serializable_items == ['OnboardingPage', 'WelcomePage']
	assert initialization.initialize_base_keymap_picker
	mut host := Host{}
	installed := {'cursor': true, 'codex-acp': true, 'unknown': true}
	opened := show_onboarding_view(arc.new(AppStateIdentity{id: 1}), arc.new(UserStoreIdentity{id: 2}), .signed_in, Plan.business, &installed, mut host) or { panic(err) }
	assert host.left_toggled && host.center_added && host.first_open_written
	assert host.agent_states[1] == 'business'
	assert host.installed == ['codex-acp', 'cursor']
	assert opened.page.focus_handle() == host.focus
	split := opened.page.clone_on_split(mut host)
	assert split.focus_handle() != opened.page.focus_handle()
	assert opened.page.user_store.strong_count() == 2
	assert host.font_requests == 1
	assert split.workspace.upgrade() != none
}

fn test_welcome_replaces_onboarding_in_place_or_activates_existing() {
	mut pane := Pane{items: [PaneItem{id: 1 kind: .other}, PaneItem{id: 2 kind: .onboarding}, PaneItem{id: 3 kind: .other}]}
	go_to_welcome_page(mut pane, 9)
	assert pane.items[1] == PaneItem{id: 9 kind: .welcome}
	assert pane.items.len == 3 && pane.active_id == 9
	open_page(mut pane, .onboarding, 10)
	go_to_welcome_page(mut pane, 11)
	assert pane.items.len == 3 && pane.active_id == 9
	go_to_welcome_page(mut pane, 12)
	assert pane.items.len == 3
	pane.hints_count = 8
	reset_hints(mut pane)
	assert pane.hints_count == 0
}

fn test_import_load_error_and_cancel_do_not_mutate_settings() {
	workspace := arc.new(WorkspaceIdentity{id: 1})
	mut globals := Globals{}
	mut host := Host{load_fails: true}
	handle_import_vscode_settings(workspace.downgrade(), .vscode, false, arc.new(FsIdentity{id: 2}), mut globals, mut host)
	assert host.prompt.contains('Could not find or load a VS Code settings file')
	assert host.imports == 0 && !global(&globals).vscode
	host.load_fails = false
	host.confirm = 1
	handle_import_vscode_settings(workspace.downgrade(), .vscode, false, arc.new(FsIdentity{id: 2}), mut globals, mut host)
	assert host.imports == 0 && host.prompt.contains('may overwrite')
}

fn test_import_success_failure_and_skip_confirmation() {
	workspace := arc.new(WorkspaceIdentity{id: 1})
	mut globals := Globals{}
	mut host := Host{confirm: none}
	handle_import_vscode_settings(workspace.downgrade(), .cursor, true, arc.new(FsIdentity{id: 2}), mut globals, mut host)
	assert global(&globals).cursor && !global(&globals).vscode
	assert host.toasts[0].icon == 'Check' && host.toasts[0].message.contains('Cursor')
	host.import_fails = true
	handle_import_vscode_settings(workspace.downgrade(), .vscode, true, arc.new(FsIdentity{id: 2}), mut globals, mut host)
	assert !global(&globals).vscode && host.toasts[1].action == 'Open Log'
}

fn expired_workspace() arc.Weak[WorkspaceIdentity] {
	workspace := arc.new(WorkspaceIdentity{id: 1})
	return workspace.downgrade()
}

fn test_closed_workspace_cannot_receive_import_toasts_or_global_success_state() {
	mut globals := Globals{}
	mut host := Host{}
	handle_import_vscode_settings(expired_workspace(), .vscode, true, arc.new(FsIdentity{id: 2}), mut globals, mut host)
	assert host.imports == 1 && host.toasts.len == 0 && !global(&globals).vscode
	host.available = false
	handle_import_vscode_settings(expired_workspace(), .vscode, true, arc.new(FsIdentity{id: 2}), mut globals, mut host)
	assert host.imports == 1
}

fn test_import_prompt_keeps_unicode_path_suffix_and_global_update_returns_value() {
	workspace := arc.new(WorkspaceIdentity{id: 1})
	mut globals := Globals{}
	mut host := Host{path: 'é'.repeat(150) confirm: 1}
	handle_import_vscode_settings(workspace.downgrade(), .vscode, false, arc.new(FsIdentity{id: 2}), mut globals, mut host)
	assert host.prompt.ends_with('…' + 'é'.repeat(128))
	value := update[int](mut globals, fn (mut state SettingsImportState) int { state.vscode = true; return 7 })
	assert value == 7 && global(&globals).vscode
}

fn test_persistence_statements_migrations_and_missing_row_errors() {
	mut host := Host{}
	save_onboarding_page(42, 5, mut host) or { panic(err) }
	assert host.db_sql == 'INSERT OR REPLACE INTO onboarding_pages(item_id, workspace_id) VALUES (?, ?)'
	assert host.db_args == [i64(42), 5]
	lookup := get_onboarding_page(42, 5, mut host) or { panic(err) }
	assert lookup.found && lookup.item_id == 42
	cleanup(5, [i64(42)], mut host) or { panic(err) }
	assert host.deleted_table == 'onboarding_pages' && host.deleted_items == [i64(42)]
	assert migrations[0].contains('page_number INTEGER')
	assert migrations[1].contains('INSERT INTO onboarding_pages_2 SELECT workspace_id, item_id')
	mut missing_db := Host{db_found: false}
	weak := expired_workspace()
	installed := map[string]bool{}
	mut missing := false
	_ := deserialize(&weak, 5, 42, arc.new(UserStoreIdentity{id: 2}), .signed_in, none, &installed, mut missing_db, mut host) or {
		missing = err.msg() == 'No onboarding page to deserialize'
		Onboarding{workspace: weak.clone() focus: 0 user_store: arc.new(UserStoreIdentity{id: 2}) settings_subscription: Subscription{}}
	}
	assert missing
}

fn test_page_metadata_render_and_signin_errors_use_weak_workspace() {
	workspace := arc.new(WorkspaceIdentity{id: 1})
	mut host := Host{sign_in_fails: true}
	installed := map[string]bool{}
	page := new_onboarding(&workspace, arc.new(UserStoreIdentity{id: 2}), .signed_out, none, &installed, mut host)
	page.handle_sign_in(mut host)
	assert host.workspace_errors == ['auth failed']
	assert page.can_split() && !page.show_toolbar() && page.tab_content_text() == 'Onboarding'
	assert page.should_serialize(.update_tab) && !page.should_serialize(.other)
	assert !(page.serialize(none, 1, mut host) or { panic(err) })
	view := page.render(&onboardingbasics.Context{})
	assert view.column.maximum_width == 780 && view.page.children.len == 8
	page.move_focus(true, mut host)
	assert host.focus_delta == 1
	handle_open_account(mut host)
	assert host.url == 'https://zed.dev/account'
}
