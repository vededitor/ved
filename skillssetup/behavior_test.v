// vtest vflags: -ownership
module skillssetup
import sync.arc

fn release_owner(_ u64) {}
fn make_owner(id u64) arc.Arc[NativeOwner] { return arc.new(NativeOwner{id: id, release: release_owner}) }
fn sample_skill(source SkillSource) Skill {
 return Skill{name: 'example'.to_owned(), description: 'description'.to_owned(), directory_path: '/repo/.agents/skills/example'.to_owned(), skill_file_path: '/repo/.agents/skills/example/SKILL.md'.to_owned(), source: source, worktree_id: 7, load_warnings: ['warning'.to_owned()]}
}
struct TestServices {
mut:
 calls []string
 fail_trash bool
 entry_exists bool = true
 clipboard string
}
fn (mut s TestServices) load_local(path string) !string { s.calls << 'local:${path}'; return 'skill contents'.to_owned() }
fn (mut s TestServices) open_local_buffer(id u64, path string) !string { s.calls << 'buffer:${id}:${path}'; return 'remote contents'.to_owned() }
fn (mut s TestServices) encode_skill_share_link(content string) !string { return 'share:${content}' }
fn (mut s TestServices) write_to_clipboard(content string) ! { s.clipboard = content }
fn (mut s TestServices) project_entry_for_absolute_path(id u64, directory string) !EntryLookup { s.calls << 'entry:${id}:${directory}'; return EntryLookup{entry: if s.entry_exists { ?u64(9) } else { ?u64(none) }} }
fn (mut s TestServices) trash_entry(id u64, entry u64) ! { s.calls << 'trash-entry:${id}:${entry}'; if s.fail_trash { return error('denied') } }
fn (mut s TestServices) trash_remote_global_skill(id u64, directory string) ! { s.calls << 'trash-remote:${id}:${directory}'; if s.fail_trash { return error('denied') } }
fn (mut s TestServices) trash_local(directory string, recursive bool, ignore bool) ! { assert recursive && ignore; s.calls << 'trash-local:${directory}'; if s.fail_trash { return error('denied') } }
fn (mut s TestServices) open_abs_path(id u64, path string) ! { s.calls << 'open:${id}:${path}' }
fn (mut s TestServices) log_error(message string) { s.calls << 'error:${message}' }

fn test_location_disambiguates_collab_worktree_ids_using_file_path() {
 window := SettingsWindow{projects: [Project{owner: make_owner(1), worktrees: [Worktree{owner: make_owner(11), id: 7, abs_path: '/other'}]}, Project{owner: make_owner(2), worktrees: [Worktree{owner: make_owner(12), id: 7, abs_path: '/repo'}]}]}
 skill := sample_skill(.project_local)
 location := skill_location(&skill, none, &window)
 assert location.kind == .project
 assert (location.project_id() or { 0 }) == 2
 unix_path := '/repository/file'
 unix_prefix := '/repo'
 assert !path_starts_with(.unix, &unix_path, &unix_prefix)
 windows_path := 'C:\\repo\\skill\\SKILL.md'
 windows_prefix := 'C:\\repo'
 assert path_starts_with(.windows, &windows_path, &windows_prefix)
 key := new_deleted_skill(&skill, 99)
 assert key.remote_project_id == none
}
fn test_remote_share_row_keeps_original_machine_when_active_project_changes() {
 mut window := SettingsWindow{projects: [Project{owner: make_owner(1), global_skills_remote: true, remote_host: 'one'}, Project{owner: make_owner(2), global_skills_remote: true, remote_host: 'two'}], active_project_index: 0}
 skill := sample_skill(.global)
 remote := remote_global_skills_project(&window)
 row := render_skill_row(&skill, remote, &window)
 task := row.share(&window)
 window.active_project_index = 1
 mut services := TestServices{}
 task.run(mut window, mut services)!
 assert services.calls[0].starts_with('buffer:1:')
 assert services.clipboard == 'share:remote contents'
 assert (window.last_copied_skill_directory_path or { '' }) == skill.directory_path
 assert window.notifications == 1
 compact_path := '~/skills/example'
 prompt := row.delete_prompt(&window, &compact_path) or { panic('missing prompt') }
 assert prompt.message == 'Delete the global skill "example"?'
 assert prompt.detail.contains('on the remote machine')
 assert row.confirm_delete(1, mut window) == none
}
fn test_deletion_hides_once_and_restores_only_after_failure() {
 mut window := SettingsWindow{}
 skill := sample_skill(.global)
 task := trash_skill(&skill, none, mut window) or { panic('task missing') }
 assert window.hidden_deleted_skills.len == 1 && window.notifications == 1
 assert trash_skill(&skill, none, mut window) == none
 mut services := TestServices{fail_trash: true}
 mut failed := false
 task.run(mut window, mut services) or { failed = true }
 assert failed && window.hidden_deleted_skills.len == 0 && window.notifications == 2
 next := trash_skill(&skill, none, mut window) or { panic('retry missing') }
 services.fail_trash = false
 next.run(mut window, mut services)!
 assert window.hidden_deleted_skills.len == 1
 index := SkillIndex{global_skills: [skill.clone()]}
 assert displayed_skills(&window, none, &index).len == 0
 assert displayed_skills(&window, 2, &SkillIndex{remote_global_skills: {u64(2): [skill.clone()]}}).len == 1
}
fn test_already_deleted_project_entry_is_success_and_open_closes_settings() {
 mut window := SettingsWindow{projects: [Project{owner: make_owner(3), worktrees: [Worktree{owner: make_owner(4), id: 7, abs_path: '/repo'}]}], original_window: 8}
 skill := sample_skill(.project_local)
 task := trash_skill(&skill, none, mut window) or { panic('task missing') }
 mut services := TestServices{entry_exists: false}
 task.run(mut window, mut services)!
 assert services.calls.len == 1 && services.calls[0].starts_with('entry:3:')
 row := render_skill_row(&skill, none, &window)
 row.open(mut window, mut services)
 assert window.removed && services.calls.last().starts_with('open:8:')
}
fn test_page_contexts_empty_messages_warnings_and_dividers() {
 mut window := SettingsWindow{projects: [Project{owner: make_owner(4), global_skills_remote: true, remote_host: 'host'}], active_project_index: 0}
 empty := render_skills_setup_page(&window, &SkillIndex{})
 assert empty.create_skill_button && empty.empty_message == 'No global skills installed on host.'
 skill := sample_skill(.global)
 index := SkillIndex{remote_global_skills: {u64(4): [skill.clone(), skill.clone()]}, project_skills: [SkillGroup{worktree_id: 7, skills: [sample_skill(.project_local)]}]}
 page := render_skills_setup_page(&window, &index)
 assert page.rows.len == 2 && page.divider_count == 1 && page.scrollable
 assert (page.header or { '' }) == 'Global skills on host'
 assert (page.rows[0].warning or { '' }) == 'warning'
 window.current_file = .project
 window.selected_worktree = 7
 assert displayed_skills(&window, 4, &index).len == 1
 window.current_file = .other
 assert displayed_skills(&window, none, &index).len == 0
 window.create_skill()
 assert window.creator_open
}
