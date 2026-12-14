// SPDX-License-Identifier: GPL-3.0-or-later
module projecttoolchainstore
import os
import sync
import sync.arc

pub fn init(host &Host){for name in ['ActivateToolchain','ListToolchains','ActiveToolchain','ResolveToolchain']{host.register(&host.owner,&name)}}
struct ActiveEntry implements IClone {path ProjectPath toolchain Toolchain}
struct LocalState implements Drop {host arc.Arc[Host] @[required] mut: mutex &sync.Mutex = sync.new_mutex() active []ActiveEntry}
@[markused]
fn (mut state LocalState) drop(){drop_owned(state.active);state.host.drop();state.mutex.destroy();unsafe{free(state.mutex)}}
pub struct LocalToolchainStore implements Owned,IClone,Drop {owner arc.Arc[LocalState] @[required]}
pub fn (store &LocalToolchainStore) clone() LocalToolchainStore{return LocalToolchainStore{owner:store.owner.clone()}}
@[markused]
pub fn (mut store LocalToolchainStore) drop(){store.owner.drop()}
struct RemoteState {host arc.Arc[Host] @[required] project_id u64}
pub struct RemoteToolchainStore implements Owned,IClone,Drop {owner arc.Arc[RemoteState] @[required]}
pub fn (store &RemoteToolchainStore) clone() RemoteToolchainStore{return RemoteToolchainStore{owner:store.owner.clone()}}
@[markused]
pub fn (mut store RemoteToolchainStore) drop(){store.owner.drop()}
pub enum Mode {local remote}
pub struct ToolchainStore implements Owned {mode Mode host arc.Arc[Host] @[required] local_store []LocalToolchainStore remote_store []RemoteToolchainStore mut: custom []UserToolchains pub mut: events []Event}
pub fn local(host arc.Arc[Host]) ToolchainStore{return ToolchainStore{mode:.local,local_store:[LocalToolchainStore{owner:arc.new(LocalState{host:host.clone()})}],host:host}}
pub fn remote(project_id u64,host arc.Arc[Host]) ToolchainStore{return ToolchainStore{mode:.remote,remote_store:[RemoteToolchainStore{owner:arc.new(RemoteState{host:host.clone(),project_id:project_id})}],host:host}}
pub fn (store &ToolchainStore) user_toolchains() []UserToolchains{return store.custom.clone()}
fn (store &ToolchainStore) scope_index(scope &ToolchainScope) int{for i,group in store.custom{if group.scope==*scope{return i}};return -1}
pub fn (mut store ToolchainStore) add_toolchain(toolchain Toolchain,scope ToolchainScope){
 index:=store.scope_index(&scope)
 if index<0{store.custom<<UserToolchains{scope:scope,values:[toolchain]}}else{for candidate in store.custom[index].values{if candidate.equals(&toolchain){return}};store.custom[index].values<<toolchain}
 store.custom.sort_with_compare(fn(a &UserToolchains,b &UserToolchains) int {if a.scope.kind!=b.scope.kind{return int(a.scope.kind)-int(b.scope.kind)};if a.scope.root!=b.scope.root{return if a.scope.root<b.scope.root{-1}else{1}};return if a.scope.relative==b.scope.relative{0}else if a.scope.relative<b.scope.relative{-1}else{1}})
 store.events<<Event.custom_toolchains_modified
 store.host.get().emit(&store.host.get().owner,.custom_toolchains_modified)
}
pub fn (mut store ToolchainStore) remove_toolchain(toolchain &Toolchain,scope &ToolchainScope){
 index:=store.scope_index(scope);if index<0{return}
 for i,candidate in store.custom[index].values{if candidate.equals(toolchain){store.custom[index].values.delete(i);store.events<<Event.custom_toolchains_modified;store.host.get().emit(&store.host.get().owner,.custom_toolchains_modified);return}}
}
pub fn (mut store ToolchainStore) activate_toolchain(path ProjectPath,toolchain Toolchain) bool {
 ok:=if store.mode==.local{store.local_store[0].activate_toolchain(path,toolchain)}else{store.remote_store[0].activate_toolchain(path,toolchain)}
 if ok{store.events<<Event.toolchain_activated};return ok
}
pub fn (store &ToolchainStore) resolve_toolchain(abs_path string,language string) !Toolchain {assert os.is_abs_path(abs_path);return if store.mode==.local{store.local_store[0].resolve_toolchain(abs_path,language)}else{store.remote_store[0].resolve_toolchain(abs_path,language)}}
pub fn (store &ToolchainStore) active_toolchain(path &ProjectPath,language &string) ?Toolchain{return if store.mode==.local{store.local_store[0].active_toolchain(path.worktree_id,&path.path,language)}else{store.remote_store[0].active_toolchain(path,language)}}
pub fn (store &ToolchainStore) list_toolchains(path &ProjectPath,language &string) ?Toolchains {
 host:=store.host.get();worktree:=host.worktree(&host.owner,path.worktree_id) or{return none}
 mut custom:=[]UserToolchains{}
 for group in store.custom{
  if group.scope.kind==.subproject && (group.scope.root!=worktree.root || !under(&group.scope.relative,&path.path)){continue}
  mut values:=[]Toolchain{};for item in group.values{if item.language_name==*language{values<<item.clone()}}
  custom<<UserToolchains{scope:group.scope.clone(),values:values}
 }
 detected:=if store.mode==.local{store.local_store[0].list_toolchains(path,language)}else{store.remote_store[0].list_toolchains(path,language)} or{return none}
 mut result:=detected.toolchains.clone();mut unique:=[]Toolchain{}
 for item in result.toolchains{mut exists:=false;for group in custom{for candidate in group.values{if candidate.equals(&item){exists=true;break}}};if !exists{unique<<item.clone()}}
 result.toolchains=unique
 return Toolchains{toolchains:result,root_path:detected.root_path.clone(),user_toolchains:custom}
}
pub fn (store &LocalToolchainStore) activate_toolchain(path ProjectPath,toolchain Toolchain) bool {
 state:=store.owner.get();mut locked:=unsafe{&LocalState(state)};locked.mutex.lock()
 mut index:=-1;for i,entry in locked.active{if entry.path==path && entry.toolchain.language_name==toolchain.language_name{index=i;break}}
 replacement:=ActiveEntry{path:path,toolchain:toolchain};if index<0{locked.active<<replacement}else{locked.active[index]=replacement}
 locked.mutex.unlock();state.host.get().emit(&state.host.get().owner,.toolchain_activated);return true
}
pub fn (store &LocalToolchainStore) active_toolchain(worktree_id u64,path &string,language &string) ?Toolchain {
 state:=store.owner.get();mut locked:=unsafe{&LocalState(state)};locked.mutex.lock();defer{locked.mutex.unlock()}
 mut best:=-1;mut longest:=-1
 for i,entry in locked.active{if entry.path.worktree_id==worktree_id && entry.toolchain.language_name==*language && under(path,&entry.path.path) && entry.path.path.len>longest{best=i;longest=entry.path.path.len}}
 if best<0{return none};return locked.active[best].toolchain.clone()
}
pub fn (store &LocalToolchainStore) list_toolchains(path &ProjectPath,language_name &string) ?Toolchains {
 host:=store.owner.get().host.get();language:=host.language(&host.owner,language_name) or{return none};if !language.supports_toolchains{return none}
 worktree:=host.worktree(&host.owner,path.worktree_id) or{return none}
 root:=host.manifest_root(&host.owner,path,&language.manifest_name) or {ProjectPath{worktree_id:worktree.id}}
 absolute:=os.join_path(worktree.root,root.path);env:=host.environment(&host.owner,&absolute)
 found:=host.list(&host.owner,&language,&worktree.root,&root.path,env)
 return Toolchains{toolchains:found,root_path:root.path.clone()}
}
pub fn (store &LocalToolchainStore) resolve_toolchain(path string,language_name string) !Toolchain {
 host:=store.owner.get().host.get();language:=host.language(&host.owner,&language_name) or{return error('Language ${language_name} not found: ${err.msg()}')}
 if !language.supports_toolchains{return error('Language ${language_name} does not support toolchains')}
 env:=host.environment(&host.owner,&path);return host.resolve(&host.owner,&language,path,env)
}
fn remote_request(state &RemoteState,path &ProjectPath,language &string) RpcRequest{return RpcRequest{project_id:state.project_id,worktree_id:path.worktree_id,language_name:language.clone(),path:path.path.clone()}}
pub fn (store &RemoteToolchainStore) activate_toolchain(path ProjectPath,toolchain Toolchain) bool {
 state:=store.owner.get();host:=state.host.get();request:=RpcRequest{project_id:state.project_id,worktree_id:path.worktree_id,language_name:toolchain.language_name.clone(),path:path.path.clone(),toolchain:proto_toolchain(&toolchain)}
 host.activate_rpc(&host.owner,request) or{return false};host.emit(&host.owner,.toolchain_activated);return true
}
pub fn (store &RemoteToolchainStore) list_toolchains(path &ProjectPath,language &string) ?Toolchains {
 state:=store.owner.get();host:=state.host.get();response:=host.list_rpc(&host.owner,remote_request(state,path,language)) or{return none};if !response.has_values{return none}
 mut values:=[]Toolchain{};for value in response.toolchains{if item:=from_proto(&value,language){values<<item}}
 rel:=response.relative_worktree_path or{''};root:=relative_path(&rel) or{return none}
 mut groups:=[]ToolchainGroup{};for group in response.groups{if sizeof(voidptr)==8 || group.start_index<=u64(0xffffffff){groups<<group.clone()}}
 return Toolchains{toolchains:ToolchainList{toolchains:values,groups:groups},root_path:root}
}
pub fn (store &RemoteToolchainStore) active_toolchain(path &ProjectPath,language &string) ?Toolchain {
 state:=store.owner.get();host:=state.host.get();response:=host.active_rpc(&host.owner,remote_request(state,path,language)) or{return none};value:=response.toolchain or{return none};return from_proto(&value,language) or{return none}
}
pub fn (store &RemoteToolchainStore) resolve_toolchain(path string,language string) !Toolchain {
 state:=store.owner.get();host:=state.host.get();response:=host.resolve_rpc(&host.owner,RpcRequest{project_id:state.project_id,language_name:language.clone(),abs_path:path})!
 if failure:=response.error_message{return error(failure)};value:=response.toolchain or{return error('Failed to resolve toolchain via RPC')};return from_proto(&value,&language) or{return error('Deserializing ResolveToolchain LSP response: ${err.msg()}')}
}
pub fn (mut store ToolchainStore) handle_activate_toolchain(request &RpcRequest) ! {
 value:=request.toolchain or{return error('Missing `toolchain` in payload')}
 // todo(windows)
 // Do we need to convert path to native string?
 toolchain:=from_proto(&value,&request.language_name)!
 raw:=request.path or{''};path:=relative_path(&raw)!
 store.activate_toolchain(ProjectPath{worktree_id:request.worktree_id,path:path},toolchain)
}
pub fn (store &ToolchainStore) handle_active_toolchain(request &RpcRequest) !ActiveResponse {
 raw:=request.path or{''};path:=relative_path(&raw)!
 value:=store.active_toolchain(&ProjectPath{worktree_id:request.worktree_id,path:path},&request.language_name) or{return ActiveResponse{}}
 return ActiveResponse{toolchain:proto_toolchain(&value)}
}
pub fn (store &ToolchainStore) handle_list_toolchains(request &RpcRequest) !ListResponse {
 raw:=request.path or{''};path:=relative_path(&raw)!
 found:=store.list_toolchains(&ProjectPath{worktree_id:request.worktree_id,path:path},&request.language_name) or{return ListResponse{relative_worktree_path:''}}
 mut values:=[]ProtoToolchain{};for value in found.toolchains.toolchains{values<<proto_toolchain(&value)}
 return ListResponse{has_values:true,toolchains:values,groups:found.toolchains.groups.clone(),relative_worktree_path:found.root_path.clone()}
}
pub fn (store &ToolchainStore) handle_resolve_toolchain(request &RpcRequest) ResolveResponse {
 value:=store.resolve_toolchain(request.abs_path.clone(),request.language_name.clone()) or{return ResolveResponse{error_message:err.msg()}}
 return ResolveResponse{toolchain:proto_toolchain(&value)}
}
pub struct LocalStore implements Owned {owner arc.Weak[LocalState] @[required]}
pub struct RemoteStore implements Owned {owner arc.Weak[RemoteState] @[required]}
pub struct EmptyToolchainStore {}
pub type LanguageStore = EmptyToolchainStore | LocalStore | RemoteStore
pub fn (store &ToolchainStore) as_language_toolchain_store() LanguageStore {
 if store.mode==.local{return LocalStore{owner:store.local_store[0].owner.downgrade()}}
 return RemoteStore{owner:store.remote_store[0].owner.downgrade()}
}
pub fn (store &'a ToolchainStore) as_local_store['a]() ?&'a LocalToolchainStore {if store.mode==.local{return &store.local_store[0]};return none}
pub fn (store &LocalStore) active_toolchain(worktree_id u64,path &string,language &string) ?Toolchain {
 owner:=store.owner.upgrade() or{return none};mut upgraded:=LocalToolchainStore{owner:owner};defer{upgraded.drop()};return upgraded.active_toolchain(worktree_id,path,language)
}
pub fn (store &RemoteStore) active_toolchain(worktree_id u64,path &string,language &string) ?Toolchain {
 owner:=store.owner.upgrade() or{return none};mut upgraded:=RemoteToolchainStore{owner:owner};defer{upgraded.drop()};return upgraded.active_toolchain(&ProjectPath{worktree_id:worktree_id,path:path.clone()},language)
}
pub fn (store &EmptyToolchainStore) active_toolchain(_ u64,_ &string,_ &string) ?Toolchain{return none}
