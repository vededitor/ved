// SPDX-License-Identifier: GPL-3.0-or-later
// Source: crates/journal/src/journal.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module journalcore

import sync.arc

pub enum HourFormat { hour12 hour24 }
// Settings specific to journaling. The default base is ~ and hours use hour12.
pub struct JournalSettings { pub: path string hour_format HourFormat }
pub struct SettingsContent { pub: journal ?JournalSettings }
pub fn from_settings(content &SettingsContent) JournalSettings {
 value := content.journal or { panic('journal settings must be populated') }
 return JournalSettings{path: value.path.clone(), hour_format: value.hour_format}
}
pub struct Clock { pub: year int month int day int hour int minute int }
pub struct Environment { pub: home ?string variables map[string]string windows bool }
pub struct Worktree { pub: root string directories []string }
pub struct WorkspaceIdentity { pub: id u64 }
pub struct AppState { pub: id u64 }
pub struct JournalTask {
pub:
 journal_dir string
 month_dir string
 entry_path string
 heading string
 open_new_workspace bool
 workspace arc.Weak[WorkspaceIdentity]
 app_state arc.Arc[AppState]
}
pub struct EditorResult { pub: editor_id ?u64 }
// The host is the UI2/window executor boundary. It registers the action on each
// new workspace, creates without truncation, opens visible paths and edits the
// existing translated editor. It must not retain borrowed arguments.
pub interface Ui2JournalHost {
mut:
 register_new_journal_entry_action()
 create_dir_all(path &string) !
 create_file_without_truncating(path &string) !
 open_workspace(path &string, app_state_id u64) !u64
 open_entry(workspace_id u64, path &string, visible_all bool) !EditorResult
 editor_len(editor_id u64) !int
 select_end_and_center(editor_id u64, offset int) !
 insert(editor_id u64, text &string) !
}
pub struct MissingUi2JournalHost {}
pub fn (mut _ MissingUi2JournalHost) register_new_journal_entry_action() {}
pub fn (mut _ MissingUi2JournalHost) create_dir_all(_ &string) ! { return error('journal filesystem adapter is not attached') }
pub fn (mut _ MissingUi2JournalHost) create_file_without_truncating(_ &string) ! { return error('journal filesystem adapter is not attached') }
pub fn (mut _ MissingUi2JournalHost) open_workspace(_ &string, _ u64) !u64 { return error('UI2 workspace adapter is not attached') }
pub fn (mut _ MissingUi2JournalHost) open_entry(_ u64, _ &string, _ bool) !EditorResult { return error('UI2 editor adapter is not attached') }
pub fn (mut _ MissingUi2JournalHost) editor_len(_ u64) !int { return error('UI2 editor adapter is not attached') }
pub fn (mut _ MissingUi2JournalHost) select_end_and_center(_ u64, _ int) ! { return error('UI2 editor adapter is not attached') }
pub fn (mut _ MissingUi2JournalHost) insert(_ u64, _ &string) ! { return error('UI2 editor adapter is not attached') }
pub fn init(mut host Ui2JournalHost) { host.register_new_journal_entry_action() }
// Returns an owned task for the UI2 executor. It retains AppState strongly and
// the existing workspace weakly, matching the original move closure captures.
pub fn new_journal_entry(settings &JournalSettings, env &Environment, now Clock, worktrees &[]Worktree, workspace arc.Weak[WorkspaceIdentity], app_state arc.Arc[AppState]) ?JournalTask {
 directory := journal_dir(&settings.path, env)?
 year := '${now.year:02}'
 month := '${now.month:02}'
 day := '${now.day:02}.md'
 year_dir := join_path(&directory, &year, env.windows)
 month_dir := join_path(&year_dir, &month, env.windows)
 entry := join_path(&month_dir, &day, env.windows)
 mut open_new := true
 for tree in *worktrees {
  if path_components(&tree.root, env.windows) == path_components(&directory, env.windows) { open_new = false; break }
  for relative in tree.directories {
   full := join_path(&tree.root, &relative, env.windows)
   if path_ends_with(&full, &directory, env.windows) { open_new = false; break }
  }
  if !open_new { break }
 }
 return JournalTask{journal_dir:directory,month_dir:month_dir,entry_path:entry,heading:heading_entry(now,settings.hour_format),open_new_workspace:open_new,workspace:workspace,app_state:app_state}
}
pub fn (task &JournalTask) run(mut host Ui2JournalHost) ! {
 host.create_dir_all(&task.month_dir)!
 host.create_file_without_truncating(&task.entry_path)!
 workspace_id := if task.open_new_workspace {
  host.open_workspace(&task.journal_dir, task.app_state.get().id)!
 } else {
  workspace := task.workspace.upgrade() or { return error('journal workspace was closed') }
  workspace.get().id
 }
 // Per-item open errors are ignored by the source's Some(Some(Ok(item))) match.
 opened := host.open_entry(workspace_id, &task.entry_path, true) or { return }
 if editor := opened.editor_id {
  length := host.editor_len(editor)!
  host.select_end_and_center(editor, length)!
  separator := '\n\n'
  if length > 0 { host.insert(editor, &separator)! }
  host.insert(editor, &task.heading)!
  host.insert(editor, &separator)!
 }
}
pub fn journal_dir(path &string, env &Environment) ?string {
 suffix := 'journal'
 if expanded := expand_path(path, env) {
  if is_absolute(&expanded, env.windows) { return join_path(&expanded, &suffix, env.windows) }
  if home := env.home { return join_path(&home, &suffix, env.windows) }
 }
 return none
}
fn expand_path(path &string, env &Environment) ?string {
 mut expanded := ''
 mut i := 0
 for i < path.len {
  if (*path)[i] != `$` { expanded += (*path)[i..i+1]; i++; continue }
  i++
  if i == path.len { expanded += '$'; break }
  if (*path)[i] == `{` {
   i++
   tail := (*path)[i..]
   end := tail.index('}') or { expanded += r'${'; expanded += tail; break }
   name := (*path)[i..i+end]
   if value := env.variables[name] { expanded += value } else { return none }
   i += end + 1
  } else {
   start := i
   for i < path.len && (((*path)[i] >= `a` && (*path)[i] <= `z`) || ((*path)[i] >= `A` && (*path)[i] <= `Z`) || ((*path)[i] >= `0` && (*path)[i] <= `9`) || (*path)[i] == `_`) { i++ }
   if start == i { expanded += '$'; continue }
   name := (*path)[start..i]
   if value := env.variables[name] { expanded += value } else { return none }
  }
 }
 if expanded == '~' || expanded.starts_with('~/') || (env.windows && expanded.starts_with('~\\')) {
  if home := env.home { return home + expanded[1..] }
  return expanded
 }
 return expanded
}
fn is_absolute(path &string, windows bool) bool {
 if windows { return path.starts_with('\\\\') || (path.len >= 3 && (*path)[1] == `:` && (*path)[2] in [`/`, `\\`]) }
 return path.starts_with('/')
}
fn join_path(base &string, child &string, windows bool) string {
 if is_absolute(child, windows) { return child.clone() }
 separator := if windows { '\\' } else { '/' }
 if base.ends_with('/') || (windows && base.ends_with('\\')) { return *base + *child }
 return *base + separator + *child
}
fn path_components(path &string, windows bool) []string {
 text := if windows { path.replace('\\','/') } else { path.clone() }
 mut components := []string{}
 if text.starts_with('/') { components << '/' }
 for part in text.split('/') { if part != '' && part != '.' { components << part.clone() } }
 return components
}
fn path_ends_with(path &string, suffix &string, windows bool) bool {
 components := path_components(path,windows)
 ending := path_components(suffix,windows)
 if ending.len > components.len { return false }
 for i,part in ending { if part != components[components.len-ending.len+i] { return false } }
 return true
}
pub fn heading_entry(now Clock, format HourFormat) string {
 if format == .hour24 { return '# ${now.hour}:${now.minute:02}' }
 hour := if now.hour % 12 == 0 { 12 } else { now.hour % 12 }
 period := if now.hour >= 12 { 'PM' } else { 'AM' }
 return '# ${hour}:${now.minute:02} ${period}'
}
