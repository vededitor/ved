// vtest vflags: -ownership
module journalcore

import sync.arc

fn test_paths_and_hour_formats() {
 env := Environment{home:'/home/u',variables:{'DOCS':'/docs'}}
 for path in ['relative','../relative'] { assert journal_dir(&path,&env)? == '/home/u/journal' }
 tilde := '~/notes'
 assert journal_dir(&tilde,&env)? == '/home/u/notes/journal'
 variable := r'${DOCS}/notes'
 assert journal_dir(&variable,&env)? == '/docs/notes/journal'
 missing := r'$MISSING'
 assert journal_dir(&missing,&env) == none
 assert heading_entry(Clock{hour:0,minute:3},.hour12) == '# 12:03 AM'
 assert heading_entry(Clock{hour:15,minute:3},.hour12) == '# 3:03 PM'
 assert heading_entry(Clock{hour:15,minute:3},.hour24) == '# 15:03'
}
fn test_task_reuses_worktree_and_appends_without_truncation() {
 workspace := arc.new(WorkspaceIdentity{id:7})
 app := arc.new(AppState{id:1})
 settings := JournalSettings{path:'/home/u'}
 env := Environment{home:'/home/u'}
 trees := [Worktree{root:'/home/u',directories:['journal']}]
 task := new_journal_entry(&settings,&env,Clock{year:2026,month:2,day:3,hour:15},&trees,workspace.downgrade(),app.clone())?
 assert !task.open_new_workspace
 assert task.entry_path == '/home/u/journal/2026/02/03.md'
 mut host := FixtureJournalHost{}
 task.run(mut host)!
 assert host.text == 'previous\n\n# 3:00 PM\n\n'
 assert host.opened_workspace == 7
 assert host.centered == 8
}
struct FixtureJournalHost { mut: text string = 'previous' opened_workspace u64 centered int }
fn (mut _ FixtureJournalHost) register_new_journal_entry_action() {}
fn (mut _ FixtureJournalHost) create_dir_all(_ &string) ! {}
fn (mut _ FixtureJournalHost) create_file_without_truncating(_ &string) ! {}
fn (mut _ FixtureJournalHost) open_workspace(_ &string, _ u64) !u64 { return 99 }
fn (mut h FixtureJournalHost) open_entry(id u64, _ &string, visible bool) !EditorResult { assert visible; h.opened_workspace=id;return EditorResult{editor_id:1} }
fn (mut h FixtureJournalHost) editor_len(_ u64) !int { return h.text.len }
fn (mut h FixtureJournalHost) select_end_and_center(_ u64, offset int) ! { h.centered=offset }
fn (mut h FixtureJournalHost) insert(_ u64, value &string) ! { h.text += *value }
