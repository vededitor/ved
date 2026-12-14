#!/usr/bin/env python3
"""Record rank-78 source, function, callback, comment and ownership coverage."""
from repository_layout import repo_path
from pathlib import Path
import hashlib,json,re,sys
from source_inventory import inventory,mask_rust
from check_translation import declarations,check
from audit_ranks_94_96_98 import closure_sites
ROOT=Path(__file__).resolve().parents[1]
SOURCE='crates/recent_projects/src/recent_projects.rs'
COMMIT='1ee5d079e0c70319134f3579db345be210b808bb'
SHA='e56ebbb201df746bd36cc3d0aa6742687ad7aa98e88976a97c2a714b92a41c19'
FUNCTIONS={
100:['is_selectable_entry'],115:['get_open_folders'],180:['get_branch_for_worktree'],201:['default_open_in_new_window'],
208:['init','dispatch_global','GlobalDeferred.run','workspace_created','worktree_updated','WslFolderJob.run','open_recent_in_workspace'],
503:['add_wsl_distro','WslSettingsUpdate.apply'],540:['RecentProjects.on_before_dismiss'],
553:['new_recent_projects','RecentProjects.on_focus_out','RecentProjects.on_picker_dismiss','PendingJob.run','RecentProjects.apply_completion'],
613:['open'],641:['popover'],677:['RecentProjects.handle_toggle_open_menu'],693:['RecentProjects.handle_remove_selected'],733:['RecentProjects.handle_add_to_workspace'],
761:['RecentProjects.focus_handle'],767:['RecentProjects.render','RecentProjects.dispatch'],793:['new_delegate'],818:['RecentProjectsDelegate.set_workspaces'],
822:['RecentProjectsDelegate.filtered_entries_include_remote_project'],828:['RecentProjectsDelegate.entry_is_remote_project'],852:['delegate_name'],856:['RecentProjectsDelegate.placeholder_text'],
860:['RecentProjectsDelegate.match_count'],864:['RecentProjectsDelegate.selected_index'],868:['RecentProjectsDelegate.set_selected_index'],877:['RecentProjectsDelegate.can_select'],
888:['RecentProjectsDelegate.update_matches','trim_query'],1037:['RecentProjectsDelegate.confirm','Deferred.run'],1125:['RecentProjectsDelegate.dismissed'],1127:['RecentProjectsDelegate.no_matches_text'],
1136:['RecentProjectsDelegate.render_match','highlight_paths','RecentProjects.dispatch_binding'],1587:['RecentProjectsDelegate.render_footer','action_button','RecentProjects.dispatch_binding'],
1911:['icon_for_project_group'],1916:['icon_for_remote_connection'],1929:['highlights_for_path','file_name'],1984:['move_project_group_to_new_window','Deferred.run'],1999:['open_local_project'],
2033:['RecentProjectsDelegate.open_recent_projects','Deferred.run'],2121:['RecentProjects.add_paths_to_project','PendingJob.run','RecentProjects.apply_completion'],
2158:['RecentProjectsDelegate.replacement_index_after_deletion'],2196:['RecentProjectsDelegate.update_picker_after_recent_project_deletion'],
2221:['RecentProjects.delete_recent_project','PendingJob.run','RecentProjects.apply_completion'],2270:['RecentProjects.remove_open_folder'],2303:['RecentProjectsDelegate.remove_project_group','Deferred.run'],
2325:['RecentProjectsDelegate.is_current_workspace'],2340:['RecentProjectsDelegate.path_style_for_project_group'],2374:['RecentProjectsDelegate.is_active_project_group'],2381:['RecentProjectsDelegate.is_in_current_window_groups'],2387:['RecentProjectsDelegate.is_open_folder'],2414:['RecentProjectsDelegate.is_valid_recent_candidate']}
COMMENTS=[
(75,78,'types.v','// An open_folder entry indexes open_folders;', ['is_selectable_entry','RecentProjectsDelegate.render_match']),
(83,89,'types.v','// A project_group entry indexes groups', ['RecentProjectsDelegate.confirm','RecentProjectsDelegate.update_matches']),
(91,96,'types.v','// A recent_project entry indexes', ['RecentProjectsDelegate.open_recent_projects']),
(466,466,'registration.v','// Subscribe to worktree additions', ['init','worktree_updated']),
(472,474,'registration.v','// --dev-container worktrees', ['workspace_created']),
(588,589,'actions.v','// Do not block the UI on the database', ['new_recent_projects','PendingJob.run','RecentProjects.apply_completion']),
(931,931,'picker.v','// Build recent candidates', ['RecentProjectsDelegate.update_matches']),
(1068,1070,'actions.v','// Activate an already-loaded group first', ['Deferred.run']),
(1929,1929,'picker.v','// Compute the highlighted file name', ['highlights_for_path']),
(1938,1939,'picker.v','// Select positions inside this path', ['highlights_for_path']),
(1948,1949,'picker.v','// Subset again to the file name', ['highlights_for_path']),
(2158,2164,'picker.v','// Choose the nearest entry', ['RecentProjectsDelegate.replacement_index_after_deletion']),
(2254,2255,'actions.v','// Deleting recent projects updates', ['RecentProjects.apply_completion']),
(2350,2351,'picker.v',"// Prefer a loaded workspace's live connection", ['RecentProjectsDelegate.path_style_for_project_group']),
]
def write(suffix,data): (repo_path(ROOT, Path("docs") / (f'recent_projects_{suffix}.json'))).write_text(json.dumps(data,indent=2,ensure_ascii=False)+'\n')
def blob(raw):return hashlib.sha1(b'blob '+str(len(raw)).encode()+b'\0'+raw).hexdigest()
def record(path):
 raw=path.read_bytes();assert hashlib.sha256(raw).hexdigest()==SHA
 inv=inventory(path,True,True,True,True);inv['file']=SOURCE
 assert len(inv['functions'])==49 and len(inv['comments'])==43
 write('source_inventory',inv);declared=declarations('recentprojects')
 def targets(symbols):
  assert symbols and all(s in declared for s in symbols),symbols
  return {'v_symbols':symbols,'v_files':sorted({declared[s] for s in symbols})}
 functions=[]
 for f in inv['functions']:
  functions.append({**{k:f[k] for k in ('source_line','end_line','rust_owner','rust_name')},'status':'translated',**targets(FUNCTIONS[f['source_line']])})
 adapted={}
 for first,last,name,prefix,symbols in COMMENTS:
  lines=(ROOT/'modules/project/recentprojects'/name).read_text().splitlines();start=next(i for i,line in enumerate(lines) if line.lstrip().startswith(prefix))
  end=start+1
  while end<len(lines) and lines[end].lstrip().startswith('//'):end+=1
  text='\n'.join(lines[start:end]).lstrip()
  for line in range(first,last+1):adapted[line]={'translated_v_file':'recentprojects/'+name,'translated_comment':text,'implementation_symbols':symbols}
 ledger='recentprojects/source_comments.v';comments=[]
 output=['// SPDX-License-Identifier: GPL-3.0-or-later','// Copyright Zed Industries, Inc. Original production comments retained verbatim.','module recentprojects','']
 for i,c in enumerate(inv['comments'],1):
  marker=f"recent_projects.rs:L{c['line']}:C{i:03d}"
  output+=['// '+marker]+['// '+line for line in c['text'].splitlines()]+['']
  comments.append({'source_line':c['line'],'text':c['text'],'marker':marker,'v_file':ledger,**adapted[c['line']]})
 (repo_path(ROOT, ledger)).write_text('\n'.join(output).rstrip()+'\n')
 write('comment_preservation',{'source':SOURCE,'comments':comments})
 production=''.join(raw.decode().splitlines(keepends=True)[:2424]);masked,_=mask_rust(production)
 def mapped(line):
  f=next((f for f in inv['functions'] if f['source_line']<=line<=f['end_line']),None)
  return {'status':'translated',**targets(FUNCTIONS[f['source_line']] if f else ['init'])}
 ownership=('Scoped predicates/layout helpers borrow their receivers and parameters. Deferred, GlobalDeferred, PendingJob, WslFolderJob, WslSettingsUpdate and Binding are concrete owning capture payloads. '
 'NativeApi callbacks are capture-free; Host and Entity clones share sync.arc allocations. Native weak leases carry identity/generation, retain no strong entity and upgrade only while its generation is alive. '
 'Queued V jobs retain filesystem/app-state owners until completion and weak picker/workspace leases for UI updates. Move futures transfer Task plus actual Operation data; drop cancels and releases unfinished work; detach hands an owned capture payload to the executor. '
 'Menu/row callbacks own exact keys/path snapshots and shared focus owners. External executor bridges must call V run/apply methods after the current mutable entity update, never retain borrowed arguments or implement source-file decision logic.')
 macros=[{'source_line':masked[:m.start()].count('\n')+1,'rust_name':m[1]+'!',**mapped(masked[:m.start()].count('\n')+1)} for m in re.finditer(r'(?<!\w)((?:\w+::)*\w+)!\s*(?:\w+\s*)?[(\[{]',masked)]
 closures=[{'source_line':line,'source_parameters':production[start:end],'ownership':ownership,**mapped(line)} for line,start,end in closure_sites(masked)]
 asyncs=[{'source_line':masked[:m.start()].count('\n')+1,'ownership':ownership,**mapped(masked[:m.start()].count('\n')+1)} for m in re.finditer(r'\basync\s+(?:move\s+)?\{',masked)]
 derives=[{'source_line':masked[:m.start()].count('\n')+1,'status':'translated','v_files':['recentprojects/types.v'],
 'adaptation':'OpenFolderEntry, ProjectPickerEntry and StringMatch own independent cloned strings, path snapshots and arrays through IClone. Scalar ProjectPickerStyle remains copyable, comparable and formatted through V enum semantics; native connection values preserve their encoded external representation.'} for m in re.finditer(r'#\[derive\([^]]*\)\]',masked)]
 write('translation_map',{'source':SOURCE,'commit':COMMIT,'module':'recentprojects','functions':functions,'macros':macros,'closures':closures,'async_blocks':asyncs,'derives':derives,
 'ownership_adaptations':{'mode':'Unmodified V -ownership. No unsafe blocks or ownership-checker bypasses.','owners':ownership,'paths':'Lossless native path bytes, native OsStr lengths and external compact/lossy views are independently owned snapshots. Fuzzy offsets and highlights use bytes.','primitives':'Remote connection values preserve canonical external identity, display name and complete encoded options. Native adapters supply exact PathList ordering, path compaction, Unicode lowercase, fuzzy matching and native path-prefix semantics.','scalar_call':'The full module at V 4309b14 produced a moved-u64 diagnostic after the retain_entity function-pointer call. An ordinary retain_id := id scalar copy preserves documented copy semantics; owner paths continue to be checked.'}})
 cargo=path.parents[1]/'Cargo.toml';cargo_raw=cargo.read_bytes();assert b'license = "GPL-3.0-or-later"' in cargo_raw
 write('upstream',{'rank':78,'repository':'https://github.com/zed-industries/zed','commit':COMMIT,'path':SOURCE,'url':f'https://github.com/zed-industries/zed/blob/{COMMIT}/{SOURCE}',
 'sha256':SHA,'git_blob':blob(raw),'bytes':len(raw),'lines':raw.count(b'\n'),'production_sections':inv['production_sections'],'production_functions':49,'interface_declarations':0,'production_comments':43,
 'production_macros':len(macros),'closures':len(closures),'derives':len(derives),'separate_async_blocks':len(asyncs),'excluded_test_helpers':0,'excluded_inline_test_modules':inv['excluded_inline_test_modules'],
 'license':'GPL-3.0-or-later','license_source':'crates/recent_projects/Cargo.toml','cargo_git_blob':blob(cargo_raw)})
 assert check('recentprojects','recent_projects_translation_map.json','recent_projects_source_inventory.json',49)
 print(f'recentprojects: 43 comments, {len(macros)} macros, {len(closures)} closures, {len(asyncs)} async blocks recorded')
if __name__=='__main__':
 supplied=Path(sys.argv[1]);record(supplied/SOURCE if supplied.is_dir() else supplied)
