#!/usr/bin/env python3
"""Reproduce rank-29 provenance, function/site maps and production comments."""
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
SOURCE = 'crates/editor/src/inlays/inlay_hints.rs'
COMMIT = '1ee5d079e0c70319134f3579db345be210b808bb'
SHA = '30f87d797ce03c46049da3b8fd0859f310dfd288ec93f59b9c354ecc48f7103f'
BLOB = '3afd8c12adf8c333328b666bf0cd31730da3e137'

# Complete source groups have adapted explanations beside their V logic.
GROUPS = [
    (162,164,'state.v','pub fn (mut d LspInlayHintData) clear_for_buffers',
     'LspInlayHintData.clear_for_buffers',
     'Like clear(), but remove tracking only for the supplied buffer IDs.\nOther buffers retain hints and fetched chunks, preventing refetches or duplicates on new_lines_shown.'),
    (237,239,'state.v','pub fn (mut d LspInlayHintData) update_settings',
     'LspInlayHintData.update_settings',
     'Check enabled hint kinds and the enabled setting, returning the required inlay splice.\nDisabling or changing kinds retains the external LSP cache; re-enabling allows another query.'),
    (246,251,'state.v','old_enabled:=', 'LspInlayHintData.update_settings',
     'Only an actual change to settings.enabled replaces the manual enabled state.\nUnrelated settings such as a theme must not change hint visibility.\nPermanently preferring a remembered manual toggle would be confusing: a later enabled-setting change would then have no effect.'),
    (796,797,'refresh.v','pub fn (mut e Editor) refresh_inlay_hints',
     'Editor.refresh_inlay_hints',
     'Update inlay hints for visible ranges in the editor buffers.\nThe refresh reason selects invalidation of existing data or appending missing chunks.'),
    (1365,1366,'cache.v','mut visible:=', 'Editor.apply_fetched_hints',
     'Retain complete displayed inlays, including their text and anchor bias, because they participate in normalization.'),
    (1388,1394,'cache.v','if invalidating {', 'Editor.apply_fetched_hints',
     'The cache has already invalidated IDs covered by this request, so stale displayed IDs may no longer resolve on hover.\nEditing one buffer can also invalidate another buffer. Clear affected excerpts; subsequent LSP queries restore invalidated data and the cache restores unaffected data.'),
    (1403,1408,'cache.v','index:=e.cache.chunk_index', 'Editor.apply_fetched_hints',
     'An invalidating task removes all visible hints in the buffer but restores only its own chunks.\nA concurrent scroll task may have completed first; its hints are removed too.\nRetain fetched markers only for ranges answered by this task so new_lines_shown can request the missing chunks again.'),
    (1416,1417,'cache.v','mut surviving:=', 'Editor.apply_fetched_hints',
     'Surviving displayed hints remain in added_hints and will not be inserted again; include them explicitly in the shared-bias decision.'),
    (1434,1435,'cache.v','mut fetched:=', 'Editor.apply_fetched_hints',
     'Flatten cached hints from every server in each fetched chunk. Colocated hints always share a chunk.'),
    (1480,1481,'cache.v','mut rebiased_kinds:=', 'Editor.apply_fetched_hints',
     'splice_inlays removes IDs from added_hints. Save each re-biased hint kind, using the fetched copy when it was not tracked, and restore it after splicing.'),
    (1500,1501,'cache.v','mut seen:=', 'Editor.apply_fetched_hints',
     'Re-biased displayed IDs are inserted separately. Every remaining fetched ID may be inserted only once in the batch.'),
    (1507,1509,'cache.v','mut ordered:=', 'Editor.apply_fetched_hints',
     'Stable-partition already displayed hints first: they claim (offset, text) deduplication slots regardless of server iteration order.\nPreserve relative order within both groups.'),
    (1518,1519,'cache.v','if !should_show', 'Editor.apply_fetched_hints',
     'Filter hidden kinds before reserving deduplication slots, or a hidden hint could suppress another server\'s identical visible hint.'),
    (1523,1524,'cache.v','for entry in dedup', 'Editor.apply_fetched_hints',
     'Deduplicate equal (buffer offset, unpadded text) across different servers, independently of anchor bias.\nIdentical hints from the same server are retained.'),
    (1538,1538,'cache.v','// Do this after dedup:', 'Editor.apply_fetched_hints',
     'Skip hints already displayed after they have claimed their deduplication slot; update added_hints after the splice.'),
    (1546,1547,'cache.v','mut insert:=', 'Editor.apply_fetched_hints',
     'Insert re-biased displayed hints before fetched hints. The external inlay map puts later equal-position insertions after earlier ones.'),
    (1579,1580,'cache.v','for kind in rebiased_kinds', 'Editor.apply_fetched_hints',
     'Register fetched and re-biased IDs after splice_inlays, which removes tracking even for IDs reinserted by the same splice.'),
    (1590,1595,'cache.v','pub fn normalize_hint_biases', 'normalize_hint_biases',
     'At each buffer offset all hints share one bias: right on conflict, otherwise the common bias.\nModify fetched anchors in place. Return displayed inlays at offsets that switched to right in their current display order.\nRemove and reinsert those displayed inlays before fetched hints to retain their relative display order.'),
]

def write(stem,value):
    (repo_path(ROOT, Path("docs") / (f'inlay_hints_{stem}.json'))).write_text(json.dumps(value,indent=2,ensure_ascii=False)+'\n')

def adapted_comments():
    result={}
    for filename in sorted({group[2] for group in GROUPS}):
        path=ROOT/'modules/editor/inlayhints'/filename
        text=re.sub(r'^[ \t]*// inlay_hints\.rs adapted L\d+-L\d+\n.*?^[ \t]*// end inlay_hints\.rs adapted\n','',path.read_text(),flags=re.M|re.S)
        for start,end,_,anchor,symbol,comment in [g for g in GROUPS if g[2]==filename]:
            normalized=lambda s:re.sub(r'\s+','',s)
            lines=text.splitlines(keepends=True)
            target=next((i for i,line in enumerate(lines) if normalized(anchor) in normalized(line)),None)
            assert target is not None,(filename,anchor)
            indent=re.match(r'[ \t]*',lines[target])[0]
            marker=f'inlay_hints.rs adapted L{start}-L{end}'
            block=''.join(indent+'// '+line+'\n' for line in [marker,*comment.splitlines(),'end inlay_hints.rs adapted'])
            lines.insert(target,block)
            text=''.join(lines)
            for line in range(start,end+1):
                result[line]={'implementation_symbols':[symbol],'translated_v_file':str(path.relative_to(ROOT)),
                              'translated_marker':marker,'translated_comment':comment}
        path.write_text(text)
    return result

def record(path):
    raw=path.read_bytes()
    blob=lambda data:hashlib.sha1(b'blob '+str(len(data)).encode()+b'\0'+data).hexdigest()
    assert hashlib.sha256(raw).hexdigest()==SHA and blob(raw)==BLOB
    inv=inventory(path,True,True,True,True)
    inv['file']=SOURCE
    assert len(inv['functions'])==39 and len(inv['comments'])==55
    assert inv['production_sections']==[{'start_line':1,'end_line':1723}]
    write('source_inventory',inv)
    translated=adapted_comments()
    declared=declarations('inlayhints')
    extra={'update_inlay_link_and_hover_points':['Editor.update_hover','Editor.poll_hover'],
           'apply_inlay_hint_text_edits':['Editor.poll_pending_edit'],
           'accept_inlay_hint_after_refresh':['Editor.poll_refresh_acceptance'],
           'spawn_editor_hints_refresh':['Editor.poll_tasks']}
    def names(f):
        owner=f['rust_owner'].removeprefix('impl ')
        name=('' if owner=='free' else owner+'.')+f['rust_name']
        return [name]+extra.get(f['rust_name'],[])
    def targets(symbols):
        assert all(s in declared for s in symbols),symbols
        return {'v_symbols':symbols,'v_files':sorted({declared[s] for s in symbols})}
    def enclosing(line):
        found=[f for f in inv['functions'] if f['source_line']<=line<=f['end_line']]
        if found:return min(found,key=lambda f:f['end_line']-f['source_line'])
        return next((f for f in inv['functions'] if f['source_line']>=line),inv['functions'][-1])
    functions=[]
    for f in inv['functions']:
        functions.append({**{k:f[k] for k in ['rust_owner','rust_name','source_line','end_line']},'status':'translated',**targets(names(f))})
    production=''.join(raw.decode().splitlines(keepends=True)[:1723])
    masked,_=mask_rust(production)
    ownership=('Synchronous predicates borrow data; replacement collections and hint payloads are independently owned. '
               'Deferred editor operations are explicit poll continuations holding unique TaskLease resources, copied scalar anchors and owned arrays/strings. '
               'Refresh completion receivers clone sync.arc.Atomic storage; the unique sender signals cancellation on Drop. '
               'Native callbacks borrow requests only for each call and must retain their own copies for asynchronous work.')
    macros=[]
    for m in re.finditer(r'(?<!\w)((?:\w+::)*\w+)!\s*(?:\w+\s*)?[(\[{]',masked):
        line=masked[:m.start()].count('\n')+1
        macros.append({'source_line':line,'rust_name':m[1]+'!','status':'translated',**targets(names(enclosing(line)))})
    closures=[{'source_line':line,'source_parameters':production[start:end],'status':'translated','ownership':ownership,
               **targets(names(enclosing(line)))} for line,start,end in closure_sites(masked)]
    async_blocks=[]
    for m in re.finditer(r'\basync\s+(?:move\s+)?\{',masked):
        line=masked[:m.start()].count('\n')+1
        async_blocks.append({'source_line':line,'status':'translated','ownership':ownership,**targets(names(enclosing(line)))})
    derives=[]
    for m in re.finditer(r'#\[derive\([^]]*\)\]',masked):
        line=masked[:m.start()].count('\n')+1
        derives.append({'source_line':line,'status':'translated','v_files':['inlayhints/types.v'],
                        'adaptation':'V structural formatting replaces Debug; scalar targets implement Copy; owning public request/settings/label records implement IClone. Task and cache owners remain unique and are never implicitly cloned.'})
    write('translation_map',{'source':SOURCE,'commit':COMMIT,'module':'inlayhints','functions':functions,
        'macros':macros,'closures':closures,'async_blocks':async_blocks,'derives':derives,
        'ownership_adaptations':{'mode':'V -ownership with no checker bypasses or unsafe code.',
          'values':'Rust owned Vec/String/HashMap become inferred owned V aggregates; scalar anchors and IDs remain Copy.',
          'references':'Read-only operations borrow using &; mutation uses mut receivers. Hover command inspection borrows the editor and returns an independent owned immutable snapshot, avoiding the measured optional-reference lifetime gap.',
          'tasks':'Unique TaskLease owns a Host Arc lease and releases/cancels the native future on Drop. Pending edit/hover/refresh structs retain owned values across wakeups.',
          'shared_receivers':'Completion clones share real sync.arc.Atomic state. Unique RefreshSender sends success explicitly or signals cancellation on Drop.',
          'scheduler':'poll_tasks runs on the native foreground executor after timer/future wakeups; selected-file continuation branching stays in V.',
          'external':'Typed snapshot, LSP, native executor, hover, editor transaction and splice functions are missing sibling-module contracts. Missing operational adapters panic explicitly.'}})
    ledger=['// SPDX-License-Identifier: GPL-3.0-or-later','// Copyright Zed Industries, Inc. Original production comments retained verbatim.','module inlayhints','']
    comments=[]
    for index,comment in enumerate(inv['comments'],1):
        marker=f"inlay_hints.rs:L{comment['line']}:C{index:03d}"
        ledger+=['// '+marker]+['// '+line for line in comment['text'].splitlines()]+['']
        comments.append({'source_line':comment['line'],'text':comment['text'],'marker':marker,
                         'v_file':'inlayhints/source_comments.v','v_files':['inlayhints/source_comments.v'],**translated[comment['line']]})
    (ROOT/'modules/editor/inlayhints/source_comments.v').write_text('\n'.join(ledger))
    write('comment_preservation',{'source':SOURCE,'comments':comments})
    cargo=(path.parents[2]/'Cargo.toml').read_bytes()
    assert blob(cargo)=='4aeb91daea2fa983ff38c281d55885e783920ff9'
    write('upstream',{'rank':29,'repository':'https://github.com/zed-industries/zed','commit':COMMIT,'path':SOURCE,
        'url':f'https://github.com/zed-industries/zed/blob/{COMMIT}/{SOURCE}','git_blob':BLOB,'sha256':SHA,
        'bytes':len(raw),'lines':raw.count(b'\n'),'production_sections':inv['production_sections'],
        'production_functions':39,'interface_declarations':0,'production_comments':55,'production_macros':len(macros),
        'closures':len(closures),'derives':len(derives),'separate_async_blocks':len(async_blocks),
        'excluded_inline_test_modules':inv['excluded_inline_test_modules'],'license':'GPL-3.0-or-later',
        'license_source':'crates/editor/Cargo.toml','cargo_git_blob':blob(cargo),'cargo_sha256':hashlib.sha256(cargo).hexdigest()})
    assert check('inlayhints','inlay_hints_translation_map.json','inlay_hints_source_inventory.json',39)
    print(f'Recorded rank 29: 39 production functions, 55 comments, {len(macros)} macros, {len(closures)} closures, {len(derives)} derives, {len(async_blocks)} async blocks.')

if __name__=='__main__':record(Path(sys.argv[1]))
