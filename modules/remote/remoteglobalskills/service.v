// SPDX-License-Identifier: GPL-3.0-or-later
module remoteglobalskills

import sync.arc

// Serves global skill metadata to the authenticated project client.
// Only frontmatter is sent; the body is read by the agent when used.
pub struct Skill implements IClone {pub: name string; description string; path string; disable_model_invocation bool}
pub struct SkillError implements IClone {pub: path string; message string}
pub type SkillResult = Skill | SkillError
pub struct CreateRequest implements Owned {pub: name string; description string; body string; disable_model_invocation bool}
pub struct ResolvedPath {pub: path ?string; is_skills_dir bool; is_linked bool}
// Typed operation token represents the existing agent_skills operation.
// The host must validate authentication, scope, paths and symlink policy
// using the canonical skill service before any filesystem mutation.
pub struct SkillOperation {pub: identity u64}
pub interface Fs {
 is_dir() bool
 load_frontmatter() []SkillResult
 validate_name(&string) !
 create_skill(CreateRequest) !string
 trash_direct_child(&string) !
 locate_global_skill_path(&string,bool) ResolvedPath
 apply_validated_operation(SkillOperation) !
}
pub interface Session {
 register_handlers()
 // The owner of the watcher cancels it when the directory disappears.
 start_watch(arc.Arc[Fs]) !WatchLease
 send_changed() !
}
pub struct WatchLease implements Drop {
pub:
 id u64
 cancel fn(u64)
}
fn (mut lease WatchLease) drop(){lease.cancel(lease.id)}
pub struct GlobalSkills {
 fs arc.Arc[Fs]
 session arc.Arc[Session]
mut:
 watch_tasks []WatchLease
}
pub fn new(fs arc.Arc[Fs],session arc.Arc[Session]) GlobalSkills {
 session.get().register_handlers()
 return GlobalSkills{fs:fs,session:session}
}
// Notify until directory removal; the next load starts a new watcher.
pub fn (mut service GlobalSkills) watch() ! {
 if service.watch_tasks.len==0{service.watch_tasks<<service.session.get().start_watch(service.fs.clone())!}
}
pub fn (mut service GlobalSkills) watch_finished(){service.watch_tasks.clear()}
pub fn (service &GlobalSkills) changed() ! {service.session.get().send_changed()!}
pub fn (mut service GlobalSkills) handle_get_global_skills() ![]SkillResult {
 if !service.fs.get().is_dir(){return []SkillResult{}}
 service.watch()!
 return service.fs.get().load_frontmatter()
}
pub fn (service &GlobalSkills) handle_create_global_skill(request CreateRequest) !string{
 service.fs.get().validate_name(&request.name)!
 return service.fs.get().create_skill(request)
}
// Only a normal direct child may be trashed. The filesystem adapter
// must additionally enforce the canonical global skills root.
pub fn valid_directory_name(name &string) bool {
 return name.len>0&&*name!='.'&&*name!='..'&&!name.contains('/')&&!name.contains('\\')&&!name.contains(':')&&!name.contains('\x00')
}
pub fn (service &GlobalSkills) handle_trash_global_skill(name &string) ! {
 if !valid_directory_name(name){return error('invalid skill directory name')}
 service.fs.get().trash_direct_child(name)!
}
pub fn (service &GlobalSkills) handle_resolve_global_skill_path(path &string,may_not_exist bool) ResolvedPath{
 return service.fs.get().locate_global_skill_path(path,may_not_exist)
}
pub fn (service &GlobalSkills) handle_apply_global_skill_file_operation(operation ?SkillOperation) !{
 value:=operation or {return error('missing operation')}
 service.fs.get().apply_validated_operation(value)!
}
