// SPDX-License-Identifier: GPL-3.0-or-later
module skillssetup

import sync.arc

pub enum SkillSource { built_in global project_local }
pub enum SettingsFile { user project other }
pub enum LocationKind { local remote_global project }
pub enum PathStyle { unix windows }
pub struct NativeOwner implements Drop {
pub:
	id u64
	release fn (u64) @[required]
}
pub fn (mut owner NativeOwner) drop() { owner.release(owner.id) }
pub struct Skill {
pub:
	name string
	description string
	directory_path string
	skill_file_path string
	source SkillSource
	worktree_id u64
	load_warnings []string
}
pub fn (skill &Skill) clone() Skill {
	return Skill{name: skill.name.clone(), description: skill.description.clone(), directory_path: skill.directory_path.clone(),
		skill_file_path: skill.skill_file_path.clone(), source: skill.source, worktree_id: skill.worktree_id, load_warnings: skill.load_warnings.clone()}
}
pub struct Worktree {
pub:
	owner arc.Arc[NativeOwner]
	id u64
	abs_path string
	path_style PathStyle
}
fn (worktree &Worktree) matches(id u64, path &string) bool { return worktree.id == id && path_starts_with(worktree.path_style, path, &worktree.abs_path) }
pub struct Project {
pub:
	owner arc.Arc[NativeOwner]
	global_skills_remote bool
	remote_host ?string
	worktrees []Worktree
}
pub struct DeletedSkill {
pub:
	remote_project_id ?u64
	directory_path string
}
pub fn new_deleted_skill(skill &Skill, remote_project_id ?u64) DeletedSkill {
	return DeletedSkill{remote_project_id: if skill.source == .global { remote_project_id } else { none }, directory_path: skill.directory_path.clone()}
}
pub fn (item &DeletedSkill) clone() DeletedSkill { return DeletedSkill{remote_project_id: item.remote_project_id, directory_path: item.directory_path.clone()} }
pub struct SkillLocation {
pub:
	kind LocationKind
	project ?arc.Arc[NativeOwner]
	worktree ?arc.Arc[NativeOwner]
}
pub fn global_location(project ?arc.Arc[NativeOwner]) SkillLocation {
	reference := ProjectRef{owner: project}
	if reference.id() != none { return SkillLocation{kind: .remote_global, project: reference.clone_owner()} }
	return SkillLocation{}
}
pub fn (location &SkillLocation) project_id() ?u64 { if owner := location.project { return owner.get().id }; return none }
pub fn (location &SkillLocation) clone() SkillLocation {
	mut project := ?arc.Arc[NativeOwner](none)
	mut worktree := ?arc.Arc[NativeOwner](none)
	if owner := location.project { project = owner.clone() }
	if owner := location.worktree { worktree = owner.clone() }
	return SkillLocation{kind: location.kind, project: project, worktree: worktree}
}
struct ProjectRef {
 owner ?arc.Arc[NativeOwner]
}
fn (project &ProjectRef) id() ?u64 { if owner := project.owner { return owner.get().id }; return none }
fn (project &ProjectRef) clone_owner() ?arc.Arc[NativeOwner] { if owner := project.owner { return owner.clone() }; return none }
pub struct SettingsWindow {
pub:
	projects []Project
pub mut:
	active_project_index ?int
	current_file SettingsFile
	selected_worktree u64
	hidden_deleted_skills []DeletedSkill
	last_copied_skill_directory_path ?string
	original_window ?u64
	alive bool = true
	notifications int
	creator_open bool
	removed bool
}
pub fn remote_global_skills_project(window &SettingsWindow) ?arc.Arc[NativeOwner] {
	index := window.active_project_index or { return none }
	if index < 0 || index >= window.projects.len { return none }
	if !window.projects[index].global_skills_remote { return none }
	return window.projects[index].owner.clone()
}
fn path_starts_with(style PathStyle, path &string, prefix &string) bool {
	mut full := path.clone()
	mut root := prefix.clone()
	if style == .windows { full = full.replace('\\', '/'); root = root.replace('\\', '/') }
	root = root.trim_right('/')
	return full == root || full.starts_with('${root}/')
}
pub fn skill_location(skill &Skill, remote_project ?arc.Arc[NativeOwner], window &SettingsWindow) SkillLocation {
	if skill.source == .built_in { return SkillLocation{} }
	if skill.source == .global { return global_location(remote_project) }
	// Collab projects use the host's worktree ids, which can repeat, so also check the path.
	// The file path, unlike `directory_path`, is in the worktree's path style.
	for pi in 0 .. window.projects.len {
		for wi in 0 .. window.projects[pi].worktrees.len {
			if window.projects[pi].worktrees[wi].matches(skill.worktree_id, &skill.skill_file_path) {
				return SkillLocation{kind: .project, project: window.projects[pi].owner.clone(), worktree: window.projects[pi].worktrees[wi].owner.clone()}
			}
		}
	}
	return SkillLocation{}
}
pub struct SkillGroup {
pub:
	worktree_id u64
	skills []Skill
}
pub struct SkillIndex {
pub:
	global_skills []Skill
	remote_global_skills map[u64][]Skill
	project_skills []SkillGroup
}
fn hidden(window &SettingsWindow, key &DeletedSkill) bool {
	for i in 0 .. window.hidden_deleted_skills.len {
		if window.hidden_deleted_skills[i].remote_project_id == key.remote_project_id && window.hidden_deleted_skills[i].directory_path == key.directory_path { return true }
	}
	return false
}
fn filter_skills(skills &[]Skill, remote_id ?u64, window &SettingsWindow) []Skill {
	mut result := []Skill{}
	for i in 0 .. skills.len {
		skill := skills[i].clone()
		key := new_deleted_skill(&skill, remote_id)
		if !hidden(window, &key) { result << skill }
	}
	return result
}
pub fn displayed_skills(window &SettingsWindow, remote_id ?u64, index &SkillIndex) []Skill {
	match window.current_file {
		.user {
			if id := remote_id { if values := index.remote_global_skills[id] { return filter_skills(&values, remote_id, window) }; return []Skill{} }
			return filter_skills(&index.global_skills, remote_id, window)
		}
		.project {
			for i in 0 .. index.project_skills.len { if index.project_skills[i].worktree_id == window.selected_worktree { return filter_skills(&index.project_skills[i].skills, remote_id, window) } }
		}
		.other {}
	}
	return []Skill{}
}
pub struct EntryLookup { pub: entry ?u64 }
pub interface Services {
mut:
	load_local(path string) !string
	open_local_buffer(project_id u64, path string) !string
	encode_skill_share_link(content string) !string
	write_to_clipboard(content string) !
	project_entry_for_absolute_path(project_id u64, directory string) !EntryLookup
	trash_entry(project_id u64, entry_id u64) !
	trash_remote_global_skill(project_id u64, directory string) !
	trash_local(directory string, recursive bool, ignore_if_not_exists bool) !
	open_abs_path(original_window_id u64, path string) !
	log_error(message string)
}
pub struct MissingServices {}
pub fn (mut _ MissingServices) load_local(_ string) !string { return error('filesystem adapter unavailable') }
pub fn (mut _ MissingServices) open_local_buffer(_ u64, _ string) !string { return error('project buffer adapter unavailable') }
pub fn (mut _ MissingServices) encode_skill_share_link(_ string) !string { return error('skill share-link codec unavailable') }
pub fn (mut _ MissingServices) write_to_clipboard(_ string) ! { return error('clipboard adapter unavailable') }
pub fn (mut _ MissingServices) project_entry_for_absolute_path(_ u64, _ string) !EntryLookup { return error('project path adapter unavailable') }
pub fn (mut _ MissingServices) trash_entry(_ u64, _ u64) ! { return error('project trash adapter unavailable') }
pub fn (mut _ MissingServices) trash_remote_global_skill(_ u64, _ string) ! { return error('remote skill trash adapter unavailable') }
pub fn (mut _ MissingServices) trash_local(_ string, _ bool, _ bool) ! { return error('local trash adapter unavailable') }
pub fn (mut _ MissingServices) open_abs_path(_ u64, _ string) ! { return error('workspace open adapter unavailable') }
pub fn (mut _ MissingServices) log_error(message string) { eprintln(message) }

// Task values own the captured paths and strong project/worktree references;
// the application can schedule run() on its executor without borrowing a window.
pub struct ShareTask {
pub:
	location SkillLocation
	file_path string
	directory_path string
}
pub fn copy_skill_share_link(skill &Skill, remote_project ?arc.Arc[NativeOwner], window &SettingsWindow) ShareTask {
	return ShareTask{location: skill_location(skill, remote_project, window), file_path: skill.skill_file_path.clone(), directory_path: skill.directory_path.clone()}
}
pub fn (task ShareTask) run(mut window SettingsWindow, mut services Services) ! {
	content := if task.location.kind == .local {
		services.load_local(task.file_path.clone()) or { services.log_error('failed to read skill file ${task.file_path} for sharing: ${err}'); return err }
	} else {
		id := task.location.project_id() or { return error('remote skill location has no project owner') }
		services.open_local_buffer(id, task.file_path.clone()) or { services.log_error('failed to read skill file ${task.file_path} for sharing: ${err}'); return err }
	}
	link := services.encode_skill_share_link(content)!
	if !window.alive { return }
	services.write_to_clipboard(link)!
	window.last_copied_skill_directory_path = task.directory_path.clone()
	window.notifications++
}
pub struct TrashTask {
pub:
	location SkillLocation
	directory_path string
	deleted_skill DeletedSkill
}
pub fn trash_skill(skill &Skill, remote_project ?arc.Arc[NativeOwner], mut window SettingsWindow) ?TrashTask {
	project := ProjectRef{owner: remote_project}
	key := new_deleted_skill(skill, project.id())
	if hidden(&window, &key) { return none }
	window.hidden_deleted_skills << key.clone()
	window.notifications++
	return TrashTask{location: skill_location(skill, project.clone_owner(), &window), directory_path: skill.directory_path.clone(), deleted_skill: key}
}
fn (task &TrashTask) perform(mut services Services) ! {
	match task.location.kind {
		.local { services.trash_local(task.directory_path.clone(), true, true)! }
		.remote_global { id := task.location.project_id() or { return error('remote location missing project') }; services.trash_remote_global_skill(id, task.directory_path.clone())! }
		.project {
			project_id := task.location.project_id() or { return error('project location missing project') }
			entry := services.project_entry_for_absolute_path(project_id, task.directory_path.clone())!
			// Already deleted outside Zed.
			if id := entry.entry { services.trash_entry(project_id, id)! }
		}
	}
}
pub fn (task TrashTask) run(mut window SettingsWindow, mut services Services) ! {
	task.perform(mut services) or {
		services.log_error('failed to move skill directory ${task.directory_path} to trash: ${err}')
		if window.alive {
			for i in 0 .. window.hidden_deleted_skills.len {
				if window.hidden_deleted_skills[i].remote_project_id == task.deleted_skill.remote_project_id && window.hidden_deleted_skills[i].directory_path == task.deleted_skill.directory_path { window.hidden_deleted_skills.delete(i); break }
			}
			window.notifications++
		}
		return err
	}
}
pub struct DeletePrompt {
pub:
	message string
	detail string
	choices []string = ['Delete', 'Cancel']
}
pub struct SkillRow {
pub:
	skill Skill
	remote_project ?arc.Arc[NativeOwner]
	deleted_skill DeletedSkill
	scope string
	shared_scope string
	share_copied bool
	warning ?string
	group string
	share_icon string
	share_color string
	share_tooltip string = 'Copy Share Link'
	delete_tooltip string = 'Delete Skill'
	open_label string = 'Open'
	description_line_clamp int = 5
	share_visible_on_hover bool = true
	tab_index int
}
pub fn render_skill_row(skill &Skill, remote_project ?arc.Arc[NativeOwner], window &SettingsWindow) SkillRow {
	project_ref := ProjectRef{owner: remote_project}
	remote_id := project_ref.id()
	project := skill.source == .project_local
	copy_path := window.last_copied_skill_directory_path or { '' }
	copied := window.last_copied_skill_directory_path != none && copy_path == skill.directory_path
	mut warning := ?string(none)
	if skill.load_warnings.len > 0 { warning = skill.load_warnings[0].clone() }
	return SkillRow{skill: skill.clone(), remote_project: project_ref.clone_owner(), deleted_skill: new_deleted_skill(skill, remote_id),
		scope: if project { 'project' } else { 'global' }, shared_scope: if project { 'used in this project' } else if remote_id != none { 'on the remote machine' } else { 'on this machine' },
		share_copied: copied, warning: warning, group: 'group-${skill.name}', share_icon: if copied { 'check' } else { 'link' }, share_color: if copied { 'success' } else { 'muted' }}
}
fn (row &SkillRow) clone_project() ?arc.Arc[NativeOwner] { if owner := row.remote_project { return owner.clone() }; return none }
pub fn (row &SkillRow) share(window &SettingsWindow) ShareTask { return copy_skill_share_link(&row.skill, row.clone_project(), window) }
pub fn (row &SkillRow) delete_prompt(window &SettingsWindow, compact_directory &string) ?DeletePrompt {
	if hidden(window, &row.deleted_skill) { return none }
	return DeletePrompt{message: 'Delete the ${row.scope} skill "${row.skill.name}"?', detail: 'This will move ${*compact_directory} to the trash. This skill is shared with other agent tools ${row.shared_scope}, so it will no longer be available to them either.'}
}
pub fn (row &SkillRow) confirm_delete(answer ?int, mut window SettingsWindow) ?TrashTask {
	if answer != ?int(0) || !window.alive { return none }
	return trash_skill(&row.skill, row.clone_project(), mut window)
}
pub fn (row &SkillRow) open(mut window SettingsWindow, mut services Services) {
	original := window.original_window or { return }
	services.open_abs_path(original, row.skill.skill_file_path.clone()) or { services.log_error(err.msg()) }
	window.removed = true
}
pub struct SkillsPage {
pub:
	id string = 'skills-page'
	empty_message string
	header ?string
	rows []SkillRow
	divider_count int
	scrollable bool
	create_skill_button bool
	create_skill_label string = 'Create a Skill'
	create_skill_id string = 'open-skill-creator-empty'
}
pub fn render_skills_setup_page(window &SettingsWindow, index &SkillIndex) SkillsPage {
	remote := ProjectRef{owner: remote_global_skills_project(window)}
	remote_id := remote.id()
	skills := displayed_skills(window, remote_id, index)
	// The user tab otherwise looks the same for this machine and a remote one.
	mut host := ?string(none)
	if window.current_file == .user {
		if id := remote_id { for i in 0 .. window.projects.len { if window.projects[i].owner.get().id == id { if name := window.projects[i].remote_host { host = name.clone() }; break } } }
	}
	if skills.len == 0 {
		message := match window.current_file {
			.user { if name := host { 'No global skills installed on ${name}.' } else { 'No global skills installed.' } }
			.project { 'No project skills found.' }
			.other { 'No skills available for this context.' }
		}
		return SkillsPage{empty_message: message, create_skill_button: true}
	}
	mut rows := []SkillRow{}
	for i in 0 .. skills.len {
		project := remote.clone_owner()
		rows << render_skill_row(&skills[i], project, window)
	}
	mut header := ?string(none)
	if name := host { header = 'Global skills on ${name}' }
	return SkillsPage{header: header, rows: rows, divider_count: skills.len - 1, scrollable: true}
}
pub fn (mut window SettingsWindow) create_skill() { window.creator_open = true }
