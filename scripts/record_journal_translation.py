#!/usr/bin/env python3
"""Reproduce rank 69 provenance, coverage and adapted comments from pinned Rust."""
from repository_layout import repo_path
from pathlib import Path
import hashlib, json, re, sys
from source_inventory import inventory, mask_rust
from check_translation import declarations, check, check_parallel_port_comments
from audit_ranks_94_96_98 import closure_sites

ROOT=Path(__file__).resolve().parents[1]
SOURCE='crates/gpui/src/profiler/journal.rs'
COMMIT='1ee5d079e0c70319134f3579db345be210b808bb'
SHA='f3e4dd3ea6fbb101d1bd1a192345731629782cc42c91bae53caf99a0dc04d77f'
LAST=1513

def write(suffix, value):
    (repo_path(ROOT, Path("docs") / (f'journal_{suffix}.json'))).write_text(json.dumps(value,indent=2,ensure_ascii=False)+'\n')

def fn_symbol(header):
    m=re.search(r'^(?:pub\s+)?fn\s+(?:\(([^\n]*?)\)\s+)?(?:(\w+)\.)?(\w+)(?:\[[^\n]*?\])?\(',header,re.M)
    assert m,header
    receiver=m[1].split('[',1)[0].split()[-1].lstrip('&') if m[1] else m[2]
    return (receiver+'.' if receiver else '')+m[3]

def record(path):
    raw=path.read_bytes()
    assert hashlib.sha256(raw).hexdigest()==SHA
    inv=inventory(path,True,True,True,True);inv['file']=SOURCE
    assert inv['production_sections']==[{'start_line':1,'end_line':LAST}]
    assert len(inv['comments'])==281 and sum(not f['test_only'] for f in inv['functions'])==93
    write('source_inventory',inv)
    texts={}
    for file in (ROOT/'modules/gpui/gpuijournal').glob('*.v'):
        if file.name.endswith('_test.v') or file.name=='source_comments.v':continue
        text=re.sub(r'^// BEGIN journal adapted comments\n.*?^// END journal adapted comments\n','',file.read_text(),flags=re.M|re.S)
        file.write_text(text);texts[file.name]=text
    found=declarations('gpuijournal');anchors={}
    for file,text in texts.items():
        for marker in re.finditer(r'^// journal\.rs:(L\d+(?:, L\d+)*)\n',text,re.M):
            header=re.search(r'^(?:pub\s+)?fn\s+[^\n]+',text[marker.end():],re.M)[0]
            for line in re.findall(r'L(\d+)',marker[1]):
                anchors[int(line)]=(file,marker[0].rstrip('\n'),fn_symbol(header))
    def targets(symbols):
        assert all(s in found for s in symbols),symbols
        return {'v_symbols':symbols,'v_files':sorted({found[s] for s in symbols})}
    functions=[]
    for f in inv['functions']:
        item={k:f[k] for k in ('source_line','end_line','rust_owner','rust_name')}
        if f['test_only']:item.update(status='excluded_test',v_symbols=[],v_files=[])
        else:
            assert f['source_line'] in anchors,f
            symbols=[anchors[f['source_line']][2]]
            if f['source_line']==840:symbols+=['PowerObserver.system_sleep','PowerObserver.system_wake','WakeRefreshTask.complete']
            item.update(status='translated',**targets(symbols))
            if f.get('declaration_only'):item['mapping_kind']='native_clock_binding'
        functions.append(item)
    production=''.join(raw.decode().splitlines(keepends=True)[:LAST]);masked,_=mask_rust(production)
    def excluded(line):return 760<=line<=831
    def source_function(line):
        fs=[f for f in inv['functions'] if not f['test_only'] and f['source_line']<=line<=f['end_line']]
        return min(fs,key=lambda f:f['end_line']-f['source_line']) if fs else None
    def site(line):
        f=source_function(line)
        symbols=[] if excluded(line) else ([anchors[f['source_line']][2]] if f else ['new_thread_journal','with_journal'])
        if f and f['source_line']==840:symbols+=['PowerObserver.system_sleep','PowerObserver.system_wake','WakeRefreshTask.complete']
        return {'source_line':line,'status':'translated' if symbols else 'excluded_test',**targets(symbols)}
    ownership=('Read-only inputs use scoped references; mut writer/sealer/collector parameters are exclusive borrows. '
        'Retained timing values and completion records own their data. Ring/counter sharing uses real sync.arc owners. '
        'Callbacks capture owned clones or scalars. Turn guards retain an Arc context lease; slot guards borrow with explicit lifetimes and Drop; '
        'optional slot guards explicitly defer an idempotent release. Atomic admission precedes payload locks.')
    macros=[dict(site(masked[:m.start()].count('\n')+1),rust_name=m[1]+'!') for m in re.finditer(r'(?<!\w)((?:\w+::)*\w+)!\s*(?:\w+\s*)?[(\[{]',masked)]
    closures=[dict(site(line),source_parameters=production[a:b],ownership=ownership) for line,a,b in closure_sites(masked)]
    async_blocks=[dict(site(masked[:m.start()].count('\n')+1),ownership=ownership) for m in re.finditer(r'\basync\s+(?:move\s+)?\{',masked)]
    derives=[{'source_line':masked[:m.start()].count('\n')+1,'status':'translated','v_files':['gpuijournal/types.v','gpuijournal/ring.v'],
        'adaptation':'Scalar metadata/enums retain Copy and V equality/debug output. Static-name fields become owned strings in IClone payloads; deep snapshot clones replace Rust Copy. ForegroundJournal.clone retains Arc identity.'} for m in re.finditer(r'#\[derive\([^]]*\)\]',masked)]
    write('translation_map',{'source':SOURCE,'commit':COMMIT,'module':'gpuijournal','functions':functions,'macros':macros,'closures':closures,'derives':derives,'async_blocks':async_blocks,
        'ownership_adaptations':{'mode':'Unmodified V -ownership; no checker suppression.','details':ownership,
        'thread_local':'App supplies one owned ThreadJournal per foreground thread. Reinstallation shares its ring; calls on other threads do nothing. Explicit owned context replaces Rust TLS roots and releases at App teardown.',
        'cleanup':'Private shared wrappers are destroyed only after final enclosing Arc release. A C ABI helper destroys an unlocked RwMutex and frees its wrapper after V payload cleanup; no algorithm/check is moved into C.',
        'time':'Unsigned nanoseconds have a 584-year range. Clock overflow is rejected. macOS uses full-width integer multiply/divide and rejects u64 overflow; Windows saturates conversion.'}})

    # Map type/variant/field documentation to its V declaration and nearby
    # executable methods. Function documentation maps directly via source IDs.
    type_symbols={
      'ForegroundEvent':'ForegroundEvent.start_time','InputTiming':'record_input','PlatformSignal':'record_platform_signal',
      'FrameSkipReason':'record_frame_skipped','FrameSkipped':'record_frame_skipped','PollSummary':'PollSummary.add',
      'SmallPollFlush':'ForegroundJournalWriter.fold_small_poll','PresentedFrame':'PresentedFrame.dirty_to_present_duration',
      'IntervalBoundary':'IntervalBoundary.end_time','FrameStateChange':'ForegroundJournalWriter.record_frame_state',
      'ForegroundJournalEntry':'JournalPublisher.publish','FrameSnapshot':'FrameSnapshot.occupancy',
      'ForegroundRunnableCounter':'new_foreground_runnable_counter','WindowFrameState':'new_window_frame_state',
      'ForegroundJournalWriter':'new_foreground_journal_writer','ForegroundTurnGuard':'foreground_turn',
      'JournalSlot':'new_journal_slot','JournalSlotReadGuard':'try_read_guard','JournalRing':'new_journal_ring',
      'PendingJournalEntry':'JournalPublisher.publish_one','JournalPublisher':'new_journal_publisher',
      'ForegroundJournal':'new_foreground_journal','DrainedEntries':'ForegroundJournalCollector.collect_unseen',
      'ForegroundJournalCollector':'ForegroundJournalCollector.collect_unseen','IntervalSealer':'new_interval_sealer'}
    items=[]
    for m in re.finditer(r'(?m)^(?:pub(?:\([^)]*\))?\s+)?(struct|enum)\s+(\w+)',masked):
        name=m[2]
        if name not in type_symbols:continue
        candidate=next(((file,match[0]) for file,text in texts.items() for match in re.finditer(r'^(?:pub\s+)?(?:struct|enum)\s+'+name+r'\b[^\n]*',text,re.M)),None)
        assert candidate,name
        start=masked[:m.start()].count('\n')+1;begin=masked.find('{',m.end());end=begin+1;depth=1
        while depth:
            if masked[end]=='{':depth+=1
            elif masked[end]=='}':depth-=1
            end+=1
        items.append((start,masked[:end].count('\n')+1,candidate[0],candidate[1],type_symbols[name]))
    def comment_target(line):
        if excluded(line):return 'context.v','pub fn new_thread_journal_with_capacity','new_thread_journal_with_capacity'
        f=source_function(line)
        if f:return anchors[f['source_line']]
        enclosing=[i for i in items if i[0]<=line<=i[1]]
        if enclosing:return min(enclosing,key=lambda i:i[1]-i[0])[2:]
        if 37<=line<=70:
            if line>=61:return 'ring.v','pub fn journal_capacity_for_budget','journal_capacity_for_budget'
            if line>=56:return 'sealer.v','fn (mut sealer IntervalSealer) push_event','IntervalSealer.push_event'
            if line>=50:return 'writer.v','pub fn (mut writer ForegroundJournalWriter) detect_suspend','ForegroundJournalWriter.detect_suspend'
            if line>=42:return 'writer.v','pub fn (mut writer ForegroundJournalWriter) has_unexpired_pending_frame','ForegroundJournalWriter.has_unexpired_pending_frame'
            return 'context.v','pub fn record_task_poll','record_task_poll'
        forward=[i for i in items if 0<i[0]-line<24]
        if forward:return min(forward,key=lambda i:i[0])[2:]
        after=[f for f in inv['functions'] if not f['test_only'] and f['source_line']>line]
        if after:return anchors[min(after,key=lambda f:f['source_line'])['source_line']]
        return 'ring.v','pub fn new_foreground_journal','new_foreground_journal'
    substitutions={'TASK_POLL_FLOOR':'task_poll_floor','FRAME_DEADLINE':'frame_deadline','MAX_INTERVAL_EVENTS':'max_interval_events',
      'MIN_DETECTED_SUSPEND':'min_detected_suspend','MAX_JOURNAL_ENTRIES':'journal_capacity_for_budget()',
      'MAX_PENDING_JOURNAL_ENTRIES':'max_pending_journal_entries','Self::':'','Window::refresh_visibility':'NativeApi.refresh_visibility',
      'the Copy':'the owned snapshot copy','the Release store below':'the sequentially consistent atomic store below'}
    ledger=['// SPDX-License-Identifier: Apache-2.0','// Copyright Zed Industries, Inc. Exact source comments retained for audit.','module gpuijournal','']
    comments=[];grouped={}
    for index,c in enumerate(inv['comments'],1):
        line=c['line'];marker=f'journal.rs:L{line}:C{index:03d}'
        ledger+=['// '+marker]+['// '+part for part in c['text'].splitlines()]+['']
        file,anchor,symbol=comment_target(line)
        assert symbol in found,(line,symbol)
        adapted=re.sub(r'^\s*//[/!]?\s?','',c['text'])
        adapted=re.sub(r'\[`([^`]+)`\]',r'`\1`',adapted)
        for old,new in substitutions.items():adapted=adapted.replace(old,new)
        adapted=adapted.replace('::','.')
        if not adapted.strip():adapted='Documentation paragraph break.'
        if excluded(line):adapted='Test-only upstream helper (excluded from production): '+adapted
        translated=f'journal translated L{line}'
        grouped.setdefault((file,anchor),[]).extend(['// '+translated]+['// '+part for part in adapted.splitlines()])
        comments.append({'source_line':line,'text':c['text'],'marker':marker,'v_file':'gpuijournal/source_comments.v',
            'v_files':['gpuijournal/source_comments.v','gpuijournal/'+file],'implementation_symbols':[symbol],
            'translated_v_file':'gpuijournal/'+file,'translated_marker':translated,'translated_comment':adapted,
            'scope':'excluded_test_comment' if excluded(line) else 'production'})
    for (file,anchor),lines in grouped.items():
        text=texts[file];at=text.find(anchor);assert at>=0,(file,anchor)
        at=text.rfind('\n',0,at)+1
        texts[file]=text[:at]+'// BEGIN journal adapted comments\n'+'\n'.join(lines)+'\n// END journal adapted comments\n'+text[at:]
    for file,text in texts.items():(ROOT/'modules/gpui/gpuijournal'/file).write_text(text)
    (ROOT/'modules/gpui/gpuijournal/source_comments.v').write_text('\n'.join(ledger).rstrip()+'\n')
    write('comment_preservation',{'source':SOURCE,'comments':comments})
    write('upstream',{'rank':69,'repository':'https://github.com/zed-industries/zed','commit':COMMIT,'path':SOURCE,
      'url':f'https://github.com/zed-industries/zed/blob/{COMMIT}/{SOURCE}','sha256':SHA,'git_blob':'4c810f86b3248f44b937ec6f63b828f24a39d139',
      'bytes':len(raw),'lines':raw.count(b'\n'),'production_sections':inv['production_sections'],'production_functions':90,
      'interface_declarations':3,'production_comments':281,'excluded_test_helpers':5,'excluded_inline_test_modules':inv['excluded_inline_test_modules'],
      'license':'Apache-2.0','license_source':'crates/gpui/Cargo.toml','cargo_git_blob':'415400b4738c51f34a23e2e93d84e8fee8707106'})
    assert check('gpuijournal','journal_translation_map.json','journal_source_inventory.json',93)
    assert check_parallel_port_comments('gpuijournal','journal',281,LAST,5)
    print(f'Recorded rank 69: 90 bodies, 3 declarations, 281 comments, {len(macros)} macros, {len(closures)} closures, {len(derives)} derives, {len(async_blocks)} async blocks.')

if __name__=='__main__':record(Path(sys.argv[1]))
