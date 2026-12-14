// SPDX-License-Identifier: GPL-3.0-or-later
module zedappmenus

import sync.arc

pub enum Platform { linux macos windows }
pub enum ReleaseChannel { stable preview nightly dev }
// The host supplies the platform and current global settings snapshot.
pub struct App implements Owned {
pub:
 platform Platform
 disable_ai bool
 release_channel ?ReleaseChannel
}
pub enum ActionFactory { unit default_construct find via_modal }
pub enum ParameterKind { none boolean text }
pub struct Parameter {
pub:
 kind ParameterKind
 boolean bool
 text string
}
// A typed native-action construction request. Missing sibling factories are
// dispatched by the native menu host, including default/find constructors.
pub struct ActionSpec {
pub:
 type_name string
 factory ActionFactory
 parameters map[string]Parameter
}
pub enum ItemKind { action os_action submenu os_submenu separator }
pub enum OsAction { none undo redo cut copy paste select_all }
pub enum SystemMenu { none services }
pub struct Menu {
pub:
 name string
 disabled bool
 items []MenuItem
}
pub struct MenuItem {
pub:
 kind ItemKind
 name string
 disabled bool
 action ActionSpec
 os_action OsAction
 system_menu SystemMenu
 children []MenuItem
}
struct MenuStorage { menus []Menu }
pub struct MenuTree implements Drop { owner arc.Arc[MenuStorage] @[required] }
pub fn (mut tree MenuTree) drop() { tree.owner.drop() }
pub fn (tree &MenuTree) len() int { return tree.owner.get().menus.len }
pub fn (tree &'a MenuTree) menus['a]() &'a []Menu { return &tree.owner.get().menus }
fn new_menu_tree(menus []Menu) MenuTree { return MenuTree{owner: arc.new(MenuStorage{menus: menus})} }
pub interface MenuHost { install(menus MenuTree) ! }
pub struct UnavailableMenuHost {}
pub fn (_ UnavailableMenuHost) install(menus MenuTree) ! {
 mut owned := menus
 defer { owned.drop() }
 return error('native GPUI menu installation adapter is unavailable (${owned.len()} menus)')
}
fn submenu(menu Menu) MenuItem {
 return MenuItem{kind: .submenu, name: menu.name, disabled: menu.disabled, children: menu.items}
}

fn view_menu_items(app &App) []MenuItem {
 mut items := []MenuItem{}
 append_item(mut items, MenuItem{kind: .action, name: 'Zoom In', action: ActionSpec{type_name: 'zed_actions::IncreaseBufferFontSize', factory: .unit, parameters: {'persist': Parameter{kind: .boolean, boolean: false}}}})
 append_item(mut items, MenuItem{kind: .action, name: 'Zoom Out', action: ActionSpec{type_name: 'zed_actions::DecreaseBufferFontSize', factory: .unit, parameters: {'persist': Parameter{kind: .boolean, boolean: false}}}})
 append_item(mut items, MenuItem{kind: .action, name: 'Reset Zoom', action: ActionSpec{type_name: 'zed_actions::ResetBufferFontSize', factory: .unit, parameters: {'persist': Parameter{kind: .boolean, boolean: false}}}})
 append_item(mut items, MenuItem{kind: .action, name: 'Reset All Zoom', action: ActionSpec{type_name: 'zed_actions::ResetAllZoom', factory: .unit, parameters: {'persist': Parameter{kind: .boolean, boolean: false}}}})
 append_item(mut items, MenuItem{kind: .separator})
 append_item(mut items, MenuItem{kind: .action, name: 'Toggle Left Dock', action: ActionSpec{type_name: 'workspace::ToggleLeftDock', factory: .unit, parameters: {}}})
 append_item(mut items, MenuItem{kind: .action, name: 'Toggle Right Dock', action: ActionSpec{type_name: 'workspace::ToggleRightDock', factory: .unit, parameters: {}}})
 append_item(mut items, MenuItem{kind: .action, name: 'Toggle Bottom Dock', action: ActionSpec{type_name: 'workspace::ToggleBottomDock', factory: .unit, parameters: {}}})
 append_item(mut items, MenuItem{kind: .action, name: 'Toggle All Docks', action: ActionSpec{type_name: 'workspace::ToggleAllDocks', factory: .unit, parameters: {}}})
 append_item(mut items, submenu(Menu{name: 'Editor Layout', items: menu_items_1(app)}))
 append_item(mut items, MenuItem{kind: .separator})
 append_item(mut items, MenuItem{kind: .action, name: 'Project Panel', action: ActionSpec{type_name: 'project_panel::ToggleFocus', factory: .unit, parameters: {}}})
 append_item(mut items, MenuItem{kind: .action, name: 'Outline Panel', action: ActionSpec{type_name: 'outline_panel::ToggleFocus', factory: .unit, parameters: {}}})
 append_item(mut items, MenuItem{kind: .action, name: 'Collab Panel', action: ActionSpec{type_name: 'collab_panel::ToggleFocus', factory: .unit, parameters: {}}})
 append_item(mut items, MenuItem{kind: .action, name: 'Terminal Panel', action: ActionSpec{type_name: 'terminal_panel::Toggle', factory: .unit, parameters: {}}})
 append_item(mut items, MenuItem{kind: .action, name: 'Debugger Panel', action: ActionSpec{type_name: 'debug_panel::ToggleFocus', factory: .unit, parameters: {}}})
 if !app.disable_ai { append_item(mut items, MenuItem{kind: .action, name: 'Agent Panel', action: ActionSpec{type_name: 'assistant::ToggleFocus', factory: .unit, parameters: {}}}) }
 append_item(mut items, MenuItem{kind: .action, name: 'Git Panel', action: ActionSpec{type_name: 'git_panel::ToggleFocus', factory: .unit, parameters: {}}})
 append_item(mut items, MenuItem{kind: .separator})
 append_item(mut items, MenuItem{kind: .action, name: 'Diagnostics', action: ActionSpec{type_name: 'diagnostics::Deploy', factory: .unit, parameters: {}}})
 append_item(mut items, MenuItem{kind: .separator})
 channel := app.release_channel or { ReleaseChannel.stable }
 if channel == .dev {
 append_item(mut items, MenuItem{kind: .action, name: 'Toggle GPUI Inspector', action: ActionSpec{type_name: 'dev::ToggleInspector', factory: .unit, parameters: {}}})
 append_item(mut items, MenuItem{kind: .separator})
 }
 return items
}

fn menu_items_1(_ &App) []MenuItem {
 mut items := []MenuItem{}
 append_item(mut items, MenuItem{kind: .action, name: 'Split Up', action: ActionSpec{type_name: 'workspace::SplitUp', factory: .default_construct, parameters: {}}})
 append_item(mut items, MenuItem{kind: .action, name: 'Split Down', action: ActionSpec{type_name: 'workspace::SplitDown', factory: .default_construct, parameters: {}}})
 append_item(mut items, MenuItem{kind: .action, name: 'Split Left', action: ActionSpec{type_name: 'workspace::SplitLeft', factory: .default_construct, parameters: {}}})
 append_item(mut items, MenuItem{kind: .action, name: 'Split Right', action: ActionSpec{type_name: 'workspace::SplitRight', factory: .default_construct, parameters: {}}})
 return items
}

fn menu_items_3(_ &App) []MenuItem {
 mut items := []MenuItem{}
 append_item(mut items, MenuItem{kind: .action, name: 'Open Settings', action: ActionSpec{type_name: 'zed_actions::OpenSettings', factory: .unit, parameters: {}}})
 append_item(mut items, MenuItem{kind: .action, name: 'Open Settings File', action: ActionSpec{type_name: 'super::OpenSettingsFile', factory: .unit, parameters: {}}})
 append_item(mut items, MenuItem{kind: .action, name: 'Open Project Settings', action: ActionSpec{type_name: 'zed_actions::OpenProjectSettings', factory: .unit, parameters: {}}})
 append_item(mut items, MenuItem{kind: .action, name: 'Open Project Settings File', action: ActionSpec{type_name: 'super::OpenProjectSettingsFile', factory: .unit, parameters: {}}})
 append_item(mut items, MenuItem{kind: .action, name: 'Open Default Settings', action: ActionSpec{type_name: 'super::OpenDefaultSettings', factory: .unit, parameters: {}}})
 append_item(mut items, MenuItem{kind: .separator})
 append_item(mut items, MenuItem{kind: .action, name: 'Open Keymap', action: ActionSpec{type_name: 'zed_actions::OpenKeymap', factory: .unit, parameters: {}}})
 append_item(mut items, MenuItem{kind: .action, name: 'Open Keymap File', action: ActionSpec{type_name: 'zed_actions::OpenKeymapFile', factory: .unit, parameters: {}}})
 append_item(mut items, MenuItem{kind: .action, name: 'Open Default Key Bindings', action: ActionSpec{type_name: 'zed_actions::OpenDefaultKeymap', factory: .unit, parameters: {}}})
 append_item(mut items, MenuItem{kind: .separator})
 append_item(mut items, MenuItem{kind: .action, name: 'Select Theme...', action: ActionSpec{type_name: 'zed_actions::theme_selector::Toggle', factory: .default_construct, parameters: {}}})
 append_item(mut items, MenuItem{kind: .action, name: 'Select Icon Theme...', action: ActionSpec{type_name: 'zed_actions::icon_theme_selector::Toggle', factory: .default_construct, parameters: {}}})
 return items
}

fn menu_items_2(app &App) []MenuItem {
 mut items := []MenuItem{}
 append_item(mut items, MenuItem{kind: .action, name: 'About Zed', action: ActionSpec{type_name: 'zed_actions::About', factory: .unit, parameters: {}}})
 append_item(mut items, MenuItem{kind: .action, name: 'Check for Updates', action: ActionSpec{type_name: 'auto_update::Check', factory: .unit, parameters: {}}})
 append_item(mut items, MenuItem{kind: .separator})
 append_item(mut items, submenu(Menu{name: 'Settings', items: menu_items_3(app)}))
 append_item(mut items, MenuItem{kind: .separator})
 if app.platform == .macos { append_item(mut items, MenuItem{kind: .os_submenu, name: 'Services', system_menu: .services}) }
 append_item(mut items, MenuItem{kind: .separator})
 append_item(mut items, MenuItem{kind: .action, name: 'Extensions', action: ActionSpec{type_name: 'zed_actions::Extensions', factory: .default_construct, parameters: {}}})
 if app.platform != .windows { append_item(mut items, MenuItem{kind: .action, name: 'Install CLI', action: ActionSpec{type_name: 'install_cli::InstallCliBinary', factory: .unit, parameters: {}}}) }
 append_item(mut items, MenuItem{kind: .separator})
 if app.platform == .macos { append_item(mut items, MenuItem{kind: .action, name: 'Hide Zed', action: ActionSpec{type_name: 'super::Hide', factory: .unit, parameters: {}}}) }
 if app.platform == .macos { append_item(mut items, MenuItem{kind: .action, name: 'Hide Others', action: ActionSpec{type_name: 'super::HideOthers', factory: .unit, parameters: {}}}) }
 if app.platform == .macos { append_item(mut items, MenuItem{kind: .action, name: 'Show All', action: ActionSpec{type_name: 'super::ShowAll', factory: .unit, parameters: {}}}) }
 append_item(mut items, MenuItem{kind: .separator})
 append_item(mut items, MenuItem{kind: .action, name: 'Quit Zed', action: ActionSpec{type_name: 'Quit', factory: .unit, parameters: {}}})
 return items
}

fn menu_items_4(app &App) []MenuItem {
 mut items := []MenuItem{}
 append_item(mut items, MenuItem{kind: .action, name: 'New', action: ActionSpec{type_name: 'workspace::NewFile', factory: .unit, parameters: {}}})
 append_item(mut items, MenuItem{kind: .action, name: 'New Window', action: ActionSpec{type_name: 'workspace::NewWindow', factory: .unit, parameters: {}}})
 append_item(mut items, MenuItem{kind: .separator})
 if app.platform != .macos { append_item(mut items, MenuItem{kind: .action, name: 'Open File...', action: ActionSpec{type_name: 'workspace::OpenFiles', factory: .unit, parameters: {}}}) }
 append_item(mut items, MenuItem{kind: .action, name: if app.platform == .macos { 'Open…' } else { 'Open Folder...' }, action: ActionSpec{type_name: 'workspace::Open', factory: .default_construct, parameters: {}}})
 append_item(mut items, MenuItem{kind: .action, name: 'Open Recent…', action: ActionSpec{type_name: 'zed_actions::OpenRecent', factory: .default_construct, parameters: {}}})
 append_item(mut items, MenuItem{kind: .action, name: 'Open Remote…', action: ActionSpec{type_name: 'zed_actions::OpenRemote', factory: .default_construct, parameters: {}}})
 append_item(mut items, MenuItem{kind: .separator})
 append_item(mut items, MenuItem{kind: .action, name: 'Add Folder to Project…', action: ActionSpec{type_name: 'workspace::AddFolderToProject', factory: .unit, parameters: {}}})
 append_item(mut items, MenuItem{kind: .separator})
 append_item(mut items, MenuItem{kind: .action, name: 'Save', action: ActionSpec{type_name: 'workspace::Save', factory: .unit, parameters: {'save_intent': Parameter{kind: .none}}}})
 append_item(mut items, MenuItem{kind: .action, name: 'Save As…', action: ActionSpec{type_name: 'workspace::SaveAs', factory: .unit, parameters: {}}})
 append_item(mut items, MenuItem{kind: .action, name: 'Save All', action: ActionSpec{type_name: 'workspace::SaveAll', factory: .unit, parameters: {'save_intent': Parameter{kind: .none}}}})
 append_item(mut items, MenuItem{kind: .separator})
 append_item(mut items, MenuItem{kind: .action, name: 'Close Editor', action: ActionSpec{type_name: 'workspace::CloseActiveItem', factory: .unit, parameters: {'save_intent': Parameter{kind: .none}, 'close_pinned': Parameter{kind: .boolean, boolean: true}}}})
 append_item(mut items, MenuItem{kind: .action, name: 'Close Project', action: ActionSpec{type_name: 'workspace::CloseProject', factory: .unit, parameters: {}}})
 append_item(mut items, MenuItem{kind: .action, name: 'Close Window', action: ActionSpec{type_name: 'workspace::CloseWindow', factory: .unit, parameters: {}}})
 return items
}

fn menu_items_5(_ &App) []MenuItem {
 mut items := []MenuItem{}
 append_item(mut items, MenuItem{kind: .os_action, name: 'Undo', action: ActionSpec{type_name: 'editor::actions::Undo', factory: .unit, parameters: {}}, os_action: .undo})
 append_item(mut items, MenuItem{kind: .os_action, name: 'Redo', action: ActionSpec{type_name: 'editor::actions::Redo', factory: .unit, parameters: {}}, os_action: .redo})
 append_item(mut items, MenuItem{kind: .separator})
 append_item(mut items, MenuItem{kind: .os_action, name: 'Cut', action: ActionSpec{type_name: 'editor::actions::Cut', factory: .unit, parameters: {}}, os_action: .cut})
 append_item(mut items, MenuItem{kind: .os_action, name: 'Copy', action: ActionSpec{type_name: 'editor::actions::Copy', factory: .unit, parameters: {}}, os_action: .copy})
 append_item(mut items, MenuItem{kind: .action, name: 'Copy and Trim', action: ActionSpec{type_name: 'editor::actions::CopyAndTrim', factory: .unit, parameters: {}}})
 append_item(mut items, MenuItem{kind: .os_action, name: 'Paste', action: ActionSpec{type_name: 'editor::actions::Paste', factory: .unit, parameters: {}}, os_action: .paste})
 append_item(mut items, MenuItem{kind: .separator})
 append_item(mut items, MenuItem{kind: .action, name: 'Find', action: ActionSpec{type_name: 'search::buffer_search::Deploy', factory: .find, parameters: {}}})
 append_item(mut items, MenuItem{kind: .action, name: 'Find in Project', action: ActionSpec{type_name: 'workspace::DeploySearch', factory: .default_construct, parameters: {}}})
 append_item(mut items, MenuItem{kind: .separator})
 append_item(mut items, MenuItem{kind: .action, name: 'Toggle Line Comment', action: ActionSpec{type_name: 'editor::actions::ToggleComments', factory: .default_construct, parameters: {}}})
 return items
}

fn menu_items_6(_ &App) []MenuItem {
 mut items := []MenuItem{}
 append_item(mut items, MenuItem{kind: .os_action, name: 'Select All', action: ActionSpec{type_name: 'editor::actions::SelectAll', factory: .unit, parameters: {}}, os_action: .select_all})
 append_item(mut items, MenuItem{kind: .action, name: 'Expand Selection', action: ActionSpec{type_name: 'editor::actions::SelectLargerSyntaxNode', factory: .unit, parameters: {}}})
 append_item(mut items, MenuItem{kind: .action, name: 'Shrink Selection', action: ActionSpec{type_name: 'editor::actions::SelectSmallerSyntaxNode', factory: .unit, parameters: {}}})
 append_item(mut items, MenuItem{kind: .action, name: 'Select Next Sibling', action: ActionSpec{type_name: 'editor::actions::SelectNextSyntaxNode', factory: .unit, parameters: {}}})
 append_item(mut items, MenuItem{kind: .action, name: 'Select Previous Sibling', action: ActionSpec{type_name: 'editor::actions::SelectPreviousSyntaxNode', factory: .unit, parameters: {}}})
 append_item(mut items, MenuItem{kind: .separator})
 append_item(mut items, MenuItem{kind: .action, name: 'Add Cursor Above', action: ActionSpec{type_name: 'editor::actions::AddSelectionAbove', factory: .unit, parameters: {'skip_soft_wrap': Parameter{kind: .boolean, boolean: true}}}})
 append_item(mut items, MenuItem{kind: .action, name: 'Add Cursor Below', action: ActionSpec{type_name: 'editor::actions::AddSelectionBelow', factory: .unit, parameters: {'skip_soft_wrap': Parameter{kind: .boolean, boolean: true}}}})
 append_item(mut items, MenuItem{kind: .action, name: 'Select Next Occurrence', action: ActionSpec{type_name: 'editor::actions::SelectNext', factory: .unit, parameters: {'replace_newest': Parameter{kind: .boolean, boolean: false}}}})
 append_item(mut items, MenuItem{kind: .action, name: 'Select Previous Occurrence', action: ActionSpec{type_name: 'editor::actions::SelectPrevious', factory: .unit, parameters: {'replace_newest': Parameter{kind: .boolean, boolean: false}}}})
 append_item(mut items, MenuItem{kind: .action, name: 'Select All Occurrences', action: ActionSpec{type_name: 'editor::actions::SelectAllMatches', factory: .unit, parameters: {}}})
 append_item(mut items, MenuItem{kind: .separator})
 append_item(mut items, MenuItem{kind: .action, name: 'Move Line Up', action: ActionSpec{type_name: 'editor::actions::MoveLineUp', factory: .unit, parameters: {}}})
 append_item(mut items, MenuItem{kind: .action, name: 'Move Line Down', action: ActionSpec{type_name: 'editor::actions::MoveLineDown', factory: .unit, parameters: {}}})
 append_item(mut items, MenuItem{kind: .action, name: 'Duplicate Selection', action: ActionSpec{type_name: 'editor::actions::DuplicateLineDown', factory: .unit, parameters: {}}})
 return items
}

fn menu_items_7(_ &App) []MenuItem {
 mut items := []MenuItem{}
 append_item(mut items, MenuItem{kind: .action, name: 'Back', action: ActionSpec{type_name: 'workspace::GoBack', factory: .unit, parameters: {}}})
 append_item(mut items, MenuItem{kind: .action, name: 'Forward', action: ActionSpec{type_name: 'workspace::GoForward', factory: .unit, parameters: {}}})
 append_item(mut items, MenuItem{kind: .separator})
 append_item(mut items, MenuItem{kind: .action, name: 'Command Palette...', action: ActionSpec{type_name: 'zed_actions::command_palette::Toggle', factory: .unit, parameters: {}}})
 append_item(mut items, MenuItem{kind: .separator})
 append_item(mut items, MenuItem{kind: .action, name: 'Go to File...', action: ActionSpec{type_name: 'workspace::ToggleFileFinder', factory: .default_construct, parameters: {}}})
 append_item(mut items, MenuItem{kind: .action, name: 'Go to Symbol in Editor...', action: ActionSpec{type_name: 'zed_actions::outline::ToggleOutline', factory: .unit, parameters: {}}})
 append_item(mut items, MenuItem{kind: .action, name: 'Go to Line/Column...', action: ActionSpec{type_name: 'editor::actions::ToggleGoToLine', factory: .unit, parameters: {}}})
 append_item(mut items, MenuItem{kind: .separator})
 append_item(mut items, MenuItem{kind: .action, name: 'Go to Definition', action: ActionSpec{type_name: 'editor::actions::GoToDefinition', factory: .default_construct, parameters: {}}})
 append_item(mut items, MenuItem{kind: .action, name: 'Go to Declaration', action: ActionSpec{type_name: 'editor::actions::GoToDeclaration', factory: .default_construct, parameters: {}}})
 append_item(mut items, MenuItem{kind: .action, name: 'Go to Type Definition', action: ActionSpec{type_name: 'editor::actions::GoToTypeDefinition', factory: .default_construct, parameters: {}}})
 append_item(mut items, MenuItem{kind: .action, name: 'Find All References', action: ActionSpec{type_name: 'editor::actions::FindAllReferences', factory: .default_construct, parameters: {}}})
 append_item(mut items, MenuItem{kind: .action, name: 'Show Incoming Calls', action: ActionSpec{type_name: 'call_hierarchy::ShowIncomingCalls', factory: .unit, parameters: {}}})
 append_item(mut items, MenuItem{kind: .action, name: 'Show Outgoing Calls', action: ActionSpec{type_name: 'call_hierarchy::ShowOutgoingCalls', factory: .unit, parameters: {}}})
 append_item(mut items, MenuItem{kind: .separator})
 append_item(mut items, MenuItem{kind: .action, name: 'Next Problem', action: ActionSpec{type_name: 'editor::actions::GoToDiagnostic', factory: .default_construct, parameters: {}}})
 append_item(mut items, MenuItem{kind: .action, name: 'Previous Problem', action: ActionSpec{type_name: 'editor::actions::GoToPreviousDiagnostic', factory: .default_construct, parameters: {}}})
 return items
}

fn menu_items_8(_ &App) []MenuItem {
 mut items := []MenuItem{}
 append_item(mut items, MenuItem{kind: .action, name: 'Spawn Task', action: ActionSpec{type_name: 'zed_actions::Spawn', factory: .via_modal, parameters: {'reveal_target': Parameter{kind: .none}}}})
 append_item(mut items, MenuItem{kind: .action, name: 'Start Debugger', action: ActionSpec{type_name: 'debugger_ui::Start', factory: .unit, parameters: {}}})
 append_item(mut items, MenuItem{kind: .separator})
 append_item(mut items, MenuItem{kind: .action, name: 'Edit tasks.json…', action: ActionSpec{type_name: 'zed_actions::OpenProjectTasks', factory: .unit, parameters: {}}})
 append_item(mut items, MenuItem{kind: .action, name: 'Edit debug.json…', action: ActionSpec{type_name: 'zed_actions::OpenProjectDebugTasks', factory: .unit, parameters: {}}})
 append_item(mut items, MenuItem{kind: .separator})
 append_item(mut items, MenuItem{kind: .action, name: 'Continue', action: ActionSpec{type_name: 'debugger_ui::Continue', factory: .unit, parameters: {}}})
 append_item(mut items, MenuItem{kind: .action, name: 'Step Over', action: ActionSpec{type_name: 'debugger_ui::StepOver', factory: .unit, parameters: {}}})
 append_item(mut items, MenuItem{kind: .action, name: 'Step Into', action: ActionSpec{type_name: 'debugger_ui::StepInto', factory: .unit, parameters: {}}})
 append_item(mut items, MenuItem{kind: .action, name: 'Step Out', action: ActionSpec{type_name: 'debugger_ui::StepOut', factory: .unit, parameters: {}}})
 append_item(mut items, MenuItem{kind: .separator})
 append_item(mut items, MenuItem{kind: .action, name: 'Toggle Breakpoint', action: ActionSpec{type_name: 'editor::actions::ToggleBreakpoint', factory: .unit, parameters: {}}})
 append_item(mut items, MenuItem{kind: .action, name: 'Edit Breakpoint', action: ActionSpec{type_name: 'editor::actions::EditLogBreakpoint', factory: .unit, parameters: {}}})
 append_item(mut items, MenuItem{kind: .action, name: 'Clear All Breakpoints', action: ActionSpec{type_name: 'debugger_ui::ClearAllBreakpoints', factory: .unit, parameters: {}}})
 return items
}

fn menu_items_9(_ &App) []MenuItem {
 mut items := []MenuItem{}
 append_item(mut items, MenuItem{kind: .action, name: 'Minimize', action: ActionSpec{type_name: 'super::Minimize', factory: .unit, parameters: {}}})
 append_item(mut items, MenuItem{kind: .action, name: 'Zoom', action: ActionSpec{type_name: 'super::Zoom', factory: .unit, parameters: {}}})
 append_item(mut items, MenuItem{kind: .separator})
 return items
}

fn menu_items_10(_ &App) []MenuItem {
 mut items := []MenuItem{}
 append_item(mut items, MenuItem{kind: .action, name: 'View Release Notes Locally', action: ActionSpec{type_name: 'auto_update_ui::ViewReleaseNotesLocally', factory: .unit, parameters: {}}})
 append_item(mut items, MenuItem{kind: .action, name: 'View Telemetry', action: ActionSpec{type_name: 'zed_actions::OpenTelemetryLog', factory: .unit, parameters: {}}})
 append_item(mut items, MenuItem{kind: .action, name: 'View Dependency Licenses', action: ActionSpec{type_name: 'zed_actions::OpenLicenses', factory: .unit, parameters: {}}})
 append_item(mut items, MenuItem{kind: .action, name: 'Show Welcome', action: ActionSpec{type_name: 'onboarding::ShowWelcome', factory: .unit, parameters: {}}})
 append_item(mut items, MenuItem{kind: .separator})
 append_item(mut items, MenuItem{kind: .action, name: 'File Bug Report...', action: ActionSpec{type_name: 'zed_actions::feedback::FileBugReport', factory: .unit, parameters: {}}})
 append_item(mut items, MenuItem{kind: .action, name: 'Request Feature...', action: ActionSpec{type_name: 'zed_actions::feedback::RequestFeature', factory: .unit, parameters: {}}})
 append_item(mut items, MenuItem{kind: .action, name: 'Email Us...', action: ActionSpec{type_name: 'zed_actions::feedback::EmailZed', factory: .unit, parameters: {}}})
 append_item(mut items, MenuItem{kind: .separator})
 append_item(mut items, MenuItem{kind: .action, name: 'Documentation', action: ActionSpec{type_name: 'super::OpenBrowser', factory: .unit, parameters: {'url': Parameter{kind: .text, text: 'https://zed.dev/docs'}}}})
 append_item(mut items, MenuItem{kind: .action, name: 'Zed Repository', action: ActionSpec{type_name: 'feedback::OpenZedRepo', factory: .unit, parameters: {}}})
 append_item(mut items, MenuItem{kind: .action, name: 'Zed Twitter', action: ActionSpec{type_name: 'super::OpenBrowser', factory: .unit, parameters: {'url': Parameter{kind: .text, text: 'https://twitter.com/zeddotdev'}}}})
 append_item(mut items, MenuItem{kind: .action, name: 'Join the Team', action: ActionSpec{type_name: 'super::OpenBrowser', factory: .unit, parameters: {'url': Parameter{kind: .text, text: 'https://zed.dev/jobs'}}}})
 return items
}

pub fn app_menus(mut app App) MenuTree {
 view_items := view_menu_items(&app)
 return new_menu_tree([
  Menu{name: 'Zed', items: menu_items_2(app)},
  Menu{name: 'File', items: menu_items_4(app)},
  Menu{name: 'Edit', items: menu_items_5(app)},
  Menu{name: 'Selection', items: menu_items_6(app)},
  Menu{name: 'View', items: view_items},
  Menu{name: 'Go', items: menu_items_7(app)},
  Menu{name: 'Run', items: menu_items_8(app)},
  Menu{name: 'Window', items: menu_items_9(app)},
  Menu{name: 'Help', items: menu_items_10(app)},
 ])
}

fn append_item(mut items []MenuItem, item MenuItem) { items << item }
