#!/usr/bin/env python3
"""Reproduce rank-75 source, function, closure, ownership and comment records."""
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
SOURCE = 'crates/editor/src/items.rs'
COMMIT = '1ee5d079e0c70319134f3579db345be210b808bb'
STATIC = {'from_state_proto','to_follow_event','to_item_events','serialized_item_kind','cleanup','deserialize','project_item_kind','for_project_item','for_broken_project_item'}
EXTRA = {82:['FollowTask.run'],336:['update_editor_from_message'],947:['SaveTask.run','SaveWork.run'],1045:['ReloadTask.run'],1117:['Editor.workspace_modal_opened'],1274:['RestoreTask.run','editor_for_buffer'],1463:['SerializeTask.run'],1647:['RestorationWrite.run'],2032:['SearchTask.run','SharedQuery.clone'],2543:['ShowDocumentTask.run']}

GROUPS = [
 (394,394,'follow.v',['update_editor_from_message'],"// Open all of the buffers of which excerpts were added to the editor."),
 (415,415,'follow.v',['update_editor_from_message'],"// Update the editor's excerpts before taking the snapshot used below."),
 (439,439,'follow.v',['update_editor_from_message'],"// Deserialize the editor state, omitting malformed/unresolvable anchors."),
 (452,453,'follow.v',['update_editor_from_message'],"// Wait until all referenced buffer operations have arrived before changing\n\t// the editor's selection or scroll state."),
 (468,468,'follow.v',['update_editor_from_message'],"// Update the editor's state. A selection takes precedence over scroll."),
 (580,582,'follow.v',['deserialize_path_excerpts_and_wait_for_anchors'],"// Without this wait, anchor resolution can race ahead of the leader's\n\t// pending operations and trip panic_bad_anchor on a stale snapshot."),
 (737,737,'item.v',['Editor.tab_content_text'],"// Use the same logic as the displayed title for consistency."),
 (807,807,'item.v',['Editor.tab_content'],"// Whether the file was saved in the past but is now deleted."),
 (957,957,'item.v',['Editor.save'],"// Add metadata tracking the number of automatic saves."),
 (975,977,'item.v',['Editor.save'],"// Untitled excerpts can only be persisted by save_as. Skipping them\n\t\t\t// prevents one untitled result from aborting a whole multibuffer save."),
 (1091,1091,'item.v',['Editor.breadcrumbs'],"// Non-singleton breadcrumbs are displayed on sticky file headers instead."),
 (1137,1138,'item.v',['Editor.added_to_workspace'],"// Load persisted folds only when the editor has none. This also handles\n\t// manually opened files, outside the workspace restoration flow."),
 (1328,1329,'persistence.v',['RestoreTask.run'],"// A renamed language must not prevent the buffer from being restored."),
 (1338,1338,'persistence.v',['RestoreTask.run'],"// First create an empty buffer; inserting text afterwards sets dirty."),
 (1344,1344,'persistence.v',['RestoreTask.run'],"// Then set text and forget the insertion transaction so restored content\n\t\t// does not become an undoable edit at the beginning of the new session."),
 (1404,1408,'persistence.v',['RestoreTask.run'],"// A standalone file has no worktree. Open its buffer directly; the\n\t\t\t// deserialize_to caller must add the item to the correct pane."),
 (1474,1475,'persistence.v',['Editor.serialize'],"// All includes dirty buffers even in worktree-less windows: hot exit also\n\t// works for an empty window and for individually opened files."),
 (1636,1636,'item.v',['Editor.tab_description'],"// Panes increase detail until tabs with the same filename become distinct."),
 (1686,1686,'search.v',['SearchHitContext.for_hit'],"// Replace-all commonly expands several hits against the same line."),
 (1952,1953,'search.v',['Editor.replace_all'],"// Regex variables need the context of each hit; one replacement cannot be\n\t// reused across all matches. The same-line cache avoids repeated expansion."),
 (1975,1977,'search.v',['Editor.match_index_for_direction'],"// Start at the cursor, advance count times in the requested direction and wrap."),
 (2010,2012,'search.v',['Editor.match_index_for_direction'],"// The first cursor-relative jump above already accounts for one step."),
 (2021,2023,'search.v',['Editor.match_index_for_direction'],"// Preserve the source's len - 1 adjustment, including its boundary\n\t\t// behavior; this translation does not silently change Rust navigation."),
 (2191,2192,'open.v',['open_resolved_target'],"// Open a path-like target and apply an optional one-based row/column. Directory\n// targets activate the project panel. A missing or unsupported target is false."),
 (2326,2326,'helpers.v',['path_for_file'],"// Ensure we always render at least the filename."),
 (2339,2339,'helpers.v',['path_for_file'],"// The full_path method allocates, so avoid calling it if height is zero."),
 (2357,2360,'persistence.v',['restore_serialized_buffer_contents'],"// Restoring by overwriting disk-loaded text is deliberately simple. It keeps\n// git diff bases and other load metadata without persisting them separately."),
 (2367,2368,'persistence.v',['restore_serialized_buffer_contents'],"// The restored mtime lets the next edit detect dirty/conflicted disk state."),
 (2434,2439,'helpers.v',['compute_format_target'],"// Modifications modes format only unstaged lines. Missing diffs either skip or\n// fall back to all buffers; a present empty diff never triggers a fallback."),
 (2502,2504,'helpers.v',['compute_modified_ranges'],"// Expand unstaged changes to full lines, then merge adjacent hunks. An empty\n// result means no formatable modifications. The host creates CRDT text anchors."),
 (2513,2513,'helpers.v',['compute_modified_ranges'],"// Deletion-only hunks produce no buffer content to format."),
]

def write(suffix, value):
    (repo_path(ROOT, Path("docs") / (f'editor_items_{suffix}.json'))).write_text(json.dumps(value,indent=2,ensure_ascii=False)+'\n')

def blob(raw):
    return hashlib.sha1(b'blob '+str(len(raw)).encode()+b'\0'+raw).hexdigest()

def record(root):
    path=root/SOURCE if root.is_dir() else root
    raw=path.read_bytes()
    assert len(raw)==129446 and raw.count(b'\n')==3555
    inv=inventory(path,True,True,True,True)
    assert inv['production_sections']==[{'start_line':1,'end_line':2604}]
    assert len(inv['functions'])==98 and len(inv['comments'])==62
    inv['file']=SOURCE
    declared=declarations('editoritems')
    def target(symbols):
        assert symbols and all(s in declared for s in symbols),symbols
        return {'v_symbols':symbols,'v_files':sorted({declared[s] for s in symbols})}
    functions=[]
    byline={}
    for item in inv['functions']:
        name=item['rust_name']
        if item['rust_owner']=='impl SearchHitContext':symbol='SearchHitContext.'+name
        elif item['rust_owner']=='free' or name in STATIC:symbol=name
        else:symbol='Editor.'+name
        symbols=[symbol]+EXTRA.get(item['source_line'],[])
        mapped={k:item[k] for k in ('source_line','end_line','rust_owner','rust_name')}
        mapped.update(status='translated',**target(symbols))
        functions.append(mapped);byline[item['source_line']]=symbols
    adapted={}
    for start,end,file,symbols,comment in GROUPS:
        assert comment in (ROOT/'modules/editor/editoritems'/file).read_text(),(file,comment)
        target(symbols)
        for line in range(start,end+1):
            adapted[line]={'translated_v_file':'editoritems/'+file,'translated_comment':comment,'implementation_symbols':symbols}
    ledger=['// SPDX-License-Identifier: GPL-3.0-or-later','// Copyright Zed Industries, Inc. Original comments retained for source auditing.','module editoritems','']
    comments=[]
    for i,c in enumerate(inv['comments'],1):
        marker=f"items.rs:L{c['line']}:C{i:03d}"
        ledger+=['// '+marker]+['// '+line for line in c['text'].splitlines()]+['']
        comments.append({'source_line':c['line'],'text':c['text'],'marker':marker,'v_file':'editoritems/source_comments.v',**adapted[c['line']]})
    (ROOT/'modules/editor/editoritems/source_comments.v').write_text('\n'.join(ledger).rstrip()+'\n')
    write('source_inventory',inv)
    write('comment_preservation',{'source':SOURCE,'comments':comments})
    production=''.join(raw.decode().splitlines(keepends=True)[:2604])
    masked,_=mask_rust(production)
    def mapped(line):
        owner=next((f for f in inv['functions'] if f['source_line']<=line<=f['end_line']),None)
        assert owner is not None,line
        return {'status':'translated',**target(byline[owner['source_line']])}
    macros=[{'source_line':masked[:m.start()].count('\n')+1,'rust_name':m[1]+'!',**mapped(masked[:m.start()].count('\n')+1)}
        for m in re.finditer(r'(?<!\w)((?:\w+::)*\w+)!\s*(?:\w+\s*)?[(\[{]',masked)]
    ownership=('Scoped iterator predicates and callbacks borrow snapshots. FollowTask owns the taken protocol state and project; SaveTask retains selected buffer Entity owners and uses a weak editor. '
        'Native Task owns its Request and explicit Entity captures, cancels unfinished work and releases once. SearchTask owns its snapshot and sync.arc-backed SharedQuery; every chunk Request owns a snapshot and clones the same query Arc; all starts precede awaits and receivers are collected in order. '
        'RestorationWrite owns a concrete RestorationWriter interface payload and a strong editor Entity. WeakEntity uses a native allocation-generation token and cannot resurrect reused IDs. No retained closure relies on a capture-bearing V FnType field.')
    closures=[{'source_line':line,'source_parameters':production[start:end],'ownership':ownership,**mapped(line)} for line,start,end in closure_sites(masked)]
    asyncs=[{'source_line':masked[:m.start()].count('\n')+1,'ownership':ownership,**mapped(masked[:m.start()].count('\n')+1)}
        for m in re.finditer(r'\basync\s+(?:move\s+)?\{',masked)]
    derives=[{'source_line':masked[:m.start()].count('\n')+1,'status':'translated','v_files':['editoritems/types.v','editoritems/search.v'],
        'adaptation':'Restoration maps and arrays have empty defaults and independent IClone snapshots; SearchHitContext has an empty cache and explicit row presence. V struct diagnostics retain field structure.'}
        for m in re.finditer(r'#\[derive\([^]]*\)\]',masked)]
    write('translation_map',{'source':SOURCE,'commit':COMMIT,'module':'editoritems','functions':functions,'macros':macros,'closures':closures,'async_blocks':asyncs,'derives':derives,
        'ownership_adaptations':{'mode':'Unmodified V -ownership; no unsafe blocks, checker exemptions or compiler changes.','captures':ownership,
            'borrows':'Read-only receivers and native callback arguments borrow with &; mutable state uses mut. Returned text/cache snapshots copy explicitly; owning futures consume their receiver on run.',
            'external':'NativeApi consists of typed sibling operations and capture-free callback functions. Missing operations error or panic; source-local branches stay in V.'}})
    cargo=(path.parents[1]/'Cargo.toml').read_bytes()
    assert b'license = "GPL-3.0-or-later"' in cargo
    write('upstream',{'rank':75,'repository':'https://github.com/zed-industries/zed','commit':COMMIT,'path':SOURCE,'url':f'https://github.com/zed-industries/zed/blob/{COMMIT}/{SOURCE}',
        'sha256':hashlib.sha256(raw).hexdigest(),'git_blob':blob(raw),'bytes':len(raw),'lines':raw.count(b'\n'),'production_sections':inv['production_sections'],
        'production_functions':98,'interface_declarations':0,'production_comments':62,'production_macros':len(macros),'closures':len(closures),'derives':len(derives),'separate_async_blocks':len(asyncs),
        'excluded_test_helpers':0,'excluded_inline_test_modules':inv['excluded_inline_test_modules'],'license':'GPL-3.0-or-later','license_source':'crates/editor/Cargo.toml','cargo_git_blob':blob(cargo)})
    assert check('editoritems','editor_items_translation_map.json','editor_items_source_inventory.json',98)
    print(f'editoritems: 98 bodies, 62 comments, {len(macros)} macros, {len(closures)} closures, {len(asyncs)} async blocks')

if __name__=='__main__':record(Path(sys.argv[1]))
