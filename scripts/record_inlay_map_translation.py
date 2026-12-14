#!/usr/bin/env python3
"""Record and verify rank 102's exact production bodies and translated comments."""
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
SOURCE = 'crates/editor/src/display_map/inlay_map.rs'
COMMIT = '1ee5d079e0c70319134f3579db345be210b808bb'
BLOB = '39b941fc12fbec1a2cb6600e5dd8fdb229f8c7b1'
MAP = {
50:['InlaySnapshot.deref'],65:['Transform.summary'],88:['TransformSummary.has_inlays'],94:['zero_transform_summary'],98:['TransformSummary.add_summary'],
112:['InlayOffset.add'],120:['InlayOffset.sub'],129:['InlayOffset.sub_assign'],140:['InlayOffset.add_bytes'],146:['InlayOffset.add_assign'],155:['InlayOffset.add_assign_bytes'],161:['zero_inlay_offset'],165:['InlayOffset.add_summary'],
176:['InlayPoint.add'],184:['InlayPoint.sub'],190:['zero_inlay_point'],194:['InlayPoint.add_summary'],200:['zero_buffer_offset'],204:['MultiBufferOffset.add_summary'],210:['zero_buffer_point'],214:['Point.add_summary'],
250:['InlayChunks.seek'],262:['InlayChunks.offset'],271:['InlayChunks.next','ChunkRenderer.render'],499:['InlayBufferRows.seek'],524:['InlayBufferRows.next'],543:['new_inlay_point'],547:['InlayPoint.row'],
554:['new_inlay_map'],575:['InlayMap.sync','sync_map'],731:['InlayMap.splice','splice_map'],782:['InlayMap.current_inlays'],
857:['InlaySnapshot.to_point'],881:['InlaySnapshot.len'],886:['InlaySnapshot.max_point'],891:['InlaySnapshot.to_offset'],912:['InlaySnapshot.to_buffer_point'],926:['InlaySnapshot.to_buffer_offset'],941:['InlaySnapshot.to_inlay_offset'],978:['InlaySnapshot.to_inlay_point'],982:['InlaySnapshot.buffer_offset_to_inlay_ranges','InlayRanges.next'],1027:['InlaySnapshot.buffer_offset_to_inlay_point_cursor'],1037:['InlaySnapshot.inlay_point_cursor'],1046:['InlaySnapshot.clip_point'],1137:['InlaySnapshot.inlay_bias_at_point'],1147:['InlaySnapshot.text_summary'],1152:['InlaySnapshot.text_summary_for_range'],1210:['InlaySnapshot.row_infos'],1238:['InlaySnapshot.line_len'],1249:['InlaySnapshot.chunks'],1298:['InlaySnapshot.inlay_offset_range'],1322:['InlaySnapshot.inlay_hint_at_offset'],1335:['InlaySnapshot.check_invariants'],1362:['InlayPointCursor.map'],1415:['BufferOffsetToInlayPointCursor.reset'],1420:['BufferOffsetToInlayPointCursor.map'],1470:['push_isomorphic']}

# Every production source comment has a V-specific counterpart beside its owning
# declaration, in addition to the original indexed source ledger.
COMMENTS = {
1:('new_inlay_map','The inlay map is one layer of the editor display map; its role is described by DisplayMap.'),
2:('new_inlay_map','The same transform and coordinate conventions also apply to the other display layers.'),
3:('new_inlay_map','This module documents conventions shared with those other layers.'),
4:('new_inlay_map','The following paragraph describes the two owning state containers.'),
5:('new_inlay_map','InlayMap maintains an ordered []Inlay array and its current immutable InlaySnapshot.'),
6:('new_inlay_map','InlaySnapshot retains an Arc to an ordered TransformTree; the current SumTree adapter uses an array.'),
32:('new_inlay_map','InlayMap decides where the inlays are displayed.'),
33:('new_inlay_map','The display-map overview supplies the broader layer composition.'),
34:('new_inlay_map','See the upstream display_map documentation for that layer composition.'),
81:('TransformSummary.has_inlays','TransformSummary.input summarizes the text before inserting inlays.'),
83:('TransformSummary.has_inlays','TransformSummary.output summarizes the text after inserting inlays.'),
232:('InlayChunks.next','Each emitted Chunk carries text plus character-start, tab and newline bitmaps; the cursor stores the next slice position.'),
244:('InlayChunks.next','An InlayChunk.renderer value requests custom rendering of that inlay.'),
287:('InlayChunks.next','When already at a transform boundary, advance to the next transform before yielding text.'),
294:('InlayChunks.next','Choose the isomorphic split boundary, rounding a partial UTF-8 character upward.'),
441:('InlayChunks.next','Choose the inlay split boundary while respecting the next highlight endpoint.'),
445:('InlayChunks.next','A zero-width split still consumes one UTF-8 character so iteration makes progress.'),
605:('sync_map','With no current or previous inlays, rebuilding one isomorphic transform is the passthrough fast path.'),
606:('sync_map','Forward the unchanged buffer edit coordinates as InlayEdit values.'),
643:('sync_map','Remove all old transforms and inlays contained in the edit.'),
648:('sync_map','Push the unchanged prefix from the replacement buffer snapshot.'),
686:('sync_map','Append the remaining buffer text after the edit\'s last inserted inlay.'),
698:('sync_map','The current isomorphic remainder can be reused when the next edit does not intersect it.'),
699:('sync_map','Append that remainder and advance the old transform cursor.'),
749:('splice_map','Do not insert inlays whose text is empty.'),
982:('InlaySnapshot.buffer_offset_to_inlay_ranges','Map a buffer offset range into an iterator of InlayRange values.'),
983:('InlaySnapshot.buffer_offset_to_inlay_ranges','Cover only actual buffer text, skipping inlay hint text.'),
984:('InlaySnapshot.buffer_offset_to_inlay_ranges','Without inlays, a nonempty input range yields a single range.'),
985:('InlaySnapshot.buffer_offset_to_inlay_ranges','That range has the same offsets in inlay coordinate space.'),
1401:('BufferOffsetToInlayPointCursor.map','This forward-only cursor maps buffer-offset ranges to inlay-point ranges.'),
1402:('BufferOffsetToInlayPointCursor.map','The ranges cover actual buffer text and omit inserted inlay text.'),
1403:('BufferOffsetToInlayPointCursor.map','The cursor reuses its transform position across calls.'),
1404:('BufferOffsetToInlayPointCursor.map','The next paragraph states its composition and input-order contract.'),
1405:('BufferOffsetToInlayPointCursor.map','This is the streaming equivalent of composing two snapshot operations:'),
1406:('BufferOffsetToInlayPointCursor.map','buffer_offset_to_inlay_ranges maps the buffer ranges,'),
1407:('BufferOffsetToInlayPointCursor.map','then to_point maps their endpoints; this cursor seeks only forward.'),
1408:('BufferOffsetToInlayPointCursor.map','Callers must supply ranges with nondecreasing starting offsets.'),
1415:('BufferOffsetToInlayPointCursor.reset','Reset the cursor to the start to allow a later backward seek.'),
1453:('BufferOffsetToInlayPointCursor.map','Keep the cursor on the transform containing range.end.'),
1454:('BufferOffsetToInlayPointCursor.map','Do not advance beyond it: the next call may have a larger start'),
1455:('BufferOffsetToInlayPointCursor.map','that still falls inside the same transform, and therefore must not'),
1456:('BufferOffsetToInlayPointCursor.map','require the forward-only cursor to seek backward.')}

OWNERSHIP = ('Unmodified V -ownership: InlayMap, Inlay, yielded Chunk strings/arrays and renderer values own their contents; '
 'snapshot clones retain immutable buffer/tree allocations through sync.arc.Arc. Mutating calls take mut loans; '
 'read methods borrow & values. Returned cursors retain cloned immutable snapshot Arc owners; current_inlays and hint payloads return explicit owned clones. '
 'Chunk iterators own cloned highlight descriptors; deref returns a cloned BufferSnapshot owner and synchronous inputs borrow with &/mut; no public iterator or view returns a raw reference. RendererCapture is a real Arc owner of captured text/color. '
 'Yielded chunk text is explicitly copied from a source slice rather than retaining Rust borrowed &str storage. '
 'No ownership suppression, raw pointer escape or compiler modification is used.')

def write(name, value):
    (repo_path(ROOT, Path("docs") / (f'inlay_map_{name}.json'))).write_text(json.dumps(value, indent=2, ensure_ascii=False)+'\n')

def record(path):
    raw=path.read_bytes()
    blob=hashlib.sha1(b'blob '+str(len(raw)).encode()+b'\0'+raw).hexdigest()
    assert blob == BLOB, (blob, BLOB)
    inv=inventory(path,True,True,True,True)
    inv['file']=SOURCE
    assert len(inv['functions']) == 59
    assert sum(not f['test_only'] for f in inv['functions']) == 57
    assert len(inv['comments']) == 42
    write('source_inventory',inv)
    found=declarations('inlaymap')
    def targets(symbols):
        assert all(symbol in found for symbol in symbols), [symbol for symbol in symbols if symbol not in found]
        return {'v_symbols':symbols,'v_files':sorted({found[symbol] for symbol in symbols})}
    entries=[]
    for f in inv['functions']:
        entry={key:f[key] for key in ('source_line','end_line','rust_owner','rust_name')}
        entry.update(status='excluded_test' if f['test_only'] else 'translated',**targets([] if f['test_only'] else MAP[f['source_line']]))
        entries.append(entry)
    production=''.join(raw.decode().splitlines(keepends=True)[:1489])
    masked,_=mask_rust(production)
    line_at=lambda position:masked[:position].count('\n')+1
    def body_at(line):
        return next((f for f in inv['functions'] if f['source_line'] <= line <= f['end_line'] and not f['test_only']),None)
    macros=[]
    for match in re.finditer(r'(?<!\w)((?:\w+::)*\w+)!\s*(?:\w+\s*)?[(\[{]',masked):
        line=line_at(match.start());f=body_at(line)
        if f:macros.append({'source_line':line,'rust_name':match[1]+'!','status':'translated',**targets(MAP[f['source_line']])})
    closures=[]
    for line,start,end in closure_sites(masked):
        f=body_at(line)
        if f:closures.append({'source_line':line,'source_parameters':production[start:end],'status':'translated','ownership':OWNERSHIP,**targets(MAP[f['source_line']])})
    derives=[]
    for match in re.finditer(r'#\[derive\([^]]*\)\]',masked):
        line=line_at(match.start())
        derives.append({'source_line':line,'rust_derive':production[match.start():match.end()],'status':'translated','adaptation':'Scalar coordinate/summary types retain value semantics and structural equality; InlaySnapshot.clone retains Arc owners. Transform and yielded chunks implement IClone; row iterator clones retain the same immutable snapshot owners. Debug and ordering use V structural formatting and explicit point/anchor comparison.'})
    write('translation_map',{'source':SOURCE,'commit':COMMIT,'module':'inlaymap','functions':entries,'macros':macros,'closures':closures,'derives':derives,'ownership_adaptations':{'mode':'Unmodified V -ownership with -no-skip-unused','details':OWNERSHIP,'borrowed_aggregate_adaptation':'The pinned compiler accepted moving a snapshot with a live returned cursor aggregate, even with named lifetimes, Owned and explicit Drop. Returned cursors now retain real Arc snapshot owners instead of storing that unchecked loan. Returned buffer views likewise clone their Arc owner because receiver-returned loans are not reliably retained by the checker. All public returned view/cursor values own their retained state; direct borrow and move rejection fixtures validate the chosen boundary.', 'dependencies':'Materialized buffer/anchor/style data and UiHost are explicit external boundaries; TransformTree uses linear cursors instead of the missing persistent SumTree; see inlay_map_adapters.md.'}})
    for target in (ROOT/'modules/editor/inlaymap').glob('*.v'):
        if target.name == 'source_comments.v':continue
        target.write_text(re.sub(r'^// BEGIN inlay_map adapted L\d+\n.*?^// END inlay_map adapted\n','',target.read_text(),flags=re.M|re.S))
    ledger=['// SPDX-License-Identifier: GPL-3.0-or-later','// Copyright Zed Industries, Inc. Original production comments retained verbatim.','module inlaymap','']
    comments=[]
    for index,c in enumerate(inv['comments'],1):
        line=c['line'];marker=f'inlay_map.rs:L{line}:C{index:03d}'
        ledger += ['// '+marker]+['// '+part for part in c['text'].splitlines()]+['']
        symbol,adapted=COMMENTS[line]
        filename=found[symbol];target=repo_path(ROOT, filename);value=target.read_text();name=symbol.split('.')[-1]
        rx=r'^(?:pub\s+)?fn\s+(?:\([^\n]*\)\s+)?'+re.escape(name)+r'(?:\[[^\n]*?\])?\('
        matches=list(re.finditer(rx,value,re.M))
        if '.' in symbol:
            owner=symbol.split('.')[0]
            matches=[m for m in matches if re.search(r'\([^)]*\b'+re.escape(owner)+r'(?:\[[^\n]*?\])?\)',m[0])]
        assert matches,(line,symbol)
        block=f'// BEGIN inlay_map adapted L{line}\n// {adapted}\n// END inlay_map adapted\n'
        pos=matches[0].start();target.write_text(value[:pos]+block+value[pos:])
        comments.append({'source_line':line,'text':c['text'],'marker':marker,'v_file':'inlaymap/source_comments.v','translated_v_file':filename,'translated_comment':adapted,'implementation_symbols':[symbol]})
    (ROOT/'modules/editor/inlaymap/source_comments.v').write_text('\n'.join(ledger).rstrip()+'\n')
    write('comment_preservation',{'source':SOURCE,'comments':comments})
    cargo=path.parents[2]/'Cargo.toml'
    cargo_raw=cargo.read_bytes()
    cargo_blob=hashlib.sha1(b'blob '+str(len(cargo_raw)).encode()+b'\0'+cargo_raw).hexdigest()
    write('upstream',{'rank':102,'repository':'https://github.com/zed-industries/zed','commit':COMMIT,'path':SOURCE,'url':f'https://github.com/zed-industries/zed/blob/{COMMIT}/{SOURCE}','git_blob':BLOB,'sha256':hashlib.sha256(raw).hexdigest(),'bytes':len(raw),'lines':raw.count(b'\n'),'production_bytes':inv['production_bytes'],'production_sections':inv['production_sections'],'production_functions':57,'interface_declarations':0,'production_comments':42,'production_macros':len(macros),'closures':len(closures),'derives':len(derives),'excluded_test_helpers':2,'excluded_inline_test_modules':inv['excluded_inline_test_modules'],'license':'GPL-3.0-or-later','license_source':'crates/editor/Cargo.toml','license_source_blob':cargo_blob})
    assert check('inlaymap','inlay_map_translation_map.json','inlay_map_source_inventory.json',57)
    print(f'Recorded rank 102: 57 production bodies, 2 excluded helpers, 42 comments, {len(macros)} macros, {len(closures)} closures and {len(derives)} derives.')

if __name__ == '__main__':record(Path(sys.argv[1]))
