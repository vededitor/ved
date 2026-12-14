#!/usr/bin/env python3
"""Record the complete rank-65 production translation and exact source ledgers."""
from repository_layout import repo_path
from pathlib import Path
import hashlib,json,re,sys
from source_inventory import inventory,mask_rust
from check_translation import declarations,check
ROOT=Path(__file__).resolve().parents[1]
SOURCE='crates/languages/src/python.rs'
COMMIT='1ee5d079e0c70319134f3579db345be210b808bb'
SHA='21da33e9c5e5e07606002c6263c2513a687e50116d8f540764d79627ddded97d'

def write(stem,value):
 (repo_path(ROOT, Path("docs") / (f'python_{stem}.json'))).write_text(json.dumps(value,indent=2,ensure_ascii=False)+'\n')

def target_for(function):
 name,owner=function['rust_name'],function['rust_owner']
 if name=='new':
  for rust,v in [('TyLspAdapter','new_ty'),('PyrightLspAdapter','new_pyright'),('PyLspAdapter','new_pylsp'),('BasedPyrightLspAdapter','new_basedpyright'),('RuffLspAdapter','new_ruff'),('PyreflyLspAdapter','new_pyrefly'),('PythonToolchainProvider','new_toolchain_provider')]:
   if rust in owner:return [v]
 if 'ManifestProvider' in owner:return ['manifest_name' if name=='name' else 'manifest_search']
 if name=='from_str':return ['test_runner_from_str']
 if 'EnvironmentApi' in owner:
  return ['environment_from_env' if name=='from_env' else 'EnvironmentApi.'+name]
 if 'ToolchainLister' in owner:return ['PythonToolchainProvider.'+name]
 if name=='convert_ruff_schema':return ['convert_ruff_schema','schema_entry','schema_insert']
 if 'LspAdapter' in owner or 'LspInstaller' in owner:
  if name in ['initialization_options','find_base_python','ensure_venv']:return [name]
  return ['Adapter.'+name]
 return [name]

def record(source):
 raw=source.read_bytes();assert hashlib.sha256(raw).hexdigest()==SHA
 inv=inventory(source,True,True,True,True);inv['file']=SOURCE
 assert len(inv['functions'])==108 and len(inv['comments'])==77
 assert inv['production_sections']==[{'start_line':1,'end_line':3023}]
 write('source_inventory',inv)
 found=declarations('pythonlang')
 def target(symbols):
  assert all(s in found for s in symbols),symbols
  return {'v_symbols':symbols,'v_files':sorted({found[s] for s in symbols})}
 functions=[]
 for function in inv['functions']:
  item={k:function[k] for k in ['rust_owner','rust_name','source_line','end_line']}
  item.update(status='translated',**target(target_for(function)))
  functions.append(item)
 comments=[]
 lines=['// SPDX-License-Identifier: GPL-3.0-or-later','// Original Zed production comments retained verbatim, indexed by source line.','module pythonlang','']
 for index,comment in enumerate(inv['comments'],1):
  marker=f"python.rs:L{comment['line']}:C{index:03d}"
  lines+=['// '+marker]+['// '+line for line in comment['text'].splitlines()]+['']
  comments.append({'source_line':comment['line'],'text':comment['text'],'marker':marker,'v_files':['pythonlang/source_comments.v']})
 (ROOT/'modules/language/languages/pythonlang/source_comments.v').write_text('\n'.join(lines))
 write('comment_preservation',{'source':SOURCE,'comments':comments})
 production=''.join(raw.decode().splitlines(keepends=True)[:3023]);masked,_=mask_rust(production)
 def at(line):
  candidates=[f for f in inv['functions'] if f['source_line']<=line<=f['end_line']]
  if line==1812:return target(['binary_dir'])
  assert candidates,line
  return target(target_for(candidates[-1]))
 macros=[]
 for match in re.finditer(r'(?<!\w)((?:\w+::)*\w+)!\s*(?:\w+\s*)?[(\[{]',masked):
  line=masked[:match.start()].count('\n')+1
  macros.append({'source_line':line,'rust_name':match[1]+'!','status':'translated',**at(line)})
 assert len(macros)==137
 closures=[];closing=set()
 for match in re.finditer(r'\|',masked):
  start=match.start()
  if start in closing or (start>0 and masked[start-1]=='|'):continue
  before=masked[max(0,start-120):start]
  if not re.search(r'(?:\b(?:async\s+)?move\s*|\basync\s*|[(,=:]\s*(?:&\s*(?:mut\s*)?)?|\breturn\s*|=>\s*)$',before):continue
  end=masked.find('|',start+1)
  if end<0 or re.search(r'[;{}]',masked[start+1:end]):continue
  closing.add(end);line=masked[:start].count('\n')+1
  closures.append({'source_line':line,'source_parameters':production[start:end+1],'status':'translated','ownership':'Read-only closures borrow inputs; mutation uses exclusive mut parameters. Async native calls synchronously await typed Host results while the adapter Host and Arc callback contexts stay owned. Returned snapshots own independent storage.',**at(line)})
 assert len(closures)==110
 async_blocks=[]
 for match in re.finditer(r'\basync\s+(?:move\s*)?\{',masked):
  line=masked[:match.start()].count('\n')+1
  async_blocks.append({'source_line':line,'status':'translated','async_move':'move' in match[0],'ownership':'The owning caller retains captures for the complete sequential operation. Host waits for real native outcomes; no pending work is represented as a completed result. Scheduler integration is the documented synchronous host boundary.',**at(line)})
 assert len(async_blocks)==13
 derives=[{'source_line':65,'status':'translated','rust_traits':['Debug','Serialize','Deserialize'],**target(['toolchain_data_from_json','toolchain_data_to_json','log_message'])},{'source_line':1267,'status':'translated','rust_traits':['Copy','Clone','PartialEq','Eq','PartialOrd','Ord'],**target(['distance_compare','wr_distance'])}]
 write('translation_map',{'source':SOURCE,'commit':COMMIT,'module':'pythonlang','functions':functions,'macros':macros,'closures':closures,'derives':derives,'async_blocks':async_blocks,'ownership_adaptations':{'owners':'Rust owned strings, arrays and configuration trees become owning V values. Host callback storage uses sync.arc.Arc; cloning Native clones the Arc and its last owner invokes release. Adapter remains a unique owning value, with shared read borrows and exclusive mutable borrowing for the PyLSP initialization cache.','borrows':'EnvironmentApi owns only its global-search cache. Each method takes scoped &map and &Host borrows; the enclosing provider call retains those borrows throughout its sequential native work. Returned snapshots are owned. This avoids a measured pinned-compiler gap in loans retained inside returned structs.','cache':'The mut Adapter borrower serializes PyLSP OnceCell initialization. Both successful paths and failure strings are cached. Retained cache results are cloned for each caller.','json':'JSON wrappers own their serialized tree. Updates copy only child dictionaries being replaced; nested settings win legacy-key conflicts. PythonEnvironment serialization is a typed PET dependency contract; the local flatten/activation-map behavior is translated.','scheduling':'Source sequential awaits are synchronous Host calls. A production host must wait/pump its native operation and return the actual result; a missing callback raises an explicit error. No terminal/process/network action runs in the placeholder implementation.'}})
 dependencies=[{'path':'crates/task/src/task.rs','git_blob':'75d50938f861c1034c8602aea267c6ea4da14295','contract':'VariableName template spelling'},{'path':'crates/task/src/task_template.rs','git_blob':'635715c0be19a79dfbb7459de8171325cd9e7f12','contract':'TaskTemplate derived defaults'},{'path':'crates/util/src/shell.rs','git_blob':'65f68cdf50692cbbeb3ab8919de01181933834ff','contract':'ShellKind serde names and system-shell default'},{'path':'crates/github_releases/src/releases.rs','git_blob':'1074d97c8750bf8b68e72dfff9ee4fec6da0c35e','contract':'require_assets then pre_release arguments'},{'path':'crates/language_core/src/toolchain.rs','git_blob':'66e9fba27c7c9d248c6c2ae15cb828ac16ed2a31','contract':'Toolchain PartialEq compares name/path/language_name and ignores as_json'}]
 write('dependency_contracts',{'source_commit':COMMIT,'dependencies':dependencies})
 write('upstream',{'dependency_contracts':dependencies,'rank':65,'repository':'https://github.com/zed-industries/zed','commit':COMMIT,'path':SOURCE,'url':f'https://github.com/zed-industries/zed/blob/{COMMIT}/{SOURCE}','git_blob':'e63983de9c295c3da15c6053d7bfad15c819ae64','sha256':SHA,'bytes':len(raw),'lines':raw.count(b'\n'),'production_sections':inv['production_sections'],'production_functions':108,'production_comments':77,'production_macros':137,'closures':110,'derives':2,'separate_async_blocks':13,'excluded_inline_test_modules':inv['excluded_inline_test_modules'],'license':'GPL-3.0-or-later','license_source':'crates/languages/Cargo.toml','cargo_git_blob':'0040b2356222ed13047df5946e6260dbe20f7b52'})
 assert check('pythonlang','python_translation_map.json','python_source_inventory.json',108)
 print('Recorded 108 production bodies, 77 comments, 137 macros, 110 closures, 2 derives and 13 async blocks.')
if __name__=='__main__':record(Path(sys.argv[1]))
