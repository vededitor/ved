// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/project/src/toolchain_store.rs.
module projecttoolchainstore
import json2
import modules.foundation.relpath
import sync.arc
pub struct Toolchain implements IClone {pub: name string path string as_json string language_name string}
pub fn (a &Toolchain) equals(b &Toolchain) bool {
 // language_core::Toolchain deliberately excludes hidden JSON from equality.
 return a.name==b.name && a.path==b.path && a.language_name==b.language_name
}

pub struct ProjectPath implements IClone {pub: worktree_id u64 path string}
pub enum ScopeKind {subproject project global}
pub struct ToolchainScope implements IClone {pub: kind ScopeKind = .global root string relative string}
pub struct UserToolchains implements IClone {pub: scope ToolchainScope pub mut: values []Toolchain}
pub struct ToolchainGroup implements IClone {pub: start_index u64 name string}
pub struct ToolchainList implements IClone {pub mut: toolchains []Toolchain default_index ?int groups []ToolchainGroup}
pub struct Toolchains implements IClone {pub:
 /// Auto-detected toolchains.
 toolchains ToolchainList
 /// Path of the project root at which we ran the automatic toolchain detection.
 root_path string
 user_toolchains []UserToolchains
}
pub enum Event {toolchain_activated custom_toolchains_modified}
pub struct Worktree implements IClone {pub: id u64 root string}
pub struct Language implements IClone {pub: name string manifest_name string supports_toolchains bool}
pub struct Environment implements IClone {pub: values map[string]string}
pub struct ProtoToolchain implements IClone {pub: name string path string raw_json string}
pub struct RpcRequest implements IClone {pub: project_id u64 worktree_id u64 language_name string path ?string abs_path string toolchain ?ProtoToolchain}
pub struct ListResponse implements IClone {pub: has_values bool toolchains []ProtoToolchain groups []ToolchainGroup relative_worktree_path ?string}
pub struct ActiveResponse implements IClone {pub: toolchain ?ProtoToolchain}
pub struct ResolveResponse implements IClone {pub: toolchain ?ProtoToolchain error_message ?string}
pub struct NativeLease implements Drop {pub: id u64 release fn (u64) @[required]}
@[markused]
pub fn (mut lease NativeLease) drop(){lease.release(lease.id)}
pub struct Handle implements Owned,IClone,Drop {owner arc.Arc[NativeLease] @[required]}
pub fn handle(id u64,release fn (u64)) Handle{return Handle{owner:arc.new(NativeLease{id:id,release:release})}}
pub fn (h &Handle) id() u64{return h.owner.get().id}
pub fn (h &Handle) clone() Handle{return Handle{owner:h.owner.clone()}}
@[markused]
pub fn (mut h Handle) drop(){h.owner.drop()}
// Callbacks await the imported operation; the native scheduler owns any pending
// task and its cancellation. Core selection, filtering, routing and state live here.
pub struct Host {pub:
 owner Handle @[required]
 worktree fn (&Handle,u64) ?Worktree = no_worktree
 language fn (&Handle,&string) !Language = no_language
 manifest_root fn (&Handle,&ProjectPath,&string) ?ProjectPath = no_manifest
 environment fn (&Handle,&string) Environment = no_environment
 list fn (&Handle,&Language,&string,&string,Environment) ToolchainList = no_list
 resolve fn (&Handle,&Language,string,Environment) !Toolchain = no_resolve
 activate_rpc fn (&Handle,RpcRequest) ! = no_activate_rpc
 list_rpc fn (&Handle,RpcRequest) !ListResponse = no_list_rpc
 active_rpc fn (&Handle,RpcRequest) !ActiveResponse = no_active_rpc
 resolve_rpc fn (&Handle,RpcRequest) !ResolveResponse = no_resolve_rpc
 emit fn (&Handle,Event) = no_emit
 register fn (&Handle,&string) = no_register
}
fn no_worktree(_ &Handle,_ u64) ?Worktree{return none}
fn no_language(_ &Handle,_ &string) !Language{return error('missing LanguageRegistry.language_for_name adapter')}
fn no_manifest(_ &Handle,_ &ProjectPath,_ &string) ?ProjectPath{return none}
fn no_environment(_ &Handle,_ &string) Environment{return Environment{}}
fn no_list(_ &Handle,_ &Language,_ &string,_ &string,env Environment) ToolchainList {drop_owned(env);return ToolchainList{}}
fn no_resolve(_ &Handle,_ &Language,path string,env Environment) !Toolchain {drop_owned(path);drop_owned(env);return error('missing toolchain lister resolve adapter')}
fn no_activate_rpc(_ &Handle,request RpcRequest) !{drop_owned(request);return error('missing ActivateToolchain RPC adapter')}
fn no_list_rpc(_ &Handle,request RpcRequest) !ListResponse{drop_owned(request);return error('missing ListToolchains RPC adapter')}
fn no_active_rpc(_ &Handle,request RpcRequest) !ActiveResponse{drop_owned(request);return error('missing ActiveToolchain RPC adapter')}
fn no_resolve_rpc(_ &Handle,request RpcRequest) !ResolveResponse{drop_owned(request);return error('missing ResolveToolchain RPC adapter')}
fn no_emit(_ &Handle,_ Event){}
fn no_register(_ &Handle,_ &string){}
fn under(path &string,prefix &string) bool{return prefix.len==0 || *path==*prefix || path.starts_with(*prefix+'/')}
fn relative_path(path &string) !string{parsed:=relpath.from_unix_str(path)!;return parsed.text()}

fn proto_toolchain(value &Toolchain) ProtoToolchain{return ProtoToolchain{name:value.name.clone(),path:value.path.clone(),raw_json:value.as_json.clone()}}
fn from_proto(value &ProtoToolchain,language &string) !Toolchain{_=json2.decode[json2.Any](value.raw_json)!;return Toolchain{name:value.name.clone(),path:value.path.clone(),as_json:value.raw_json.clone(),language_name:language.clone()}}
