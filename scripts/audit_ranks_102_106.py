#!/usr/bin/env python3
"""Verify exact source/function/comment coverage for ranks 102–106 (never 101)."""
from repository_layout import repo_path
from pathlib import Path
import argparse, hashlib, json, re
from source_inventory import inventory, mask_rust
from check_translation import check, declarations
from audit_ranks_94_96_98 import closure_sites
ROOT=Path(__file__).resolve().parents[1]
COMMIT='1ee5d079e0c70319134f3579db345be210b808bb'
PORTS=[
 (102,'inlaymap','inlay_map','crates/editor/src/display_map/inlay_map.rs','39b941fc12fbec1a2cb6600e5dd8fdb229f8c7b1',57,0,42),
 (103,'filefinder','file_finder','crates/file_finder/src/file_finder.rs','bf936b5872248401e1dc2ff092a4bea1263a547a',86,0,83),
 (104,'keymapfile','keymap_file','crates/settings/src/keymap_file.rs','bf504afa610894fd8b4b0dce52882f9235ddc7fc',54,2,98),
 (105,'elicitation','elicitation','crates/agent_ui/src/conversation_view/elicitation.rs','c28f68e8bcf499fc6c93cde3268af012aa823c5b',48,0,4),
 (106,'editoreditprediction','editor_edit_prediction','crates/editor/src/edit_prediction.rs','c30facdfe226c89bceaf222a47f1b77373b330a0',60,0,26)]
def record(stem,suffix): return json.loads((repo_path(ROOT, Path("docs") / (f'{stem}_{suffix}.json'))).read_text())
def audit(source_root,selected=None):
 selected=selected or [p[1] for p in PORTS if (repo_path(ROOT, p[1])).is_dir()]
 assert selected,'No rank 102–106 port is present'
 ranking=(ROOT/'translations/rankings/top200.txt').read_text(); totals={key:0 for key in ('bodies','declarations','comments','macros','closures','derives','async_blocks','async_closures','async_functions')}
 for rank,module,stem,relative,blob,bodies,traits,comments in PORTS:
  if module not in selected: continue
  path=source_root/relative;raw=path.read_bytes()
  assert hashlib.sha1(b'blob '+str(len(raw)).encode()+b'\0'+raw).hexdigest()==blob,(module,'source mismatch')
  ranked=re.search(rf'^\s*{rank}\s+(\d+)\s+(\d+)\s+{re.escape(relative)}$',ranking,re.M)
  assert ranked and (len(raw),raw.count(b'\n'))==(int(ranked[1]),int(ranked[2]))
  actual=inventory(path,True,True,True,True); saved=record(stem,'source_inventory')
  for key in ('functions','comments','production_sections','excluded_inline_test_modules'):
   assert actual[key]==saved[key],(module,key,'inventory mismatch')
  production=[f for f in actual['functions'] if not f['test_only']]
  assert sum(not f.get('declaration_only',False) for f in production)==bodies
  assert sum(f.get('declaration_only',False) for f in production)==traits
  assert len(actual['comments'])==comments
  upstream=record(stem,'upstream')
  expected={'rank':rank,'commit':COMMIT,'path':relative,'git_blob':blob,'sha256':hashlib.sha256(raw).hexdigest(),'bytes':len(raw),'lines':raw.count(b'\n'),'production_functions':bodies,'interface_declarations':traits,'production_comments':comments,'production_sections':actual['production_sections'],'license':'GPL-3.0-or-later'}
  for key,value in expected.items(): assert upstream.get(key)==value,(module,key,upstream.get(key),value)
  cargo=(source_root/upstream['license_source']).read_bytes()
  assert b'license = "GPL-3.0-or-later"' in cargo
  if 'license_source_blob' in upstream: assert upstream['license_source_blob']==hashlib.sha1(b'blob '+str(len(cargo)).encode()+b'\0'+cargo).hexdigest()
  assert check(module,stem+'_translation_map.json',stem+'_source_inventory.json',bodies+traits)
  mapping=record(stem,'translation_map');declared=declarations(module)
  assert (mapping['commit'],mapping['source'],mapping['module'])==(COMMIT,relative,module)
  for group in ('functions','macros','closures','async_blocks','async_closures','async_functions'):
   for entry in mapping.get(group,[]):
    if entry.get('status')=='excluded_test':
     assert group=='functions' and any(f['source_line']==entry['source_line'] and f['test_only'] for f in actual['functions'])
     continue
    assert entry.get('status')=='translated' and entry.get('v_symbols'),(module,group,entry)
    assert all(s in declared and not declared[s].endswith('_test.v') for s in entry['v_symbols']),(module,group,entry)
    assert all((repo_path(ROOT, name)).is_file() and not name.endswith('_test.v') for name in entry['v_files'])
  excluded=set()
  for block in actual['excluded_inline_test_modules']: excluded.update(range(block['start_line'],block['end_line']+1))
  for f in actual['functions']:
   if f['test_only']: excluded.update(range(f['source_line'],f['end_line']+1))
  text=''.join(line if number not in excluded else '\n' for number,line in enumerate(raw.decode().splitlines(True),1))
  masked,_=mask_rust(text);line_at=lambda offset:masked[:offset].count('\n')+1
  macros=[(line_at(m.start()),m[1]+'!') for m in re.finditer(r'(?<!\w)((?:\w+::)*\w+)!\s*(?:\w+\s*)?[(\[{]',masked)]
  assert macros==[(m['source_line'],(m.get('rust_name') or m.get('name')).rstrip('!')+'!') for m in mapping['macros']],(module,'macro coverage')
  closures=closure_sites(masked)
  assert [c[0] for c in closures]==[c['source_line'] for c in mapping['closures']],(module,'closure coverage')
  for (_,start,end),entry in zip(closures,mapping['closures']): assert entry.get('source_parameters')==text[start:end] and entry.get('ownership'),(module,entry)
  derives=[line_at(m.start()) for m in re.finditer(r'#\[derive\([^]]*\)\]',masked)]
  assert derives==[d['source_line'] for d in mapping.get('derives',[])],(module,'derive coverage')
  assert all(d.get('adaptation') or d.get('v_symbols') for d in mapping.get('derives',[]))
  asyncs=[line_at(m.start()) for m in re.finditer(r'\basync\s+(?:move\s+)?\{',masked)]
  assert asyncs==[a['source_line'] for a in mapping.get('async_blocks',[])],(module,'async coverage')
  async_closures=[line_at(m.start()) for m in re.finditer(r'\basync\s+(?:move\s+)?(?=\|)',masked)]
  assert async_closures==[a['source_line'] for a in mapping.get('async_closures',[])],(module,'async closure coverage')
  async_functions=[line_at(m.start()) for m in re.finditer(r'\basync\s+fn\b',masked)]
  assert async_functions==[a['source_line'] for a in mapping.get('async_functions',[])],(module,'async function coverage')
  for group in ('async_blocks','async_closures','async_functions'):
   assert all(entry.get('ownership') or entry.get('adaptation') for entry in mapping.get(group,[])),(module,group,'ownership adaptation missing')
  ledger=record(stem,'comment_preservation')
  assert [(c['line'],c['text']) for c in actual['comments']]==[(c['source_line'],c['text']) for c in ledger['comments']]
  for c in ledger['comments']:
   block='// '+c['marker']+'\n'+'\n'.join('// '+line for line in c['text'].splitlines())
   assert block in (repo_path(ROOT, c['v_file'])).read_text(),(module,c['marker'])
   assert c['translated_v_file']!=c['v_file'] and c['translated_comment'] in (repo_path(ROOT, c['translated_v_file'])).read_text(),(module,c['marker'],'adapted comment')
   assert all(s in declared for s in c['implementation_symbols'])
  totals['bodies']+=bodies;totals['declarations']+=traits;totals['comments']+=comments
  for key,items in (('macros',macros),('closures',closures),('derives',derives),('async_blocks',asyncs),('async_closures',async_closures),('async_functions',async_functions)):totals[key]+=len(items)
  print(f'rank {rank}: {bodies} bodies, {traits} declarations, {comments} comments, {len(macros)} macros, {len(closures)} closures, {len(derives)} derives, {len(asyncs)} async blocks, {len(async_closures)} async closures, {len(async_functions)} async functions')
 return totals
if __name__=='__main__':
 parser=argparse.ArgumentParser(description=__doc__);parser.add_argument('source_root',type=Path)
 parser.add_argument('--module',action='append',choices=[p[1] for p in PORTS]);args=parser.parse_args()
 print(json.dumps(audit(args.source_root,args.module)))
