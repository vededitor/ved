module projecttoolchainstore
import sync.arc
const rust_language = 'Rust'
const source_path = 'src'
#include "@VMODROOT/modules/project/projecttoolchainstore/fixture.h"
fn C.toolchain_reset()
fn C.toolchain_release(u64)
fn C.toolchain_release_count() int
fn release_test(id u64){C.toolchain_release(id)}
fn fixture_worktree(_ &Handle,id u64) ?Worktree{if id!=1{return none};return Worktree{id:1,root:'/root'}}
fn fixture_language(_ &Handle,name &string) !Language{return Language{name:name.clone(),manifest_name:'Cargo.toml',supports_toolchains:*name=='Rust'}}
fn fixture_manifest(_ &Handle,path &ProjectPath,_ &string) ?ProjectPath{return ProjectPath{worktree_id:path.worktree_id,path:'src'}}
fn make_value(name string) Toolchain{return Toolchain{name:name.clone(),path:'/bin/'+name,as_json:'{}',language_name:'Rust'}}
fn fixture_list(_ &Handle,_ &Language,_ &string,_ &string,env Environment) ToolchainList{drop_owned(env);return ToolchainList{toolchains:[make_value('stable'),make_value('nightly')],groups:[ToolchainGroup{start_index:0,name:'rustup'}]}}
fn fixture_resolve(_ &Handle,language &Language,path string,env Environment) !Toolchain{drop_owned(env);return Toolchain{name:'resolved',path:path,as_json:'{}',language_name:language.name.clone()}}
fn make_host() arc.Arc[Host]{return arc.new(Host{owner:handle(1,release_test),worktree:fixture_worktree,language:fixture_language,manifest_root:fixture_manifest,list:fixture_list,resolve:fixture_resolve})}
fn test_activation_selects_nearest_ancestor(){
 mut store:=local(make_host())
 assert store.activate_toolchain(ProjectPath{worktree_id:1},make_value('root'))
 assert store.activate_toolchain(ProjectPath{worktree_id:1,path:'src'},make_value('sub'))
 selected:=store.active_toolchain(&ProjectPath{worktree_id:1,path:'src/main.rs'},&rust_language) or{panic('active')}
 assert selected.name=='sub'
 fallback:=store.active_toolchain(&ProjectPath{worktree_id:1,path:'src2/main.rs'},&rust_language) or{panic('root')}
 assert fallback.name=='root'
 assert store.active_toolchain(&ProjectPath{worktree_id:2,path:'src'},&rust_language)==none
 assert store.events.len==2
}
fn test_custom_toolchains_scope_dedup_and_events(){
 mut store:=local(make_host())
 store.add_toolchain(make_value('stable'),ToolchainScope{})
 store.add_toolchain(make_value('stable'),ToolchainScope{})
 assert store.events.len==1
 store.add_toolchain(make_value('custom'),ToolchainScope{kind:.subproject,root:'/root',relative:'src/lib'})
 store.add_toolchain(make_value('elsewhere'),ToolchainScope{kind:.subproject,root:'/other',relative:'src/lib'})
 listed:=store.list_toolchains(&ProjectPath{worktree_id:1,path:'src'},&rust_language) or{panic('list')}
 assert listed.toolchains.toolchains.len==1
 assert listed.toolchains.toolchains[0].name=='nightly'
 assert listed.root_path=='src'
 assert listed.user_toolchains.len==2
 stable:=make_value('stable');scope:=ToolchainScope{}
 store.remove_toolchain(&stable,&scope)
 assert store.events.len==4
 store.remove_toolchain(&stable,&scope)
 assert store.events.len==4
}
fn test_request_validation_and_response_projection(){
 mut store:=local(make_host())
 if _:=store.handle_activate_toolchain(&RpcRequest{}){assert false}else{assert err.msg().contains('Missing `toolchain`')}
 bad:=RpcRequest{language_name:'Rust',toolchain:ProtoToolchain{name:'invalid',raw_json:'{bad'}}
 if _:=store.handle_activate_toolchain(&bad){assert false}else{assert err.msg().len>0}
 store.handle_activate_toolchain(&RpcRequest{worktree_id:1,language_name:'Rust',path:'src',toolchain:ProtoToolchain{name:'chosen',path:'/bin/rust',raw_json:'{}'}}) or{panic(err)}
 response:=store.handle_active_toolchain(&RpcRequest{worktree_id:1,language_name:'Rust',path:'src/lib.rs'}) or{panic(err)}
 selected:=response.toolchain or{panic('missing')};assert selected.name=='chosen'
 missing:=store.handle_list_toolchains(&RpcRequest{worktree_id:99,language_name:'Rust'}) or{panic(err)}
 assert !missing.has_values
 if _:=store.resolve_toolchain('/bin/python','Python'){assert false}else{assert err.msg().contains('does not support toolchains')}
}
fn make_weak_store() LanguageStore{store:=local(make_host());return store.as_language_toolchain_store()}
fn test_weak_store_expiry_and_native_release(){
 C.toolchain_reset()
 weak:=make_weak_store()
 assert C.toolchain_release_count()==1
 match weak{LocalStore{assert weak.active_toolchain(1,&source_path,&rust_language)==none}else{assert false}}
}
fn remote_list(_ &Handle,request RpcRequest) !ListResponse{assert request.project_id==5;return ListResponse{has_values:true,toolchains:[ProtoToolchain{name:'good',path:'/x',raw_json:'{}'},ProtoToolchain{name:'bad',raw_json:'bad'}],relative_worktree_path:'src'}}
fn remote_resolve(_ &Handle,request RpcRequest) !ResolveResponse{drop_owned(request);return ResolveResponse{error_message:'remote denied'}}
fn test_remote_invalid_json_is_filtered(){
 store:=remote(5,arc.new(Host{owner:handle(2,release_test),worktree:fixture_worktree,list_rpc:remote_list,resolve_rpc:remote_resolve}))
 result:=store.list_toolchains(&ProjectPath{worktree_id:1},&rust_language) or{panic('list')}
 assert result.toolchains.toolchains.len==1
 if _:=store.resolve_toolchain('/x','Rust'){assert false}else{assert err.msg()=='remote denied'}
}
