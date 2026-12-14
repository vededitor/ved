#!/usr/bin/env python3
"""Regenerate exact rank-41 source identity and translation/comment site records.

Usage: python3 scripts/record_worktree_picker_translation.py /path/to/pinned/zed
Inventories are coverage evidence; behavior and ownership checks are separate.
"""
from repository_layout import repo_path
from pathlib import Path
import hashlib,json,re,sys
from source_inventory import inventory,mask_rust
from check_translation import declarations,check,check_ranked_comments_and_macros
from audit_ranks_94_96_98 import closure_sites
ROOT=Path(__file__).resolve().parents[1]
SOURCE='crates/git_ui_core/src/worktree_picker.rs'
COMMIT='1ee5d079e0c70319134f3579db345be210b808bb'
SHA='d1004256f8731ca08b82ee8abca337ac121fbc534263c856c90e36f4beecf2ee'
BLOB='7328c699f4946b8cd6e1fd5836a255077a4ba8ac'
EXTRAS={
'new_inner':['WorktreePicker.poll_initial','WorktreePicker.poll_group','WorktreePicker.event','WorktreePicker.poll'],
'load_delta_checkouts':['WorktreePicker.poll_group','checkout_branch_name','poll_branch','fill_branch_jobs'],
'load_source_checkout':['poll_source','source_fallback','source_head'],
'source_checkout_path':['poll_source','source_fallback'],
'verified_source_checkout':['poll_source','source_head'],
'checkout_branch_name':['poll_branch'],
'update_matches':['WorktreePickerDelegate.poll_matches'],
'delete_worktree':['WorktreePickerDelegate.poll_delete','WorktreePickerDelegate.clear_deleting'],
'remove_worktree_from_window':['WorktreePickerDelegate.poll_remove'],
'confirm':['WorktreePickerDelegate.begin_open_checkout','WorktreePickerDelegate.poll_open','WorktreePickerDelegate.finish_creation','OpenTask.close'],
'open_remote_worktree':['WorktreePickerDelegate.poll_remote'],
'open_worktree_paths_in_new_window':['WorktreePickerDelegate.poll_open','open_remote_worktree'],
'render':['WorktreePicker.handle_modifiers_changed','WorktreePicker.delete_selected','WorktreePicker.mouse_down_out','WorktreePicker.open_setup_tasks'],
'render_match':['WorktreePickerDelegate.click_open_new_window','WorktreePickerDelegate.hover_delete','WorktreePickerDelegate.click_delete','WorktreePickerDelegate.remove_worktree_from_window'],
'render_footer':['WorktreePicker.dispatch_button'],
'searchbar_trailer':['WorktreePickerDelegate.setup_tasks'],
'ensure_checkout_available':['WorktreePickerDelegate.poll_open'],
'current_branch_name':['poll_branch','poll_source'],
'configured_worktree':['poll_source'],
}
COMMENTS={
55:('actions.v','WorktreePickerDelegate.delete_worktree','L55-L57','DeleteWorktree deletes the selected Git worktree; ForceDeleteWorktree uses\nthe same path with force enabled. Both retain the active-worktree guards.'),
57:('actions.v','WorktreePickerDelegate.delete_worktree','L55-L57','DeleteWorktree deletes the selected Git worktree; ForceDeleteWorktree uses\nthe same path with force enabled. Both retain the active-worktree guards.'),
1049:('state.v','WorktreePickerDelegate.other_open_workspaces','L1049-L1050','The first Picker update can run during the active workspace\'s update. Wait\nfor the Git list before listing siblings so a Git-target row is not duplicated.'),
1050:('state.v','WorktreePickerDelegate.other_open_workspaces','L1049-L1050','The first Picker update can run during the active workspace\'s update. Wait\nfor the Git list before listing siblings so a Git-target row is not duplicated.'),
1139:('state.v','WorktreePickerDelegate.observe_window_workspaces','L1139-L1139','Workspace membership changes through WorktreePathsChanged without a\nMultiWorkspace event, so subscribe to every project in this window.'),
1431:('state.v','WorktreePickerDelegate.workspace_for_open_worktree','L1431-L1432','Find another workspace in this window with the path visible; never return\nthe picker\'s own workspace or a worktree already active in its project.'),
1432:('state.v','WorktreePickerDelegate.workspace_for_open_worktree','L1431-L1432','Find another workspace in this window with the path visible; never return\nthe picker\'s own workspace or a worktree already active in its project.'),
1790:('matches.v','WorktreePickerDelegate.poll_matches','L1790-L1790','Fuzzy hits arrive ranked: the first field hit fixes the row\'s rank.\nLater hits of the other field only add its independent highlights.'),
}
def write(stem,value):
 (repo_path(ROOT, Path("docs") / (f'worktree_picker_{stem}.json'))).write_text(json.dumps(value,indent=2,ensure_ascii=False)+'\n')
def blob(data):return hashlib.sha1(b'blob '+str(len(data)).encode()+b'\0'+data).hexdigest()
def record(source_root):
 source=source_root/SOURCE;raw=source.read_bytes()
 assert hashlib.sha256(raw).hexdigest()==SHA and blob(raw)==BLOB
 assert len(raw)==225953 and raw.count(b'\n')==5769
 inv=inventory(source,True,True,True,True);inv['file']=SOURCE
 assert len(inv['functions'])==67 and len(inv['comments'])==8 and inv['production_sections']==[{'start_line':1,'end_line':2820}]
 write('source_inventory',inv);declared=declarations('worktreepicker')
 def names(f):
  owner=f['rust_owner'];name=f['rust_name']
  if owner=='free':symbol=name
  elif 'WorktreePickerDelegate' in owner:symbol='name' if name=='name' else 'WorktreePickerDelegate.'+name
  elif 'DeleteWorktreeTooltip' in owner:symbol='new_delete_worktree_tooltip' if name=='new' else 'DeleteWorktreeTooltip.'+name
  elif 'WorktreeRemoveForceDeletePrompt' in owner:symbol='WorktreeRemoveForceDeletePrompt.'+name
  elif 'WorktreeEntry' in owner:symbol='WorktreeEntry.'+name
  elif name in ('new','new_modal','new_inner'):symbol=name
  else:symbol='WorktreePicker.'+name
  extras=EXTRAS.get(name,[]) if not ('DeleteWorktreeTooltip' in owner) else []
  return [symbol]+extras
 def targets(symbols):
  assert all(s in declared for s in symbols),[s for s in symbols if s not in declared]
  return {'v_symbols':symbols,'v_files':sorted({declared[s] for s in symbols})}
 def enclosing(line):
  candidates=[f for f in inv['functions'] if f['source_line']<=line<=f['end_line']]
  return min(candidates,key=lambda f:f['end_line']-f['source_line']) if candidates else inv['functions'][0]
 functions=[{**{k:f[k] for k in ['rust_owner','rust_name','source_line','end_line']},'status':'translated',**targets(names(f))} for f in inv['functions']]
 production=''.join(raw.decode().splitlines(keepends=True)[:2820]);masked,_=mask_rust(production)
 ownership='Read-only operations borrow & records; mutable updates use mut receivers. Closure captures are explicit owning continuation records holding unique TaskLease values, owned strings/arrays, an Arc-backed Host and weak workspace identity. Shared entities clone Arc allocation identity; WeakEntity upgrades cannot revive dropped entities. Replaced fuzzy/group tasks cancel on Drop; detached operations release their native task lease without cancelling the executing future.'
 macros=[]
 for match in re.finditer(r'(?<!\w)((?:\w+::)*\w+)!\s*(?:\w+\s*)?[(\[{]',masked):
  line=masked[:match.start()].count('\n')+1
  symbols=['WorktreePicker.delete_selected'] if line<70 else names(enclosing(line))
  macros.append({'source_line':line,'rust_name':match[1]+'!','status':'translated',**targets(symbols)})
 closures=[{'source_line':line,'source_parameters':production[a:b],'status':'translated','ownership':ownership,**targets(names(enclosing(line)))} for line,a,b in closure_sites(masked)]
 asyncs=[]
 for match in re.finditer(r'\basync\s+(?:move\s+)?\{',masked):
  line=masked[:match.start()].count('\n')+1
  asyncs.append({'source_line':line,'status':'translated','ownership':ownership,**targets(names(enclosing(line)))})
 derives=[]
 for match in re.finditer(r'#\[derive\([^]]*\)\]',masked):
  derives.append({'source_line':masked[:match.start()].count('\n')+1,'status':'translated','v_files':['worktreepicker/types.v'],'adaptation':'Rust Clone for WorktreeEntry/OpenWorkspace/GroupCheckout maps to IClone owned snapshots. Host/Entity sharing is explicit Arc.clone; WeakEntity uses Weak.clone. Unique tasks and subscriptions do not implement Clone.'})
 write('translation_map',{'source':SOURCE,'commit':COMMIT,'module':'worktreepicker','functions':functions,'macros':macros,'closures':closures,'async_blocks':asyncs,'derives':derives,'ownership_adaptations':{'mode':'V -ownership; owning inferred aggregates plus Owned/Drop resource markers. No unsafe code or ownership checker bypass.','borrows':'Read-only access uses reference parameters. The pinned compiler accepted an imported borrowed-field live-mutation probe, so PathAnchor and WorktreeRows return explicitly owned snapshots and no delegate/reference accessor is exposed. Original naming callers use the same selected path synchronously, preserving their behavior without a dangling view.','native':'Host and Entity use sync.arc strong ownership; WeakEntity uses weak references. Remote continuations adopt distinct session/project/window lease owners across awaits and release them on success and failure. Delete continuations explicitly retain their repository Entity across the prompt and force retry. Primary closed-checkout opens capture an independent WeakEntity for the MultiWorkspace root and re-upgrade it for opening and activation even if the source workspace dies. Each native task and subscription has a unique releasing lease. Native pointer IDs are routing tokens beneath these owners. Workspace IDs in immutable snapshots are weak routing identities and must be revalidated before native actions.','scheduler':'poll(now_ms) resumes selected-file continuation state; native wakeups/timers drive it. Before a modal is removed, take_detached() transfers detached jobs to an executor-owned DetachedWork value that continues polling after explicit consuming drop_owned teardown (temporary weak-upgrade owners are also explicitly released because the pinned compiler skipped their cleanup in direct-return helpers); the behavior check proves remote phases, native lease release and local opening after source-workspace destruction. Branch lookup concurrency is bounded to 16 and a completing wave immediately refills pending slots in the same wakeup. Source checkout is merged after the 500 ms budget, with late completion applied separately.','external':'NativeApi is a typed per-operation boundary for missing Fs, repository, fuzzy, path/worktree-service, GPUI and workspace primitives. Unbound operational callbacks fail explicitly.'}})
 ledger=['// SPDX-License-Identifier: GPL-3.0-or-later','// Copyright Zed Industries, Inc. Original production comments retained verbatim.','module worktreepicker',''];comments=[]
 for index,c in enumerate(inv['comments'],1):
  marker=f"worktree_picker.rs:L{c['line']}:C{index:03d}"
  ledger+=['// '+marker]+['// '+line for line in c['text'].splitlines()]+['']
  filename,symbol,span,comment=COMMENTS[c['line']]
  comments.append({'source_line':c['line'],'text':c['text'],'marker':marker,'v_file':'worktreepicker/source_comments.v','v_files':['worktreepicker/source_comments.v'],'implementation_symbols':[symbol],'translated_v_file':'worktreepicker/'+filename,'translated_marker':'worktree_picker.rs adapted '+span,'translated_comment':comment})
 (ROOT/'modules/git/worktreepicker/source_comments.v').write_text('\n'.join(ledger))
 write('comment_preservation',{'source':SOURCE,'comments':comments})
 cargo=(source_root/'crates/git_ui_core/Cargo.toml').read_bytes()
 assert b'license = "GPL-3.0-or-later"' in cargo
 write('upstream',{'rank':41,'repository':'https://github.com/zed-industries/zed','commit':COMMIT,'path':SOURCE,'url':f'https://github.com/zed-industries/zed/blob/{COMMIT}/{SOURCE}','git_blob':BLOB,'sha256':SHA,'bytes':len(raw),'lines':raw.count(b'\n'),'production_sections':inv['production_sections'],'production_functions':67,'interface_declarations':0,'excluded_test_helpers':0,'production_comments':8,'production_macros':len(macros),'closures':len(closures),'derives':len(derives),'separate_async_blocks':len(asyncs),'license':'GPL-3.0-or-later','license_evidence':{'path':'crates/git_ui_core/Cargo.toml','git_blob':blob(cargo)},'test_policy':'Trailing inline tests are omitted as required by top 200.txt. No upstream test bodies are translated.'})
 assert check('worktreepicker','worktree_picker_translation_map.json','worktree_picker_source_inventory.json',67)
 assert check_ranked_comments_and_macros('worktreepicker','worktree_picker','worktree_picker.rs',8,2820)
 print(json.dumps({'functions':len(functions),'comments':len(comments),'macros':len(macros),'closures':len(closures),'async_blocks':len(asyncs),'derives':len(derives)}))
if __name__=='__main__':record(Path(sys.argv[1]))
