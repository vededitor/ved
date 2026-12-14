#!/usr/bin/env python3
"""Record all rank-31 source functions, comments, closures and async boundaries.
Usage: python3 scripts/record_project_core_translation.py /path/to/project.rs
"""
from repository_layout import repo_path
from pathlib import Path
import hashlib
import json
import re
import sys
from source_inventory import inventory, mask_rust
from check_translation import declarations, check
from audit_ranks_94_96_98 import closure_sites

ROOT=Path(__file__).resolve().parents[1]
SOURCE='crates/project/src/project.rs'
COMMIT='1ee5d079e0c70319134f3579db345be210b808bb'
SHA='3a5060e4d987b6a035ac37039977aefd27c6588157fc2032262e8baa6b7ffe60'
BLOB='d036d7c5b0a69409c6212b12007be11e9874a63b'


def mapped(function):
    name, owner = function['rust_name'], function['rust_owner']
    if function['test_only']: return []
    if owner=='free': return [name]
    if owner=='impl Project' and name=='handle_search_candidate_buffers': return ['Project.handle_search_candidate_buffers','CandidateSearchTask.run','send_search_candidate_batches']
    if owner=='impl Project' and name=='synchronize_remote_buffers': return ['Project.synchronize_remote_buffers','run_buffer_operations','send_buffer_operations']
    if owner=='impl Project' and name=='release': return ['Project.release','Project.drop']
    if owner.startswith('pub trait ProjectItem'): return [('ProjectItemFactory.' if name=='try_open' else 'ProjectItem.')+name]
    if 'fuzzy_nucleo::PathMatchCandidateSet' in owner: return ['PathMatchCandidateSet.nucleo_'+name]
    if 'PathMatchCandidateSetNucleoIter' in owner: return ['PathMatchCandidateSetNucleoIter.'+name]
    if 'PathMatchCandidateSetIter' in owner: return ['PathMatchCandidateSetIter.'+name]
    if 'PathMatchCandidateSet' in owner: return ['PathMatchCandidateSet.'+name]
    if 'SettingsLocation' in owner: return ['SettingsLocation.'+name]
    if ' for ' in owner:
        typ=owner.rsplit(' for ',1)[1].split('<')[0].strip()
    else:
        typ=owner.split()[-1].split('<')[0]
    return [typ+'.'+name]


def write(suffix,value):
    (repo_path(ROOT, Path("docs") / (f'project_core_{suffix}.json'))).write_text(json.dumps(value,indent=2,ensure_ascii=False)+'\n')


def record(path):
    raw=path.read_bytes()
    assert hashlib.sha256(raw).hexdigest()==SHA
    assert hashlib.sha1(b'blob '+str(len(raw)).encode()+b'\0'+raw).hexdigest()==BLOB
    inv=inventory(path,True,True,True,True);inv['file']=SOURCE
    assert len(inv['functions'])==358 and len(inv['comments'])==244
    assert sum(not f['test_only'] for f in inv['functions'])==346
    assert inv['production_sections']==[{'start_line':1,'end_line':7483}]
    write('source_inventory',inv)
    declared=declarations('projectcore')
    def target(names):
        assert all(name in declared for name in names),names
        return {'v_symbols':names,'v_files':sorted({declared[name] for name in names})}
    functions=[]
    for function in inv['functions']:
        item={key:function[key] for key in ('rust_owner','rust_name','source_line','end_line')}
        item['status']='excluded_test' if function['test_only'] else 'translated'
        item.update(target(mapped(function)))
        if function.get('declaration_only'):item['mapping_kind']='typed_project_item_contract'
        functions.append(item)
    def body_at(line):
        inside=[f for f in inv['functions'] if f['source_line']<=line<=f['end_line']]
        if inside:return min(inside,key=lambda f:f['end_line']-f['source_line'])
        return next((f for f in inv['functions'] if f['source_line']>=line and not f['test_only']),inv['functions'][-1])
    production=''.join(raw.decode().splitlines(keepends=True)[:7483])
    masked,_=mask_rust(production)
    ownership='Local iteration borrows inputs, owned payloads move into typed requests, and native Entity/Arc clones preserve allocation identity. Native awaits settle before the next V continuation; pending UI responses retain Host/channel leases without retaining Project.'
    def site(line):
        function=body_at(line)
        return {'source_line':line,'status':'excluded_test' if function['test_only'] else 'translated',**target(mapped(function))}
    macros=[]
    for match in re.finditer(r'(?<!\w)((?:\w+::)*\w+)!\s*(?:\w+\s*)?[(\[{]',masked):
        line=masked[:match.start()].count('\n')+1
        macros.append({**site(line),'rust_name':match[1]+'!'})
    closures=[{**site(line),'source_parameters':production[start:end],'ownership':ownership}
              for line,start,end in closure_sites(masked)]
    async_blocks=[]
    for match in re.finditer(r'\basync\s+(?:move\s+)?\{',masked):
        line=masked[:match.start()].count('\n')+1
        async_blocks.append({**site(line),'ownership':ownership})
    derives=[]
    for match in re.finditer(r'#\[derive\([^]]*\)\]',masked):
        line=masked[:match.start()].count('\n')+1
        derives.append({'source_line':line,'status':'translated','v_files':['projectcore/types.v','projectcore/models.v'],
          'adaptation':'Scalar enums/records copy; owning records explicitly implement IClone with deep value copies, while Native/WeakNative and completion defaults retain real sync.arc sharing. Equality is structural; formatter and streaming HashSink methods preserve selected debug/hash fields; wire decoding and Settings registration use typed external adapters.'})
    write('translation_map',{'source':SOURCE,'commit':COMMIT,'module':'projectcore','functions':functions,'macros':macros,'closures':closures,'derives':derives,'async_blocks':async_blocks,
      'ownership_adaptations':{
        'borrows':'Read-only inputs and receivers use &, mutation uses mut. Public snapshots own independent storage rather than exporting unchecked references.',
        'immutable_paths':'Arc<RelPath> becomes an independently owning normalized string. This preserves immutable values and ordering; it intentionally does not preserve path allocation sharing. Completion defaults and Native handles still use real sync.arc.',
        'project_item':'ProjectItem instance methods use a V interface; the static generic try_open contract is an explicit typed ProjectItemFactory callback returning an optional owning buffer result.',
        'native_handles':'Each Native constructed from an adapter reply adopts one newly acquired native lease; clone shares its Arc, downgrade is Weak, and final Drop releases the lease exactly once. Borrowed numeric entity IDs never imply a new lease.',
        'retention':'Models is Arc<shared ModelsState>. RemotelyCreatedModelGuard keeps only Weak; first retain captures buffers/worktrees, additions retain while count is positive, and the last guard clears both collections.',
        'continuations':'Selected-file branch/order logic is V. NativeApi.call consumes each owning request. A typed scheduler owns CandidateSearchTask and invokes its V run body; the handler registers its task lease and returns before completion. Search sender loops, private filtering and Done ordering are V. Buffer synchronization runs buffers concurrently while awaiting chunks sequentially, rejoins every result and preserves source error order. UI pending values own channel/Host but no Project.',
        'project_drop':'Idempotent release is invoked by Project Drop before destructive field resets and final Host release. The consuming request boundary and field resets avoid observed borrow/clone cleanup omissions in the pinned compiler.',
        'file_ids':'A process-static atomic allocates file-transfer IDs across independent Hosts, preserving Rust NEXT_FILE_ID semantics.',
        'downloads':'Downloads holds shared mutex-protected state. Registration precedes RPC, completion extracts bytes under lock, and filesystem writes occur after releasing the lock.',
        'iterators':'Fuzzy candidate iterators own immutable snapshots; this keeps the Rust traversal order while eliminating escaping snapshot borrows.',
        'dependencies':'GPUI, protobuf, serde, native filesystem, language snapshots, stores and executors have typed enum-tagged leaf adapters. Missing adapters fail explicitly.'}})
    # Keep all exact source comments, including notes within excluded test helpers.
    ledger='projectcore/source_comments.v'
    lines=['// SPDX-License-Identifier: GPL-3.0-or-later','// Original project.rs comments retained with source coordinates.','module projectcore','']
    comments=[]
    insertions={}
    declaration=re.compile(r'^(?:pub\s+)?fn\s+(?:\(([^\n]*?)\)\s+)?(?:(\w+)\.)?(\w+)(?:\[[^\n]*?\])?\(',re.M)
    for file in (ROOT/'modules/project/projectcore').glob('*.v'):
        if file.name=='source_comments.v':continue
        text=re.sub(r'^// project\.rs adapted L\d+:C\d+\n.*?^// end project\.rs adapted L\d+:C\d+\n','',file.read_text(),flags=re.M|re.S)
        file.write_text(text)
    anchors={}
    for file in (ROOT/'modules/project/projectcore').glob('*.v'):
        if file.name=='source_comments.v':continue
        text=file.read_text()
        for match in declaration.finditer(text):
            receiver=match[1].split('[',1)[0].split()[-1].lstrip('&') if match[1] else match[2]
            symbol=(receiver+'.' if receiver else '')+match[3]
            anchors[symbol]=(file,match.start())
    replacements={'[`Worktree`]':'Worktree','[`ProjectEntryId`]':'entry ID','[`ProjectPath`]':'ProjectPath','Self::':'','&mut App':'native application context','&AppContext':'native application context','`None`':'an absent value','`Some(ProjectPath)`':'an owning ProjectPath result','`Entity`':'native Entity lease','`Arc`':'Arc','`cx`':'the host context','`drop(guard)`':'guard destruction','`Project`':'Project','Vec<':'array of ','Arc<':'shared owner of '}
    for index,comment in enumerate(inv['comments'],1):
        line=comment['line'];function=body_at(line)
        if function['test_only']:
            symbol='Project.local'
        elif 209<=line<=298:symbol='Project.local' if line<259 else 'RemotelyCreatedModelGuard.drop'
        elif 299<=line<=335:symbol='Project.send_buffer_ordered_messages'
        elif 336<=line<=451:symbol='Project.emit'
        elif 571<=line<=640:symbol='Completion.fmt'
        elif 1181<=line<=1210:symbol='Project.diagnostic_summary'
        elif 6875<=line<=6888:symbol='ProjectGroupKey.new'
        else:symbol=mapped(function)[0]
        assert symbol in anchors,symbol
        file,offset=anchors[symbol]
        marker=f'project.rs:L{line}:C{index:03d}'
        adapted_marker=f'project.rs adapted L{line}:C{index:03d}'
        plain=re.sub(r'^\s*//[/!]?[ \t]?','',comment['text'],flags=re.M).strip()
        for old,new in replacements.items():plain=plain.replace(old,new)
        if function['test_only']:plain='Upstream test-helper note (the helper itself is excluded): '+plain
        if not plain:plain='Source paragraph separator.'
        lines+=['// '+marker]+['// '+text for text in comment['text'].splitlines()]+['']
        block='// '+adapted_marker+'\n'+'\n'.join('// '+text for text in plain.splitlines())+'\n// end '+adapted_marker+'\n'
        insertions.setdefault(file,{}).setdefault(offset,[]).append(block)
        comments.append({'source_line':line,'text':comment['text'],'marker':marker,'v_file':ledger,'v_files':[ledger],
          'implementation_symbols':[symbol],'translated_v_file':str(file.relative_to(ROOT)),'translated_marker':adapted_marker,'translated_comment':plain})
    for file,positions in insertions.items():
        text=file.read_text()
        for offset,blocks in sorted(positions.items(),reverse=True):text=text[:offset]+''.join(blocks)+text[offset:]
        file.write_text(text)
    (repo_path(ROOT, ledger)).write_text('\n'.join(lines).rstrip()+'\n')
    write('comment_preservation',{'source':SOURCE,'comments':comments})
    cargo=path.parents[1]/'Cargo.toml';cargo_raw=cargo.read_bytes()
    write('upstream',{'rank':31,'repository':'https://github.com/zed-industries/zed','commit':COMMIT,'path':SOURCE,'url':f'https://github.com/zed-industries/zed/blob/{COMMIT}/{SOURCE}',
      'git_blob':BLOB,'sha256':SHA,'bytes':len(raw),'lines':raw.count(b'\n'),'production_sections':inv['production_sections'],
      'production_functions':342,'interface_declarations':4,'excluded_helpers':12,'production_comments':244,'production_macros':sum(m['status']=='translated' for m in macros),
      'closures':sum(c['status']=='translated' for c in closures),'derives':len(derives),'separate_async_blocks':sum(a['status']=='translated' for a in async_blocks),
      'excluded_inline_test_modules':inv['excluded_inline_test_modules'],'license':'GPL-3.0-or-later','license_source':'crates/project/Cargo.toml',
      'cargo_git_blob':hashlib.sha1(b'blob '+str(len(cargo_raw)).encode()+b'\0'+cargo_raw).hexdigest(),'cargo_sha256':hashlib.sha256(cargo_raw).hexdigest()})
    assert check('projectcore','project_core_translation_map.json','project_core_source_inventory.json',346)
    print('Recorded rank 31: 342 bodies, 4 trait signatures, 12 excluded helpers, 244 comments,',len(macros),'macros,',len(closures),'closures,',len(derives),'derives,',len(async_blocks),'async blocks.')

if __name__=='__main__':record(Path(sys.argv[1]))
