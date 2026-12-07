module workspacepathlink
import sync.arc

fn release_owner(id u64){assert id>0}
fn snapshot_tree(id u64) !WorktreeSnapshot {
 if id==2{return WorktreeSnapshot{root:'/projects/long/child',root_entry:Entry{directory:true},entries:[Entry{path:'same.rs',file:true}]}}
 if id==3{return WorktreeSnapshot{root:'/projects/app',root_entry:Entry{directory:true},entries:[Entry{path:'same.rs',file:true}]}}
 return WorktreeSnapshot{root:'/repo',root_entry:Entry{directory:true},entries:[Entry{path:'src/main.rs',file:true},Entry{path:'src/lib.v',file:true},Entry{path:'other/main.rs',file:true}]}
}
fn canonicalize_test(id u64,path &string) !string {
 if id==5{panic('cwd worktree match should return before filesystem checks')}
 if id==4&&*path=='src/lib.v'{return '/other/lib.v'}
 if id==6&&*path=='src/lib.v'{return '/repo/src/lib.v'}
 return error('not a file')
}
fn metadata_test(id u64,path &string) !Metadata{assert id>0&&path.len>0;return Metadata{directory:false}}
fn resolve_test(id u64,path &string) ?ResolvedPath{
 if id==3&&*path==r'C:\repo\main.rs'{return ResolvedPath{absolute_path:r'C:\repo\main.rs',directory:false}}
 return none
}
fn home_test(id u64) ?string {assert id>0;return '/home/user'}
fn snapshot_workspace(id u64) !WorkspaceSnapshot{
 mut trees:=[]arc.Arc[WorktreeOwner]{}
 if id==2{trees<<arc.new(WorktreeOwner{id:2,snapshot:snapshot_tree,release:release_owner});trees<<arc.new(WorktreeOwner{id:3,snapshot:snapshot_tree,release:release_owner})}
 else if id!=3{trees<<arc.new(WorktreeOwner{id:1,snapshot:snapshot_tree,release:release_owner})}
 return WorkspaceSnapshot{project:arc.new(ProjectBackend{id:id,local:id!=3,style:if id==3{.windows}else{.unix},local_style:.unix,canonicalize:canonicalize_test,metadata:metadata_test,resolve_absolute:resolve_test,home:home_test,release:release_owner}),worktrees:trees}
}
fn workspace(id u64) arc.Arc[WorkspaceOwner]{return arc.new(WorkspaceOwner{id:id,snapshot:snapshot_workspace,release:release_owner})}
fn resolve_for(id u64,matching PathMatching,text string,cwd ?string) ?OpenTarget{
 owner:=workspace(id);weak:=owner.downgrade();task:=resolve_open_target(&weak,matching,&text,cwd);return task.run()
}
fn test_sanitizer_borrows_utf8_text_and_balances_parentheses(){
 text:='prefix(目录/file.rs.,'.to_owned()
 clean:=sanitize_path_text(&text)
 assert *clean=='目录/file.rs'
 assert text.starts_with('prefix(')
 balanced:='directory(file).rs;'.to_owned()
 assert *sanitize_path_text(&balanced)=='directory(file).rs'
 assert first_unbalanced_open_paren(&balanced)==none
 nested:='x(outer(inner'.to_owned()
 assert first_unbalanced_open_paren(&nested)==?int(2)
}
fn test_exact_and_heuristic_matching_keep_position_and_scan_order(){
 assert resolve_for(1,.exact,'main.rs',none)==none
 scanned:=resolve_for(1,.heuristic,'main.rs:12:3',none) or {panic('suffix scan')}
 assert scanned.location.path=='/repo/src/main.rs'&&scanned.location.row==?u32(12)&&scanned.location.column==?u32(3)
 assert scanned.found_by==.worktree_scan&&scanned.is_file()&&!scanned.is_dir()
 exact:=resolve_for(1,.exact,'src/lib.v',none) or {panic('exact')}
 assert exact.found_by==.worktree_exact
 normalized:=resolve_for(1,.exact,'./src/../src/lib.v',none) or {panic('normalized relative path')}
 assert normalized.location.path=='/repo/src/lib.v'
 assert resolve_for(1,.exact,'a/src/lib.v',none)==none
 diff:=resolve_for(1,.heuristic,'a/src/lib.v',none) or {panic('git prefix')}
 assert diff.location.path=='/repo/src/lib.v'&&diff.found_by==.worktree_exact
}
fn test_worktree_cwd_and_background_candidate_precedence(){
 background:=resolve_for(4,.heuristic,'src/lib.v',none) or {panic('filesystem candidate')}
 assert background.found_by==.background_path_resolution&&background.location.path=='/other/lib.v'
 same:=resolve_for(6,.heuristic,'src/lib.v',none) or {panic('same canonical path')}
 assert same.found_by==.worktree_exact
 cwd:=resolve_for(5,.exact,'lib.v','/repo/src') or {panic('cwd lookup')}
 assert cwd.location.path=='/repo/src/lib.v'&&cwd.found_by==.worktree_exact
 root:=resolve_for(1,.exact,'repo',none) or {panic('root')}
 assert root.is_dir()&&!root.is_file()
}
fn test_nearest_worktree_sort_and_remote_windows_path_style(){
 nearest:=resolve_for(2,.exact,'same.rs','/projects') or {panic('nearest')}
 assert nearest.location.path=='/projects/app/same.rs'
 remote:=resolve_for(3,.exact,r'C:\repo\main.rs',none) or {panic('remote windows path')}
 assert remote.location.path==r'C:\repo\main.rs'&&remote.found_by==.background_path_resolution
 paths:=[PathWithPosition{path:r'C:\repo\main.rs'},PathWithPosition{path:'relative.rs'},PathWithPosition{path:'~/file.rs'}]
 checked:=project_paths_to_check(&paths,'/cwd',.windows,.unix)
 assert checked.len==4&&checked[0].path=='/cwd/relative.rs'&&checked[1].path=='/cwd/~/file.rs'&&checked[2].path==r'C:\repo\main.rs'
}
fn test_local_candidate_order_home_and_single_file_exclusion(){
 paths:=[PathWithPosition{path:'file.rs',row:7},PathWithPosition{path:'~/notes.rs'}]
 trees:=[WorktreeSnapshot{root:'/repo'},WorktreeSnapshot{root:'/single.rs',single_file:true}]
 checked:=local_paths_to_check(&paths,.exact,'/cwd',&trees,'/home/user',.unix)
 assert checked.len==4
 assert checked[0].path=='/cwd/file.rs'&&checked[1].path=='/cwd/~/notes.rs'
 assert checked[2].path=='/repo/file.rs'&&checked[2].row==?u32(7)
 assert checked[3].path=='/home/user/notes.rs'
}
fn expired_workspace() arc.Weak[WorkspaceOwner]{owner:=workspace(1);return owner.downgrade()}
fn prepared_task() ResolutionTask{owner:=workspace(1);weak:=owner.downgrade();text:='main.rs'.to_owned();return resolve_open_target(&weak,.heuristic,&text,none)}
fn project_weak(task &ResolutionTask) arc.Weak[ProjectBackend]{project:=task.project or {panic('project')};return project.downgrade()}
fn test_expired_workspace_and_task_shared_owner_lifetimes(){
 expired:=expired_workspace();text:='main.rs'.to_owned()
 empty:=resolve_open_target(&expired,.heuristic,&text,none)
 assert empty.run()==none
 task:=prepared_task();weak:=project_weak(&task)
 worktree_weak:=task.worktree_checks[0].owner.downgrade()
 result:=task.run() or {panic('retained project and worktree')}
 assert result.location.path=='/repo/src/main.rs'
 assert weak.upgrade()==none
 assert worktree_weak.upgrade()==none
}
