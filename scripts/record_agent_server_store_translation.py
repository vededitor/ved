#!/usr/bin/env python3
"""Reproduce rank-99 function/comment/capture provenance from the exact pinned Rust file."""
from repository_layout import repo_path
from pathlib import Path
import hashlib
import json
import re
import sys
from source_inventory import inventory, mask_rust
from check_translation import declarations, check
from audit_ranks_94_96_98 import closure_sites

ROOT = Path(__file__).resolve().parents[1]
SOURCE = 'crates/project/src/agent_server_store.rs'
COMMIT = '1ee5d079e0c70319134f3579db345be210b808bb'
SHA = '19202cf68f2dd188a6b2513be0a1c90fe1c13f45fee1476129951448e550b2aa'
MODULE = 'agentserverstore'
STEM = 'agent_server_store'
SPECIAL = {
 46:['AgentServerCommand.debug','rust_debug_string'],77:['new_agent_id'],83:['AgentId.str'],
 89:['agent_id_from_static'],95:['agent_id_into_string'],101:['AgentId.as_ref'],107:['AgentId.borrow'],
 128:['without_installation_lease'],148:['acquire_installation_lease','lock_installation_leases'],
 223:['new_external_agent_entry'],
 267:['AgentServerStore.migrate_agent_server_from_extensions','migrate_agent_server_settings'],
 316:['init_remote'],322:['init_headless'],553:['new_local_store'],585:['new_remote_store'],601:['new_collab_store'],
 609:['AgentServerStore.shared','AgentServerStore.send_shared_agents'],
 671:['AgentServerStore.begin_get_agent_server_command','complete_get_agent_server_command','AgentServerStore.finish_get_agent_server_command','create_forwarding_channel','run_watch_forward'],
 914:['ExternalAgentServer.get_command','ExternalAgentServer.prepare_command','run_remote_command'],
 1424:['ExternalAgentServer.get_command','ExternalAgentServer.prepare_command','run_archive_command','run_cleanup'],
 1620:['ExternalAgentServer.get_command','ExternalAgentServer.prepare_command','run_npx_command'],
 1822:['ExternalAgentServer.get_command','ExternalAgentServer.prepare_command','run_custom_command'],
 1978:['convert_settings'],2013:['settings_from_content'],
}
# Source comments outside methods describe the associated type/constant.
COMMENT_TARGETS = [
 (119,128,'without_installation_lease'),(137,140,'acquire_installation_lease'),
 (241,242,'AgentServerStore.finish_get_agent_server_command'),(261,262,'extension_registry_id'),
 (968,970,'registry_archive_kind_for_url'),(1141,1142,'versioned_archive_cache_dir'),
 (1151,1152,'retired_archive_cache_dir'),(1194,1199,'stale_archive_cache_entries'),
 (1884,1888,'CustomAgentServerSettings.default_mode'),
 (1890,1894,'CustomAgentServerSettings.default_config_options'),
 (1896,1900,'CustomAgentServerSettings.favorite_config_option_values'),
 (1904,1906,'run_archive_command'),(1908,1912,'CustomAgentServerSettings.default_mode'),
 (1914,1918,'CustomAgentServerSettings.default_config_options'),
 (1920,1924,'CustomAgentServerSettings.favorite_config_option_values'),
]
OWNERSHIP = (
 'Move captures own CommandJob/CleanupJob/WatchForwardJob or delayed notification payloads; '
 'the executor takes each payload by value and invokes its V runner. Shared resources use '
 'real sync.arc allocations, native WeakEntity uses generation-safe native tokens, and scoped '
 'reads use & references. File-lock guards drop before deletion; process-lifetime keyed NPX '
 'mutex guards span install/repair/executable resolution. Watch senders transfer between entries.'
)

def write(suffix, value):
 (repo_path(ROOT, Path("docs") / (f'{STEM}_{suffix}.json'))).write_text(json.dumps(value,indent=2,ensure_ascii=False)+'\n')

def blob(data):
 return hashlib.sha1(b'blob '+str(len(data)).encode()+b'\0'+data).hexdigest()

def symbol_list(function):
 line=function['source_line'];name=function['rust_name'];owner=function['rust_owner']
 if line in SPECIAL:return SPECIAL[line]
 if 'ExternalAgentServer' in owner:return ['ExternalAgentServer.'+name]
 if owner == 'free':return [name]
 if 'AllAgentServersSettings' in owner:return ['AllAgentServersSettings.'+name]
 if 'CustomAgentServerSettings' in owner:return ['CustomAgentServerSettings.'+name]
 if 'AgentServerStore' in owner:return ['AgentServerStore.'+name]
 raise AssertionError((line,owner,name))

def record(path):
 raw=path.read_bytes()
 assert hashlib.sha256(raw).hexdigest()==SHA
 inv=inventory(path,True,True,True,True);inv['file']=SOURCE
 assert inv['production_sections']==[{'start_line':1,'end_line':2032}]
 assert sum(not f['test_only'] for f in inv['functions'])==96
 assert len(inv['comments'])==123
 write('source_inventory',inv)
 found=declarations(MODULE)
 def targets(symbols):
  assert symbols and all(s in found for s in symbols),symbols
  return {'v_symbols':symbols,'v_files':sorted({found[s] for s in symbols})}
 functions=[]
 for f in inv['functions']:
  value={key:f[key] for key in ('source_line','end_line','rust_owner','rust_name')}
  if f['test_only']:
   value.update(status='excluded_test',v_symbols=[],v_files=[],reason='The source cfg(test/test-support) helper is outside the production translation scope.')
  else:value.update(status='translated',**targets(symbol_list(f)))
  functions.append(value)
 def mapped(line):
  candidates=[f for f in inv['functions'] if f['source_line']<=line<=f['end_line']]
  if candidates:
   f=min(candidates,key=lambda f:f['end_line']-f['source_line'])
   if f['test_only']:return {'status':'excluded_test','v_symbols':[],'v_files':[]}
   return {'status':'translated',**targets(symbol_list(f))}
  if 250<=line<=264:return {'status':'translated',**targets(['extension_registry_id'])}
  return {'status':'translated',**targets(['npx_install_lock'])}
 production=''.join(raw.decode().splitlines(keepends=True)[:2032])
 masked,_=mask_rust(production)
 line_at=lambda offset:masked[:offset].count('\n')+1
 macros=[]
 for m in re.finditer(r'(?<!\w)((?:\w+::)*\w+)!\s*(?:\w+\s*)?[(\[{]',masked):
  macros.append({'source_line':line_at(m.start()),'rust_name':m[1]+'!',**mapped(line_at(m.start()))})
 closures=[{'source_line':line,'source_parameters':production[start:end],'ownership':OWNERSHIP,**mapped(line)} for line,start,end in closure_sites(masked)]
 async_blocks=[{'source_line':line_at(m.start()),'ownership':OWNERSHIP,**mapped(line_at(m.start()))} for m in re.finditer(r'\basync\s+(?:move\s+)?\{',masked)]
 derives=[]
 for m in re.finditer(r'#\[derive\([^]]*\)\]',masked):
  derives.append({'source_line':line_at(m.start()),'status':'translated','v_files':['agentserverstore/types.v','agentserverstore/helpers.v','agentserverstore/native.v'],
   'adaptation':'Scalar enums retain copy/default equality. Owned records implement IClone; Native/Host clones retain the same atomic Arc allocation and drop the final native resource. AgentId map ordering/hash use its string key, preserving value identity. Command/settings serialization and schema generation are explicit serde/schemars dependency contracts; the typed fields preserve command rename, default args, optional env, tagged settings variants and config option payloads.'})
 write('translation_map',{'source':SOURCE,'commit':COMMIT,'module':MODULE,'functions':functions,'macros':macros,'closures':closures,'async_blocks':async_blocks,'derives':derives,
  'ownership_adaptations':{'mode':'Unmodified V -ownership; all declarations are checked. No unsafe ownership bypasses.','captures':OWNERSHIP,'mutable_entry':'get_external_agent uses a nonescaping update callback instead of a pointer into a mutable V map; it restores the entry on both success and error and returns an independent owned error message.','projections':'AgentId keeps its string private and returns owned projection snapshots. Settings field projections also return owned copies; mutable projections use capture-free scoped callbacks. as_any retains an inferred whole-owner borrow. Accepted raw-address probes and generated heap-promotion behavior are recorded separately from passing negative checks.','entity_tasks':'Synchronous entity updates return owned task tickets. The temporary upgraded entity is released before awaiting those tickets; task release handles success, error and cancellation.','iteration':'Owning resource arrays are explicitly borrowed while cloning their elements, preserving real Arc identity without implicit iterator-owner retention. Directory-stream tickets yield one awaited entry at a time and close on error or completion.','optionals':'OptionalString preserves None versus Some(empty). Optional native owners use zero-or-one owned arrays.','paths':'Rust URL/Path and Debug primitives have exact typed native contracts. The translated file retains archive-type decisions, URL component decoding, cache hashing, settings precedence and cleanup algorithms.'}})
 # Idempotently replace adapted comments next to their implementing functions.
 for p in (repo_path(ROOT, MODULE)).glob('*.v'):
  if p.name=='source_comments.v':continue
  text=re.sub(r'^// BEGIN agent_server_store comment L\d+\n.*?^// END agent_server_store comment\n','',p.read_text(),flags=re.M|re.S)
  p.write_text(text)
 ledger=['// SPDX-License-Identifier: GPL-3.0-or-later','// Copyright Zed Industries, Inc. Original production comments retained verbatim.','module agentserverstore','']
 comments=[]
 for index,c in enumerate(inv['comments'],1):
  line=c['line'];marker=f'agent_server_store.rs:L{line}:C{index:03d}'
  ledger+=['// '+marker]+['// '+part for part in c['text'].splitlines()]+['']
  special=next((symbol for start,end,symbol in COMMENT_TARGETS if start<=line<=end),None)
  symbols=[special] if special else mapped(line)['v_symbols']
  target=found[symbols[-1] if line in range(1476,1494) else symbols[0]]
  body=re.sub(r'^\s*///?\s?', '', c['text'])
  body=body.replace('[`AgentServerCommand`]','AgentServerCommand').replace('theirregistry','their registry').replace('Not only all agents support modes.','Not all agents support modes.')
  adapted='// '+body if body else '//'
  symbol=symbols[0] if target==found[symbols[0]] else symbols[-1]
  function_name=symbol.rsplit('.',1)[-1]
  receiver=symbol.rsplit('.',1)[0] if '.' in symbol else None
  rx=(r'^(?:pub\s+)?fn\s+\([^\n]*\b'+re.escape(receiver)+r'(?:\[[^\n]*\])?\)\s+'+re.escape(function_name)+r'(?:\[[^\n]*\])?\(' if receiver else r'^(?:pub\s+)?fn\s+'+re.escape(function_name)+r'(?:\[[^\n]*\])?\(')
  p=repo_path(ROOT, target);text=p.read_text();match=re.search(rx,text,re.M)
  assert match,(symbol,target)
  block=f'// BEGIN agent_server_store comment L{line}\n{adapted}\n// END agent_server_store comment\n'
  p.write_text(text[:match.start()]+block+text[match.start():])
  comments.append({'source_line':line,'text':c['text'],'marker':marker,'v_file':MODULE+'/source_comments.v','translated_v_file':target,'translated_comment':adapted,'implementation_symbols':symbols})
 (repo_path(ROOT, MODULE)/'source_comments.v').write_text('\n'.join(ledger).rstrip()+'\n')
 write('comment_preservation',{'source':SOURCE,'comments':comments})
 cargo=path.parents[1]/'Cargo.toml'
 cargo_bytes=cargo.read_bytes() if cargo.exists() else b''
 assert b'GPL-3.0-or-later' in cargo_bytes
 write('upstream',{'rank':99,'repository':'https://github.com/zed-industries/zed','commit':COMMIT,'path':SOURCE,'url':f'https://github.com/zed-industries/zed/blob/{COMMIT}/{SOURCE}','sha256':SHA,'git_blob':blob(raw),'bytes':len(raw),'lines':raw.count(b'\n'),'production_sections':inv['production_sections'],'production_functions':93,'interface_declarations':3,'production_comments':123,'production_macros':sum(x['status']!='excluded_test' for x in macros),'closures':sum(x['status']!='excluded_test' for x in closures),'derives':len(derives),'separate_async_blocks':sum(x['status']!='excluded_test' for x in async_blocks),'excluded_test_helpers':1,'excluded_inline_test_modules':inv['excluded_inline_test_modules'],'license':'GPL-3.0-or-later','license_source':'crates/project/Cargo.toml','cargo_git_blob':blob(cargo_bytes)})
 assert check(MODULE,STEM+'_translation_map.json',STEM+'_source_inventory.json',96)
 print(f'agentserverstore: 93 bodies, 3 declarations, 123 comments, {len(macros)} macro sites, {len(closures)} closure sites and {len(async_blocks)} async blocks recorded')

if __name__=='__main__':
 root=Path(sys.argv[1])
 path=root if root.is_file() else root/SOURCE
 record(path)
