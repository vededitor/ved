// SPDX-License-Identifier: GPL-3.0-or-later
module welcomepage

import sync.arc
import modules.foundation.utilpaths
import strconv

$if !ownership ? {
	$compile_error('welcomepage requires V -ownership')
}

pub struct OpenRecentProject implements Copy {
pub:
	index u64
}

/// Show the Zed welcome screen
pub struct ShowWelcome {}

pub fn (action OpenRecentProject) to_json() string { return action.index.str() }

pub fn open_recent_project_from_json(text &string) !OpenRecentProject {
	value := text.trim(' \t\r\n')
	if value.len == 0 || (value.len > 1 && value[0] == 48) {
		return error('expected an unsigned integer')
	}
	for byte in value.bytes() {
		if byte < 48 || byte > 57 { return error('expected an unsigned integer') }
	}
	return OpenRecentProject{ index: strconv.parse_uint(value, 10, 64)! }
}

pub enum ActionKind {
	new_file
	open_default
	clone_repository
	command_palette
	open_settings
	open_keymap
	extensions
	open_recent_project
	toggle_sidebar
	toggle_agent
	open_onboarding
	open_recent
}

pub struct Action implements Owned, IClone {
pub:
	kind            ActionKind
	index           u64
	category_filter ?string
	extension_id    ?string
}

pub struct FocusToken {
pub:
	id u64
}

pub struct PageToken {
pub:
	id u64
}

pub struct Project {
pub:
	id u64
}

pub struct FileSystem implements Owned, Drop {
pub:
	id      u64
	release fn (u64) = no_release
}

fn no_release(_ u64) {}

pub fn (mut filesystem FileSystem) drop() { filesystem.release(filesystem.id) }

pub struct Workspace implements Owned {
pub:
	id          u64
	database_id ?i64
	filesystem  arc.Arc[FileSystem]
}

pub struct PathList implements Owned, IClone {
pub:
	paths []utilpaths.Path
}

pub fn path_list(paths []string, style utilpaths.PathStyle) PathList {
	mut values := paths.clone()
	drop_owned(paths)
	values.sort()
	mut result := []utilpaths.Path{}
	for value in values { result << utilpaths.path(value.clone(), style) }
	drop_owned(values)
	return PathList{ paths: result }
}

pub enum Location {
	local
	remote
}

pub struct RecentWorkspace implements Owned, IClone {
pub:
	location       Location
	paths          PathList
	identity_paths PathList
}

pub enum DefaultOpenBehavior {
	existing_window
	new_window
}

pub enum OpenMode {
	activate
	new_window
}

pub struct OpenRequest implements Owned {
pub:
	workspace_id u64
	mode         OpenMode
	paths        []utilpaths.Path
}

pub struct Dispatch implements Owned {
pub:
	focus_id u64
	action   Action
	window   bool
}

pub struct Runtime {
pub:
	ai_enabled            bool
	default_open_behavior DefaultOpenBehavior
pub mut:
	recent_tasks    []RecentTask
	focus_observers []arc.Weak[PageToken]
	notifications   int
	focus_next      int
	focus_previous  int
	dispatches      []Dispatch
	open_requests   []OpenRequest
	logs            []string
}

pub const welcome_pages_domain = 'WelcomePagesDb'
pub const welcome_pages_dependencies = ['WorkspaceDb']
pub const welcome_pages_migration = 'CREATE TABLE welcome_pages (workspace_id INTEGER, item_id INTEGER UNIQUE, is_open INTEGER DEFAULT FALSE, PRIMARY KEY(workspace_id, item_id), FOREIGN KEY(workspace_id) REFERENCES workspaces(workspace_id) ON DELETE CASCADE) STRICT;'
pub const save_welcome_page_sql = 'INSERT OR REPLACE INTO welcome_pages(item_id, workspace_id, is_open)\nVALUES (?, ?, ?)'
pub const get_welcome_page_sql = 'SELECT is_open\nFROM welcome_pages\nWHERE item_id = ? AND workspace_id = ?'

pub struct Database implements Owned, Drop {
pub:
	id              u64
	recent          fn (u64, &FileSystem) ![]RecentWorkspace = missing_recent
	execute         fn (u64, &string, u64, i64, bool) !      = missing_execute
	query_bool      fn (u64, &string, u64, i64) !bool        = missing_query
	delete_unloaded fn (u64, &[]u64, i64, &string) !         = missing_cleanup
	release         fn (u64) = no_release
}

fn missing_recent(_ u64, _ &FileSystem) ![]RecentWorkspace {
	return error('WorkspaceDb recent_project_workspaces adapter unavailable')
}

fn missing_execute(_ u64, _ &string, _ u64, _ i64, _ bool) ! {
	return error('WelcomePagesDb execute adapter unavailable')
}

fn missing_query(_ u64, _ &string, _ u64, _ i64) !bool {
	return error('WelcomePagesDb query adapter unavailable')
}

fn missing_cleanup(_ u64, _ &[]u64, _ i64, _ &string) ! {
	return error('delete_unloaded_items adapter unavailable')
}

pub fn (mut database Database) drop() { database.release(database.id) }

pub struct SectionHeader implements Owned {
pub:
	title string
}

pub fn new_section_header(title string) SectionHeader { return SectionHeader{ title: title } }

pub struct HeaderView implements Owned {
pub:
	title  string
	styles []string = ['h_flex', 'px_1', 'mb_2', 'gap_2', 'label:buffer_font.Muted.XSmall',
		'divider:horizontal.BorderVariant']
}

pub fn (header SectionHeader) render() HeaderView {
	view := HeaderView{ title: ascii_upper(&header.title) }
	drop_owned(header)
	return view
}

fn ascii_upper(text &string) string {
	mut bytes := text.bytes()
	for i in 0 .. bytes.len { if bytes[i] >= 97 && bytes[i] <= 122 { bytes[i] -= 32 } }
	result := bytes.bytestr()
	return result
}

pub struct SectionButton implements Owned {
	label     string
	icon      string
	action    Action
	tab_index int
	focus     arc.Arc[FocusToken]
}

pub fn new_section_button(label string, icon string, action &Action, tab_index int, focus arc.Arc[FocusToken]) SectionButton {
	return SectionButton{ label: label, icon: icon, action: action.clone(), tab_index: tab_index, focus: focus }
}

pub struct ButtonView implements Owned {
	focus arc.Arc[FocusToken]
pub:
	id             string
	label          string
	icon           string
	action         Action
	tab_index      int
	key_binding_px f32      = 12
	styles         []string = ['ButtonLike', 'full_width', 'Medium',
		'h_flex.w_full.min_w_0.gap_2.justify_between', 'content:h_flex.min_w_0.gap_2',
		'icon:Muted.Small', 'label:truncate']
}

pub fn (button SectionButton) render() ButtonView {
	view := render_section_button(&button)
	drop_owned(button)
	return view
}

fn render_section_button(button &SectionButton) ButtonView {
	return ButtonView{
		focus:     button.focus.clone()
		id:        'onb-button-' + button.label + '-' + button.tab_index.str()
		label:     button.label.clone()
		icon:      button.icon.clone()
		action:    button.action.clone()
		tab_index: button.tab_index
	}
}

pub fn (button &ButtonView) click(mut runtime Runtime) {
	runtime.dispatches << Dispatch{ focus_id: button.focus.get().id, action: button.action.clone() }
}

pub enum SectionVisibility {
	always
}

pub fn (visibility SectionVisibility) is_visible() bool { return visibility == .always }

pub struct SectionEntry implements Owned {
pub:
	icon       string
	title      string
	action     Action
	visibility SectionVisibility
}

pub fn (entry &SectionEntry) render(index int, focus &arc.Arc[FocusToken]) ?SectionButton {
	if !entry.visibility.is_visible() { return none }
	return new_section_button(entry.title.clone(), entry.icon.clone(), &entry.action, index, focus.clone())
}

pub struct Section implements Owned {
pub:
	title   string
	entries []SectionEntry
}

pub fn content() []Section {
	return [
		Section{
			title:   'Get Started'
			entries: [
				SectionEntry{ icon: 'Plus', title: 'New File', action: Action{ kind: .new_file } },
				SectionEntry{ icon: 'FolderOpen', title: 'Open Project', action: Action{ kind: .open_default } },
				SectionEntry{ icon: 'CloudDownload', title: 'Clone Repository', action: Action{ kind: .clone_repository } },
				SectionEntry{ icon: 'ListCollapse', title: 'Open Command Palette', action: Action{ kind: .command_palette } },
			]
		},
		Section{
			title:   'Configure'
			entries: [
				SectionEntry{ icon: 'Settings', title: 'Open Settings', action: Action{ kind: .open_settings } },
				SectionEntry{ icon: 'Keyboard', title: 'Customize Keymaps', action: Action{ kind: .open_keymap } },
				SectionEntry{ icon: 'Blocks', title: 'Explore Extensions', action: Action{ kind: .extensions } },
			]
		},
	]
}

pub struct SectionView implements Owned {
pub:
	header  HeaderView
	buttons []ButtonView
	styles  []string = ['v_flex', 'min_w_full']
}

pub fn (section Section) render(offset int, focus &arc.Arc[FocusToken]) SectionView {
	view := render_section(&section, offset, focus)
	drop_owned(section)
	return view
}

fn render_section(section &Section, offset int, focus &arc.Arc[FocusToken]) SectionView {
	mut buttons := []ButtonView{}
	for i in 0 .. section.entries.len {
		if button := section.entries[i].render(offset + i, focus) { buttons << button.render() }
	}
	return SectionView{ header: new_section_header(section.title.clone()).render(), buttons: buttons }
}

pub struct WelcomePage implements Owned {
	workspace arc.Weak[Workspace]
	owner     arc.Arc[PageToken]
	focus     arc.Arc[FocusToken]
pub:
	fallback_to_recent_projects bool
pub mut:
	recent_workspaces ?[]RecentWorkspace
}

pub struct RecentTask implements Owned {
	owner      arc.Weak[PageToken]
	filesystem arc.Arc[FileSystem]
	database   arc.Arc[Database]
}

pub fn new_page(workspace arc.Weak[Workspace], fallback bool, owner arc.Arc[PageToken], focus arc.Arc[FocusToken], database arc.Arc[Database], mut runtime Runtime) WelcomePage {
	runtime.focus_observers << owner.downgrade()
	if fallback {
		if native_workspace := workspace.upgrade() {
			filesystem := workspace_filesystem(native_workspace)
			runtime.recent_tasks << RecentTask{ owner: owner.downgrade(), filesystem: filesystem, database: database.clone() }
		}
	}
	return WelcomePage{ workspace: workspace, owner: owner, focus: focus, fallback_to_recent_projects: fallback }
}

fn workspace_filesystem(workspace arc.Arc[Workspace]) arc.Arc[FileSystem] {
	return workspace.get().filesystem.clone()
}

fn matches_page(owner arc.Arc[PageToken], expected &arc.Arc[PageToken]) bool {
	return arc.ptr_eq(&owner, expected)
}

pub fn (task RecentTask) run(mut page WelcomePage, mut runtime Runtime) bool {
	result := run_recent(&task, mut page, mut runtime)
	drop_owned(task)
	return result
}

fn run_recent(task &RecentTask, mut page WelcomePage, mut runtime Runtime) bool {
	workspaces := task.database.get().recent(task.database.get().id, task.filesystem.get()) or {
		runtime.logs << err.msg()
		[]RecentWorkspace{}
	}
	owner := task.owner.upgrade() or { return false }
	if !matches_page(owner, &page.owner) { return false }
	page.recent_workspaces = workspaces
	runtime.notifications++
	return true
}

pub fn (page &WelcomePage) focus_handle() arc.Arc[FocusToken] { return page.focus.clone() }

pub fn (page &WelcomePage) select_next(mut runtime Runtime) {
	runtime.focus_next++
	runtime.notifications++
}

pub fn (page &WelcomePage) select_previous(mut runtime Runtime) {
	runtime.focus_previous++
	runtime.notifications++
}

pub fn (page &WelcomePage) on_focus(mut runtime Runtime) { runtime.notifications++ }

pub fn (page &WelcomePage) open_recent_project(action OpenRecentProject, mut runtime Runtime) {
	if page.recent_workspaces == none { return }
	if action.index >= u64(page.recent_workspaces.len) { return }
	index := int(action.index)
	if page.recent_workspaces[index].location == .local {
		owner := page.workspace.upgrade() or {
			runtime.logs << 'workspace dropped'
			return
		}
		mode := if runtime.default_open_behavior == .existing_window {
			OpenMode.activate
		} else {
			OpenMode.new_window
		}
		open_local(owner, mode, page.recent_workspaces[index].paths.paths.clone(), mut runtime)
	} else {
		runtime.dispatches << Dispatch{ window: true, action: Action{ kind: .open_recent } }
	}
}

fn open_local(workspace arc.Arc[Workspace], mode OpenMode, paths []utilpaths.Path, mut runtime Runtime) {
	runtime.open_requests << OpenRequest{ workspace_id: workspace.get().id, mode: mode, paths: paths }
}

pub struct AgentCard implements Owned {
	focus arc.Arc[FocusToken]
pub:
	title              string = 'Collaborate with Agents'
	description        string = 'Run multiple threads at once, mix and match any ACP-compatible agent, and keep work conflict-free with worktrees.'
	button_id          string = 'open-agent'
	button_label       string = 'Open Agent Panel'
	tab_index          int
	key_binding_action ActionKind = .toggle_agent
	key_binding_px     f32        = 12
	gradient_angle     f32        = 360
	gradient_stops     []string   = ['panel_background:1.0', 'editor_background:0.45']
	styles             []string   = ['v_flex', 'w_full', 'p_2', 'rounded_md', 'border_1',
		'border_variant', 'heading:h_flex.gap_1p5', 'ZedAssistant.Muted.Small',
		'description:Small.Muted.mb_2', 'button:full_width.Outlined']
}

pub fn (page &WelcomePage) render_agent_card(index int) AgentCard {
	return AgentCard{ focus: page.focus.clone(), tab_index: index }
}

pub fn (card &AgentCard) click(mut runtime Runtime) {
	runtime.dispatches << Dispatch{ focus_id: card.focus.get().id, action: Action{ kind: .toggle_sidebar } }
	runtime.dispatches << Dispatch{ focus_id: card.focus.get().id, action: Action{ kind: .toggle_agent } }
}

pub fn (page &WelcomePage) render_recent_project_section(buttons []ButtonView) SectionView {
	return SectionView{
		header:  new_section_header('Recent Projects').render()
		buttons: buttons
		styles:  [
			'v_flex',
			'w_full',
		]
	}
}

pub fn (page &WelcomePage) render_recent_project(project_index int, tab_index int, location Location, paths &PathList) SectionButton {
	action := Action{ kind: .open_recent_project, index: u64(project_index) }
	return new_section_button(project_name(paths), if location == .local {
		'Folder'
	} else {
		'Server'
	}, &action, tab_index, page.focus.clone())
}

pub struct OnboardingButton implements Copy {
pub:
	tab_index int
}

pub fn (button OnboardingButton) click(mut runtime Runtime) {
	runtime.dispatches << Dispatch{ window: true, action: Action{ kind: .open_onboarding } }
}

pub struct WelcomeView implements Owned {
	focus arc.Arc[FocusToken]
	owner arc.Weak[PageToken]
pub:
	welcome_label           string
	subtitle                string = "The editor for what's next"
	key_context             string = 'Welcome'
	logo                    string = 'ZedLogo'
	logo_pixels             f32    = 45
	first_section           SectionView
	second_section          SectionView
	agent                   ?AgentCard
	onboarding              ?OnboardingButton
	showing_recent_projects bool
	styles                  []string = ['h_flex', 'track_focus', 'size_full', 'editor_background',
		'justify_center',
		'content:v_flex.id:welcome-content.p_8.max_w_128.size_full.gap_6.justify_center.overflow_y_scroll',
		'heading:h_flex.w_full.justify_center.mb_4.gap_4', 'subtitle:Small.Muted.italic',
		'onboarding:v_flex.gap_4.Divider.horizontal', 'onboarding-button:welcome-exit.full_width.XSmall']
	onboarding_label        string = 'Return to Onboarding'
}

pub fn (page &WelcomePage) render(runtime &Runtime) WelcomeView {
	sections := content()
	first := render_section(&sections[0], 0, &page.focus)
	mut recent_buttons := []ButtonView{}
	if page.recent_workspaces != none {
		count := if page.recent_workspaces.len > 5 { 5 } else { page.recent_workspaces.len }
		for i in 0 .. count {
			recent := page.recent_workspaces[i].clone()
			recent_buttons << page.render_recent_project(i, 4 + i, recent.location, &recent.identity_paths).render()
			drop_owned(recent)
		}
	}
	showing_recent := page.fallback_to_recent_projects && recent_buttons.len > 0
	second := if showing_recent {
		page.render_recent_project_section(recent_buttons)
	} else {
		drop_owned(recent_buttons)
		render_section(&sections[1], 4, &page.focus)
	}
	drop_owned(sections)
	mut next_index := 7
	mut agent := ?AgentCard(none)
	if runtime.ai_enabled && !showing_recent {
		agent = page.render_agent_card(next_index)
		next_index++
	}
	mut onboarding := ?OnboardingButton(none)
	if !page.fallback_to_recent_projects { onboarding = OnboardingButton{ tab_index: next_index } }
	return WelcomeView{
		focus:                   page.focus.clone()
		owner:                   page.owner.downgrade()
		welcome_label:           if page.fallback_to_recent_projects {
			'Welcome back to Zed'
		} else {
			'Welcome to Zed'
		}
		first_section:           first
		second_section:          second
		agent:                   agent
		onboarding:              onboarding
		showing_recent_projects: showing_recent
	}
}

pub fn (page &WelcomePage) tab_content_text() string { return 'Welcome' }

pub fn (page &WelcomePage) telemetry_event_text() ?string { return 'New Welcome Page Opened' }

pub fn (page &WelcomePage) show_toolbar() bool { return false }

pub enum ItemEventKind {
	update_tab
	native
}

pub struct ItemEvent implements Copy {
pub:
	kind       ItemEventKind
	native_tag u32
}

pub interface ItemEventSink {
mut:
	emit(ItemEvent)
}

pub fn to_item_events(event ItemEvent, mut sink ItemEventSink) { sink.emit(event) }

pub fn serialized_item_kind() string { return 'WelcomePage' }

pub fn (page &WelcomePage) should_serialize(event ItemEvent) bool {
	return event.kind == .update_tab
}

pub struct CleanupTask implements Owned {
	database     arc.Arc[Database]
	workspace_id i64
	alive_items  []u64
}

pub fn cleanup(workspace_id i64, alive_items []u64, database arc.Arc[Database]) CleanupTask {
	return CleanupTask{ database: database, workspace_id: workspace_id, alive_items: alive_items }
}

pub fn (task CleanupTask) run() ! {
	run_cleanup(&task) or {
		drop_owned(task)
		return err
	}
	drop_owned(task)
}

fn run_cleanup(task &CleanupTask) ! {
	table := 'welcome_pages'
	task.database.get().delete_unloaded(task.database.get().id, &task.alive_items, task.workspace_id, &table)!
}

pub fn deserialize(project arc.Arc[Project], workspace arc.Weak[Workspace], workspace_id i64, item_id u64, database arc.Arc[Database], owner arc.Arc[PageToken], focus arc.Arc[FocusToken], mut runtime Runtime) !WelcomePage {
	drop_owned(project)
	is_open := get_welcome_page(&database, item_id, workspace_id) or { false }
	if !is_open { return error('No welcome page to deserialize') }
	return new_page(workspace, false, owner, focus, database, mut runtime)
}

pub struct SaveTask implements Owned {
	database     arc.Arc[Database]
	item_id      u64
	workspace_id i64
}

pub fn (page &WelcomePage) serialize(workspace &Workspace, item_id u64, closing bool, database arc.Arc[Database]) ?SaveTask {
	_ = closing
	if id := workspace.database_id {
		return SaveTask{ database: database, item_id: item_id, workspace_id: id }
	}
	drop_owned(database)
	return none
}

pub fn (task SaveTask) run() ! {
	run_save(&task) or {
		drop_owned(task)
		return err
	}
	drop_owned(task)
}

fn run_save(task &SaveTask) ! {
	save_welcome_page(&task.database, task.item_id, task.workspace_id, true)!
}

pub fn save_welcome_page(database &arc.Arc[Database], item_id u64, workspace_id i64, is_open bool) ! {
	statement := save_welcome_page_sql
	database.get().execute(database.get().id, &statement, item_id, workspace_id, is_open)!
}

pub fn get_welcome_page(database &arc.Arc[Database], item_id u64, workspace_id i64) !bool {
	statement := get_welcome_page_sql
	return database.get().query_bool(database.get().id, &statement, item_id, workspace_id)!
}

pub fn project_name(paths &PathList) string {
	mut names := []string{}
	for i in 0 .. paths.paths.len {
		name := utilpaths.file_name(&paths.paths[i])
		if name.found { names << utilpaths.lossy_os(&name.text, paths.paths[i].style) }
		drop_owned(name)
	}
	joined := names.join(', ')
	if joined.len == 0 {
		drop_owned(joined)
		return 'Untitled'
	}
	return joined
}

pub enum WelcomeAction {
	select_next
	select_previous
	open_recent_project
}

pub fn (view &WelcomeView) dispatch(action WelcomeAction, index u64, mut page WelcomePage, mut runtime Runtime) bool {
	owner := view.owner.upgrade() or { return false }
	if !matches_page(owner, &page.owner) { return false }
	match action {
		.select_next { page.select_next(mut runtime) }
		.select_previous { page.select_previous(mut runtime) }
		.open_recent_project {
			page.open_recent_project(OpenRecentProject{ index: index }, mut runtime)
		}
	}
	return true
}

pub fn notify_focus(observer &arc.Weak[PageToken], page &WelcomePage, mut runtime Runtime) bool {
	owner := observer.upgrade() or { return false }
	if !matches_page(owner, &page.owner) { return false }
	page.on_focus(mut runtime)
	return true
}
