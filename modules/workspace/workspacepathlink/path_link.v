// SPDX-License-Identifier: GPL-3.0-or-later
module workspacepathlink

import sync.arc
import modules.foundation.utilpaths

pub enum PathMatching { exact heuristic }
pub enum PathStyle { unix windows }
pub enum BackgroundPathChecks { local_file_system project_path_resolution }
pub enum FoundBy { worktree_exact worktree_scan background_path_resolution }
pub struct PathWithPosition implements IClone { pub: path string row ?u32 column ?u32 }
pub struct Entry implements IClone { pub: path string file bool directory bool }
pub struct OpenTarget implements IClone {
pub:
 location PathWithPosition
 entry ?Entry
 directory bool
 found_by FoundBy
}
pub fn (target &OpenTarget) is_file() bool {if entry:=target.entry{return entry.file};return !target.directory}
pub fn (target &OpenTarget) is_dir() bool {if entry:=target.entry{return entry.directory};return target.directory}
pub fn (target &'a OpenTarget) path['a]() &'a PathWithPosition{return &target.location}
pub fn sanitize_path_text['a](text &'a string) &'a string {
 start:=first_unbalanced_open_paren(text) or{0}
 mut end:=text.len
 mut opens:=0;mut closes:=0
 for i in start .. end{if (*text)[i]==`(`{opens++}else if (*text)[i]==`)`{closes++}}
 for end>start{
  last:=(*text)[end-1]
  if last in [u8(`.`),`,`,`:`,`;`,`(`]{end--}
  else if last==`)`&&closes>opens{closes--;end--}
  else{break}
 }
 return &(*text)[start..end]
}
pub fn first_unbalanced_open_paren(text &string) ?int {
 mut balance:=0;mut first:=?int(none)
 for index in 0 .. text.len{
  c:=(*text)[index]
  if c==`(`{if balance==0{first=index+1};balance++}
  else if c==`)`{balance--;if balance<=0{balance=0;first=none}}
 }
 return if balance>0{first}else{none}
}
pub struct WorktreeSnapshot implements IClone {
pub:
 root string
 single_file bool
 root_entry ?Entry
 entries []Entry
}
pub struct WorktreeOwner implements Drop {
pub:
 id u64
 snapshot fn (u64) !WorktreeSnapshot @[required]
 release fn (u64) @[required]
}
pub fn (mut owner WorktreeOwner) drop(){owner.release(owner.id)}
pub struct Metadata { pub: directory ?bool }
pub struct ResolvedPath { pub: absolute_path ?string directory bool }
pub struct ProjectBackend implements Drop {
pub:
 id u64
 local bool
 style PathStyle
 local_style PathStyle
 canonicalize fn (u64,&string) !string @[required]
 metadata fn (u64,&string) !Metadata @[required]
 resolve_absolute fn (u64,&string) ?ResolvedPath @[required]
 home fn (u64) ?string @[required]
 release fn (u64) @[required]
}
pub fn (mut project ProjectBackend) drop(){project.release(project.id)}
pub struct WorkspaceSnapshot { pub: project arc.Arc[ProjectBackend] worktrees []arc.Arc[WorktreeOwner] }
pub struct WorkspaceOwner implements Drop {
pub:
 id u64
 snapshot fn (u64) !WorkspaceSnapshot @[required]
 release fn (u64) @[required]
}
pub fn (mut owner WorkspaceOwner) drop(){owner.release(owner.id)}
struct WorktreeCandidate implements IClone { owner arc.Arc[WorktreeOwner] snapshot WorktreeSnapshot priority int }
struct WorktreeCheck { owner arc.Arc[WorktreeOwner] paths []PathWithPosition }
pub struct ResolutionTask {
 project ?arc.Arc[ProjectBackend]
 mode BackgroundPathChecks
 matching PathMatching
 local_style PathStyle
 background_paths []PathWithPosition
 worktree_checks []WorktreeCheck
 candidate ?OpenTarget
 ready bool
}
pub fn resolve_open_target(workspace &arc.Weak[WorkspaceOwner],matching PathMatching,maybe_path &string,cwd ?string) ResolutionTask {
 return resolve_open_target_internal(workspace,matching,maybe_path,cwd,none)
}
pub fn resolve_open_target_internal(workspace &arc.Weak[WorkspaceOwner],matching PathMatching,maybe_path &string,cwd ?string,checks ?BackgroundPathChecks) ResolutionTask {
 strong:=workspace.upgrade() or{return ResolutionTask{ready:true}}
 host:=strong.get()
 snapshot:=host.snapshot(host.id) or{return ResolutionTask{ready:true}}
 local_style:=snapshot.project.get().local_style
 original:=PathWithPosition{path:maybe_path.clone()}
 parsed_native:=utilpaths.parse_position(maybe_path,to_style(local_style),utilpaths.UnicodeHooks{})
 parsed:=PathWithPosition{path:parsed_native.path.raw.clone(),row:parsed_native.row,column:parsed_native.column}
 mut potential:=[original.clone()]
 if original!=parsed{potential<<parsed.clone()}
 prefixes:=if matching==.heuristic{['a','b','.']}else{['.']}
 for prefix in prefixes{
  if stripped:=strip_prefix(&original.path,&prefix,local_style){potential<<with_path(&original,stripped)}
  if stripped:=strip_prefix(&parsed.path,&prefix,local_style){potential<<with_path(&parsed,stripped)}
 }
 mut candidates:=[]WorktreeCandidate{}
 for owner_index in 0 .. snapshot.worktrees.len{
  owner:=&snapshot.worktrees[owner_index]
  backend:=owner.get();tree:=backend.snapshot(backend.id) or{continue}
  mut priority:=2147483647
  if directory:=cwd{if child:=strip_prefix(&tree.root,&directory,local_style){priority=component_count(&child,local_style)}}
  candidates<<WorktreeCandidate{owner:owner.clone(),snapshot:tree,priority:priority}
 }
 // Stable ordering keeps the original worktree order for equal distance.
 for i in 1 .. candidates.len{mut j:=i;for j>0&&candidates[j-1].priority>candidates[j].priority{temporary:=candidates[j-1].clone();candidates[j-1]=candidates[j].clone();candidates[j]=temporary;j--}}
 mut worktree_checks:=[]WorktreeCheck{}
 mut is_cwd_in_worktree:=false
 mut target:=?OpenTarget(none)
 mut found:=false
 for candidate in candidates{
  tree:=candidate.snapshot.clone()
  mut relative_cwd:=?string(none)
  if directory:=cwd{if stripped:=strip_prefix(&directory,&tree.root,local_style){if relative:=relative_path(&stripped,local_style){if relative.len>0{is_cwd_in_worktree=true;relative_cwd=relative}}}}
  mut paths:=[]PathWithPosition{}
  for path in potential{
   mut path_to_check:=path.clone()
   if ends_with(&tree.root,&path.path,local_style){
    path_to_check=with_path(&path,tree.root.clone())
    if entry:=tree.root_entry{target=OpenTarget{location:path_to_check.clone(),entry:entry.clone(),found_by:.worktree_exact};found=true;break}
   }else if stripped:=strip_prefix(&path.path,&tree.root,local_style){path_to_check=with_path(&path,stripped)}
   mut normalized:=?string(none)
   if !absolute(&path_to_check.path,local_style){if relative:=relative_cwd{joined:=join(&relative,&path_to_check.path,local_style);if clean:=normalize(&joined,local_style){normalized=relative_path(&clean,local_style)}}}
   original_relative:=relative_path(&path_to_check.path,local_style)
   mut entry_index:=-1
   if !tree.single_file{
    if normal:=normalized{entry_index=find_entry(&tree,&normal,local_style)}
    if entry_index<0{if relative:=original_relative{entry_index=find_entry(&tree,&relative,local_style)}}
   }
   if entry_index>=0{
    entry:=&tree.entries[entry_index]
    target=OpenTarget{location:with_path(&path_to_check,join(&tree.root,&entry.path,local_style)),entry:entry.clone(),found_by:.worktree_exact};found=true;break
   }
   paths<<path_to_check
  }
  if found{break}
  if paths.len>0{worktree_checks<<WorktreeCheck{owner:candidate.owner.clone(),paths:paths}}
 }
 if target!=none&&is_cwd_in_worktree{return ResolutionTask{candidate:target,ready:true}}
 project:=snapshot.project.get()
 mode:=checks or{if project.local{BackgroundPathChecks.local_file_system}else{BackgroundPathChecks.project_path_resolution}}
 mut roots:=[]WorktreeSnapshot{}
 for candidate in candidates{roots<<candidate.snapshot.clone()}
 background_paths:=if mode==.local_file_system{local_paths_to_check(&potential,matching,clone_option(cwd),&roots,project.home(project.id),local_style)}else{project_paths_to_check(&potential,clone_option(cwd),project.style,local_style)}
 return ResolutionTask{project:snapshot.project.clone(),mode:mode,matching:matching,local_style:local_style,background_paths:background_paths,worktree_checks:worktree_checks,candidate:target}
}
pub fn (task ResolutionTask) run() ?OpenTarget {
 result:=finish_resolution(&task)
 // Awaiting consumes the task. Release its captured project and worktrees
 // explicitly because returned-option cleanup is incomplete in upstream V.
 drop_owned(task)
 return result
}
fn finish_resolution(task &ResolutionTask) ?OpenTarget {
 if task.ready{if result:=task.candidate{return result.clone()};return none}
 project_owner:=task.project or{return none};project:=project_owner.get()
 for index in 0 .. task.background_paths.len{
  path:=&task.background_paths[index]
  mut resolved:=?string(none);mut directory:=false
  if task.mode==.local_file_system{
   canonical:=project.canonicalize(project.id,&path.path) or{continue}
   is_dir:=project.metadata(project.id,&canonical) or{continue}
   directory=is_dir.directory or{continue};resolved=canonical
  }else{
   result:=project.resolve_absolute(project.id,&path.path) or{continue}
   resolved=clone_option(result.absolute_path);directory=result.directory
  }
  if absolute_path:=resolved{
   mut same:=false;if previous:=task.candidate{same=path_equal(&previous.location.path,&absolute_path,task.local_style)}
   if !same{return OpenTarget{location:with_path(path,absolute_path),directory:directory,found_by:.background_path_resolution}}
   break
  }
 }
 if previous:=task.candidate{return previous.clone()}
 if task.matching==.exact{return none}
 for check in task.worktree_checks{
  owner:=check.owner.get();tree:=owner.snapshot(owner.id) or{continue}
  for entry in tree.entries{
   for path in check.paths{if relative:=relative_path(&path.path,task.local_style){if ends_with(&entry.path,&relative,task.local_style){return OpenTarget{location:with_path(&path,join(&tree.root,&entry.path,task.local_style)),entry:entry.clone(),found_by:.worktree_scan}}}}
  }
 }
 return none
}
pub fn local_paths_to_check(paths &[]PathWithPosition,matching PathMatching,cwd ?string,trees &[]WorktreeSnapshot,home ?string,style PathStyle) []PathWithPosition {
 mut result:=[]PathWithPosition{}
 if directory:=cwd{for path in paths{if !absolute(&path.path,style){result<<with_path(path,join(&directory,&path.path,style))}}}
 for path in paths{
  tilde:='~'
  if starts_with(&path.path,&tilde,style){if stripped:=strip_prefix(&path.path,&tilde,style){if directory:=home{result<<with_path(path,join(&directory,&stripped,style))}}}
  else{
   if absolute(&path.path,style)||matching==.heuristic{result<<path.clone()}
   if !absolute(&path.path,style){for tree in trees{if !tree.single_file{result<<with_path(path,join(&tree.root,&path.path,style))}}}
  }
 }
 return result.clone()
}
pub fn project_paths_to_check(paths &[]PathWithPosition,cwd ?string,style PathStyle,local_style PathStyle) []PathWithPosition {
 mut result:=[]PathWithPosition{}
 if directory:=cwd{for path in paths{if normalized:=normalize_absolute_candidate(&directory,path,style,local_style){result<<normalized}}}
 for path in paths{tilde:='~';if starts_with(&path.path,&tilde,local_style)||absolute(&path.path,style){result<<path.clone()}}
 return result
}
pub fn normalize_absolute_candidate(cwd &string,path &PathWithPosition,style PathStyle,local_style PathStyle) ?PathWithPosition {
 if absolute(&path.path,style){return none}
 joined:=join(cwd,&path.path,local_style);normalized:=normalize(&joined,local_style) or{return none}
 return with_path(path,normalized)
}
fn with_path(original &PathWithPosition,path string) PathWithPosition{return PathWithPosition{path:path,row:original.row,column:original.column}}
fn to_style(style PathStyle) utilpaths.PathStyle{return if style==.windows{.windows}else{.unix}}
fn native(value &string,style PathStyle) utilpaths.Path{return utilpaths.path(value.clone(),to_style(style))}
fn absolute(value &string,style PathStyle) bool{path:=native(value,style);return utilpaths.is_absolute(&path)}
fn strip_prefix(value &string,prefix &string,style PathStyle) ?string{path:=native(value,style);root:=native(prefix,style);result:=utilpaths.path_strip_prefix(&path,&root) or{return none};return result.raw.clone()}
fn starts_with(value &string,prefix &string,style PathStyle) bool{path:=native(value,style);root:=native(prefix,style);return utilpaths.path_starts_with(&path,&root)}
fn ends_with(value &string,suffix &string,style PathStyle) bool{path:=native(value,style);end:=native(suffix,style);return utilpaths.path_ends_with(&path,&end)}
fn join(base &string,child &string,style PathStyle) string{left:=native(base,style);right:=native(child,style);result:=utilpaths.path_join(&left,&right);return result.raw.clone()}
fn normalize(value &string,style PathStyle) ?string{path:=native(value,style);result:=utilpaths.normalize_lexically(&path) or{return none};return result.raw.clone()}
fn path_equal(a &string,b &string,style PathStyle) bool{left:=native(a,style);right:=native(b,style);return utilpaths.path_equal(&left,&right)}
fn component_count(value &string,style PathStyle) int{path:=native(value,style);components:=utilpaths.components(&path);return components.values.len}
fn relative_path(value &string,style PathStyle) ?string{
 path:=native(value,style);components:=utilpaths.components(&path)
 mut normalized:=[]string{}
 for part in components.values{
  match part.kind {
   .root,.prefix{return none}
   .current{}
   .parent{if normalized.len==0{return none};normalized.delete_last()}
   .normal{normalized<<(*value)[part.start..part.end]}
  }
 }
 return normalized.join('/')
}
fn find_entry(tree &WorktreeSnapshot,path &string,style PathStyle) int{for i,entry in tree.entries{if path_equal(&entry.path,path,style){return i}};return -1}

fn clone_option(value ?string) ?string {if text:=value{return text.clone()};return none}
