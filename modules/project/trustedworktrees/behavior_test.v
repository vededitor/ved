// vtest vflags: -ownership
module trustedworktrees

fn fixture_store() TrustedWorktreesStore {
 mut store:=new_store([]DbPaths{})
 store.add_worktree_store(StoreData{id:1,upstream:Client{name:'server',project_id:9},downstream:Client{name:'guest',project_id:8},worktrees:[
  Worktree{id:1,path:'/a'},Worktree{id:2,path:'/a/nested'},Worktree{id:3,path:'/ab'},
  Worktree{id:4,path:'/other/file',single_file:true},Worktree{id:5,path:'/tmp/internal',visible:false},
 ]})
 return store
}
fn test_restrictions_events_and_directory_hierarchy() {
 mut store:=fixture_store()
 assert !store.can_trust(1,1)
 assert !store.can_trust(1,1)
 assert store.take_events().len==1
 assert store.take_messages().len==2
 assert store.can_trust(1,5)
 assert !store.can_trust(1,4)
 store.trust(1,[worktree_trust(1)]) or {panic(err)}
 assert store.can_trust(1,1)
 assert store.can_trust(1,2)
 assert store.can_trust(1,4)
 assert !store.can_trust(1,3)
 assert store.has_restricted_worktrees(1)
 restricted:=store.restricted_worktrees(1)
 assert restricted.len==1 && restricted[0].id==3
}
fn test_absolute_grants_and_restriction_precedence() {
 mut store:=fixture_store()
 assert !store.can_trust(1,1)
 assert !store.can_trust(1,4)
 store.trust(1,[absolute_trust('/a')]) or {panic(err)}
 assert store.can_trust(1,4)
 assert store.can_trust(1,2)
 assert !store.can_trust(1,3)
 store.restrict(1,[worktree_trust(2)]) or {panic(err)}
 assert !store.can_trust(1,2)
 assert store.restrict(1,[absolute_trust('/a')]) == none
}
fn test_host_persistence_and_deleted_worktrees() {
 mut store:=new_store([DbPaths{host:'ssh:a',paths:['/persisted']}])
 store.add_worktree_store(StoreData{id:1,host:'ssh:a',worktrees:[Worktree{id:1,path:'/persisted'}]})
 store.add_worktree_store(StoreData{id:2,host:'ssh:b',worktrees:[Worktree{id:2,path:'/persisted'}]})
 assert store.can_trust(1,1)
 assert !store.can_trust(2,2)
 store.update_worktrees(2,[]Worktree{})
 assert !store.has_restricted_worktrees(2)
 snapshot:=store.trusted_paths_for_serialization()
 assert snapshot.len==1 && snapshot[0].host=='ssh:a' && snapshot[0].paths==['/persisted']
}
struct CasingFs {
 canonical string
 symlink string
 fail bool
}
fn (fs &CasingFs) is_symlink(path &string) !bool {
 if fs.fail {return error('uncheckable')}
 return *path==fs.symlink
}
fn (fs &CasingFs) canonicalize(path &string) !string {return fs.canonical.clone()}
fn test_windows_casing_conservative_resolution_and_race() {
 mut store:=new_store([DbPaths{paths:['C:\\users\\zed']}])
 store.add_worktree_store(StoreData{id:1,windows:true,worktrees:[]Worktree{}})
 path:='C:\\Users\\Zed\\project'
 fs:=FileSystem(CasingFs{canonical:'C:\\Users\\Zed'})
 job:=store.prepare_casing_resolution(1,&path)
 assert job.paths.len==1
 resolved:=job.resolve(&fs)
 assert resolved.len==1
 store.clear_trusted_paths()
 store.apply_casing_resolution(1,resolved)
 assert store.grants(1).len==0
 mut other:=new_store([DbPaths{paths:['C:\\users\\zed']}])
 other.add_worktree_store(StoreData{id:1,windows:true,worktrees:[Worktree{id:1,path:path.clone()}]})
 other.resolve_trusted_path_casing(1,&path,&fs)
 assert other.can_trust(1,1)
 symlink_fs:=FileSystem(CasingFs{canonical:'C:\\Users\\Zed',symlink:'C:/users'})
 persisted:='C:\\users\\zed'
 assert on_disk_spelling(&symlink_fs,&persisted)==none
 unc:='\\\\server\\share'
 assert on_disk_spelling(&fs,&unc)==none
}
fn test_case_prefix_boundaries_and_non_ascii() {
 a:='C:\\Users\\Zed\\file';b:='c:/users/zed'
 assert starts_with_ignoring_ascii_case(&a,&b)
 c:='C:\\Users\\Zedder'
 assert !starts_with_ignoring_ascii_case(&c,&b)
 upper:='C:/Ä';lower:='c:/ä'
 assert !starts_with_ignoring_ascii_case(&upper,&lower)
}
fn test_auto_trust_and_global_initialization() {
 mut store:=fixture_store()
 assert !store.can_trust(1,1)
 store.auto_trust_all()
 assert store.can_trust(1,1)
 store.trust_all=true
 assert store.can_trust(999,999)
 mut global:=TrustedWorktrees{}
 init(mut global,[]DbPaths{})
 init(mut global,[DbPaths{paths:['/ignored']}])
 global_store:=global.try_get_global() or {panic('missing global')}
 assert global_store.db.len==0
 proto:=worktree_trust(91).to_proto()
 restored:=from_proto(proto) or {panic('missing proto')}
 assert restored.worktree_id==91
}
