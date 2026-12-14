#!/usr/bin/env python3
"""Reproduce the rank-71 source inventory, coverage, comments and provenance."""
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
SOURCE = 'crates/action_log/src/action_log.rs'
COMMIT = '1ee5d079e0c70319134f3579db345be210b808bb'
SHA = '6d4f25936516270825545b6fde19d3573cdb5e5d00883e67faf889480b0f411a'
FUNCTIONS = {
67: ['new_action_log'], 78: ['ActionLog.with_linked_action_log'],
83: ['ActionLog.project'], 87: ['ActionLog.file_read_time'],
91: ['ActionLog.update_file_read_time'], 103: ['ActionLog.remove_file_read_time'],
113: ['ActionLog.track_buffer_internal'], 215: ['ActionLog.handle_buffer_event'],
239: ['ActionLog.handle_buffer_edited'], 246: ['ActionLog.handle_buffer_file_changed'],
281: ['ActionLog.maintain_diff', 'ActionLog.maintain_diff_loop', 'ActionLog.git_base_changed'],
328: ['ActionLog.track_edits'], 376: ['ActionLog.keep_committed_edits', 'keep_matching_committed_edits'],
470: ['ActionLog.update_diff'], 532: ['ActionLog.buffer_read'], 537: ['ActionLog.buffer_read_impl'],
555: ['ActionLog.buffer_created'], 560: ['ActionLog.buffer_created_impl'],
578: ['ActionLog.buffer_edited'], 583: ['ActionLog.buffer_edited_impl'],
608: ['ActionLog.will_delete_buffer'], 640: ['ActionLog.keep_edits_in_range'],
711: ['ActionLog.reject_edits_in_ranges'], 895: ['ActionLog.keep_all_edits'],
923: ['ActionLog.reject_all_edits', 'join_tasks', 'Task.wait'],
967: ['ActionLog.has_pending_undo'], 971: ['ActionLog.set_last_reject_undo'],
975: ['ActionLog.undo_last_reject', 'join_tasks', 'Task.wait'],
1022: ['ActionLog.changed_buffers'], 1033: ['ActionLog.diff_stats'],
1038: ['ActionLog.stale_buffers'], 1061: ['single_file'], 1069: ['all_files'],
1096: ['metrics_for_buffer'], 1104: ['ActionLogMetrics.add_edits'],
1110: ['ActionLogMetrics.add_edit'], 1116: ['telemetry_report_accepted_edits'],
1127: ['telemetry_report_rejected_edits'], 1138: ['apply_non_conflicting_edits'],
1204: ['diff_snapshots', 'merge_snapshot_edits'], 1228: ['point_to_row_edit'],
1286: ['TrackedBuffer.has_edits'], 1295: ['TrackedBuffer.schedule_diff_update'],
}
# Each original comment also has an explanation adjacent to its V logic/types.
GROUPS = [
(20,20,'types.v','pub struct PerBufferUndo',['ActionLog.reject_edits_in_ranges'],
 'One rejected buffer owns its anchor/text restoration records and a native weak token;\nundo does not keep a closed buffer alive.'),
(28,37,'types.v','pub struct UndoBufferStatus',['ActionLog.reject_edits_in_ranges','ActionLog.undo_last_reject'],
 'Undo distinguishes modified buffers from agent-created buffers. When an existing\nfile was overwritten, reject restores its old contents and undo restores the agent\ntext. Recreating a newly deleted file is unsupported, matching the source TODO.'),
(43,46,'types.v','pub struct LastRejectUndo',['ActionLog.set_last_reject_undo','ActionLog.undo_last_reject'],
 'The most recent reject owns an ordered list of per-buffer restoration records.'),
(50,62,'types.v','pub struct ActionLog',['new_action_log','ActionLog.buffer_read_impl','ActionLog.file_read_time'],
 'Track tool actions for one thread: retain its project and ordered buffer trackers,\nforward reads/writes to an optional linked review log, and retain only the latest\nreject undo. Per-agent absolute-path mtimes detect external changes; forwarding a\nread must not imply that the linked agent itself read that file.'),
(67,67,'log.v','pub fn new_action_log',['new_action_log'],
 'Create an empty action log that takes ownership of its project entity lease.'),
(258,259,'log.v','// Stop tracking a tool-edited buffer',['ActionLog.handle_buffer_file_changed'],
 'When an external actor deletes a tool-edited buffer, remove its tracker.'),
(270,272,'log.v','// External resurrection clears',['ActionLog.handle_buffer_file_changed'],
 'When an externally resurrected buffer was tracked as deleted, discard its old\nreview state and register it again as an ordinary modified buffer.'),
(417,418,'edits.v','// Matching committed and unreviewed edits',['keep_matching_committed_edits'],
 'Accept a committed hunk only when its old row range and replacement text match\nthe pending agent edit; a matching range alone is insufficient.'),
(532,532,'log.v','pub fn (mut log ActionLog) buffer_read(',['ActionLog.buffer_read'],
 'Track this agent read so a later user edit can make the buffer stale.'),
(544,544,'log.v','// Linked agents may not have read',['ActionLog.buffer_read_impl'],
 'Forward the read for shared review tracking while leaving the linked agent\'s\nfile-read timestamp untouched.'),
(555,555,'log.v','pub fn (mut log ActionLog) buffer_created(',['ActionLog.buffer_created'],
 'Track a file created by the agent so its context and review state can refresh.'),
(567,567,'log.v','// Forwarding Created must not imply',['ActionLog.buffer_created_impl'],
 'Forward creation without recording a read timestamp for an agent that may\nnever have read the file.'),
(578,578,'log.v','pub fn (mut log ActionLog) buffer_edited(',['ActionLog.buffer_edited'],
 'Record an agent edit and its version, then queue an agent-authored diff update.'),
(590,590,'log.v','// The read timestamp remains local',['ActionLog.buffer_edited_impl'],
 'A forwarded edit affects shared review state, but its read mtime belongs only\nto the agent that actually performed the operation.'),
(609,609,'log.v','// File-read-time removal may propagate',['ActionLog.will_delete_buffer'],
 'Deleting a tracked file may remove its file-read timestamp from linked logs.'),
(729,729,'review.v','// Capture the agent\'s text before restoring',['ActionLog.reject_edits_in_ranges'],
 'Save the agent text before replacing an overwritten file with its original\ncontents, so a later undo can restore the rejected text.'),
(756,758,'review.v','// Delete a new AI-created file only',['ActionLog.reject_edits_in_ranges'],
 'Delete an agent-created file with no previous contents only if its version and\ntext still match the tracked agent snapshot, proving no user edit was added.'),
(784,789,'review.v','// When edits cannot be disentangled',['ActionLog.reject_edits_in_ranges'],
 'If user and AI edits cannot be separated, preserve both instead of risking\ndata loss. TODO: disable Reject after user editing or distinguish the authors.'),
(807,807,'review.v','// Clear tracked edits and restart',['ActionLog.reject_edits_in_ranges'],
 'After restoring a deleted buffer, discard its old review patch and track it\nagain as though the agent had just read it.'),
(862,862,'review.v','// Capture the agent text at the anchored',['ActionLog.reject_edits_in_ranges'],
 'Before each hunk is reverted, capture the current agent text under the same\nstable anchors so undo can restore it after the replacement.'),
(928,928,'review.v','// Starting a new reject clears',['ActionLog.reject_all_edits'],
 'Discard the previous undo as soon as a new reject-all operation begins.'),
(954,954,'review.v','// Retain the undo information only',['ActionLog.reject_all_edits'],
 'Publish a new last-reject undo only when at least one buffer has restoration\ninformation; all save/delete tasks still join regardless of that decision.'),
(975,977,'review.v','pub fn (mut log ActionLog) undo_last_reject(',['ActionLog.undo_last_reject'],
 'Restore the most recent rejected agent changes on a best-effort basis. Skip\nclosed buffers and anchors belonging to another buffer; valid records retain\nthe native CRDT anchor behavior for externally changed buffers.'),
(986,986,'review.v','// A WeakEntity must not resurrect',['ActionLog.undo_last_reject','WeakEntity.upgrade'],
 'Skip a native buffer whose generation-safe weak entity can no longer upgrade.'),
(1022,1022,'log.v','pub fn (log &ActionLog) changed_buffers(',['ActionLog.changed_buffers'],
 'Return buffer and diff entity leases for buffers with unreviewed diff hunks,\nin the same ordered traversal as the source BTreeMap.'),
(1033,1033,'log.v','pub fn (log &ActionLog) diff_stats(',['ActionLog.diff_stats'],
 'Sum the added and removed row counts across all currently unreviewed buffers.'),
(1038,1038,'log.v','pub fn (log &ActionLog) stale_buffers(',['ActionLog.stale_buffers'],
 'Report nondeleted file-backed buffers whose current vector version differs\nfrom the version last read or edited by this agent.'),
(1153,1153,'edits.v','// Advance old edits before or intersecting',['apply_non_conflicting_edits'],
 'Advance old edits that precede or intersect the incoming user edit. Preserve\nempty-range boundary conflicts and the original rebasing row deltas.'),
(1179,1179,'edits.v','// The edit does not intersect the old patch',['apply_non_conflicting_edits'],
 'An independent user edit can be applied to the old text after adjusting its\nold row range for both previously applied and rebased deltas.'),
]

def write(suffix, data):
    (repo_path(ROOT, Path("docs") / (f'action_log_{suffix}.json'))).write_text(json.dumps(data, indent=2, ensure_ascii=False)+'\n')

def blob(raw):
    return hashlib.sha1(b'blob '+str(len(raw)).encode()+b'\0'+raw).hexdigest()

def record(path):
    raw=path.read_bytes()
    assert hashlib.sha256(raw).hexdigest()==SHA
    inv=inventory(path,True,True,True,True)
    inv['file']=SOURCE
    assert inv['production_sections']==[{'start_line':1,'end_line':1305}]
    assert len(inv['comments'])==56 and sum(not f['test_only'] for f in inv['functions'])==43
    write('source_inventory',inv)
    found=declarations('actionlog')
    def targets(symbols):
        assert symbols and all(s in found for s in symbols),symbols
        return {'v_symbols':symbols,'v_files':sorted({found[s] for s in symbols})}
    funcs=[]
    for f in inv['functions']:
        result={key:f[key] for key in ('source_line','end_line','rust_owner','rust_name')}
        if f['test_only']:
            result.update(status='excluded_test',v_symbols=[],v_files=[],reason='top50 scope excludes inline tests and test-support-only helpers')
        else:
            result.update(status='translated',**targets(FUNCTIONS[f['source_line']]))
        funcs.append(result)
    for name in {g[2] for g in GROUPS}:
        p=ROOT/'modules/text/actionlog'/name
        cleaned=re.sub(r'^[ \t]*// BEGIN action_log source comments L\d+-L\d+\n.*?^[ \t]*// END action_log source comments\n','',p.read_text(),flags=re.M|re.S)
        p.write_text(cleaned)
    translated={}
    for first,last,name,anchor,symbols,comment in GROUPS:
        p=ROOT/'modules/text/actionlog'/name
        text=p.read_text(); start=text.find(anchor)
        assert start>=0,(name,anchor)
        start=text.rfind('\n',0,start)+1
        indent=re.match(r'[ \t]*',text[start:])[0]
        block='\n'.join(indent+'// '+line if line else indent+'//' for line in comment.splitlines())
        p.write_text(text[:start]+indent+f'// BEGIN action_log source comments L{first}-L{last}\n'+block+'\n'+indent+'// END action_log source comments\n'+text[start:])
        for line in range(first,last+1):
            translated[line]={'translated_v_file':'actionlog/'+name,'translated_comment':block,'implementation_symbols':symbols}
    ledger='actionlog/source_comments.v'
    out=['// SPDX-License-Identifier: GPL-3.0-or-later','// Copyright Zed Industries, Inc. Original production comments retained verbatim.','module actionlog','']
    comments=[]
    for i,c in enumerate(inv['comments'],1):
        marker=f"action_log.rs:L{c['line']}:C{i:03d}"
        out+=['// '+marker]+['// '+line for line in c['text'].splitlines()]+['']
        adapted=translated[c['line']]
        comments.append({'source_line':c['line'],'text':c['text'],'marker':marker,'v_file':ledger,'v_files':[ledger,adapted['translated_v_file']],**adapted})
    (repo_path(ROOT, ledger)).write_text('\n'.join(out).rstrip()+'\n')
    write('comment_preservation',{'source':SOURCE,'comments':comments})
    production=''.join(raw.decode().splitlines(keepends=True)[:1305])
    masked,_=mask_rust(production)
    def mapped(line):
        enclosing=next(f for f in inv['functions'] if f['source_line']<=line<=f['end_line'])
        if enclosing['test_only']:return {'status':'excluded_test','v_symbols':[],'v_files':[]}
        return {'status':'translated',**targets(FUNCTIONS[enclosing['source_line']])}
    macros=[]
    for m in re.finditer(r'(?<!\w)((?:\w+::)*\w+)!\s*(?:\w+\s*)?[(\[{]',masked):
        line=masked[:m.start()].count('\n')+1
        macros.append({'source_line':line,'rust_name':m[1]+'!',**mapped(line)})
    ownership=('Owning captures become queued Snapshot/Entity/Task leases; reads use scoped & borrows. '
       'Diff updates are serialized by maintain_diff with buffer events first. Native callback results preserve await errors; '
       'save/delete calls start owned task tickets, joined by Task.wait. Weak buffer upgrade is atomic and generation-safe.')
    closures=[{'source_line':line,'source_parameters':production[start:end],'ownership':ownership,**mapped(line)}
              for line,start,end in closure_sites(masked)]
    asyncs=[]
    for m in re.finditer(r'\basync\s+(?:move\s+)?\{',masked):
        line=masked[:m.start()].count('\n')+1
        asyncs.append({'source_line':line,'ownership':ownership,**mapped(line)})
    derives=[]
    for m in re.finditer(r'#\[derive\([^]]*\)\]',masked):
        line=masked[:m.start()].count('\n')+1
        derives.append({'source_line':line,'status':'translated','v_files':['actionlog/types.v','actionlog/native.v'],
          'adaptation':'Scalar statuses/ranges/statistics use Copy; owning undo records and snapshots implement IClone, with real Arc clones for native identity. Status tags retain Created payloads; version equality compares replica clocks and zero defaults explicitly.'})
    write('translation_map',{'source':SOURCE,'commit':COMMIT,'module':'actionlog','functions':funcs,'macros':macros,'closures':closures,'async_blocks':asyncs,'derives':derives,
      'ownership_adaptations':{
        'mode':'Unmodified V -ownership with no unsafe ownership bypasses.',
        'owned':'ActionLog owns ordered trackers, row patches, snapshots and undo records; consumes project and linked-log leases.',
        'sharing':'Entity/Snapshot/Host handles share real sync.arc.Arc allocations. Copies retain native identities; Drop releases native entity/snapshot/resource/task leases.',
        'weak':'WeakEntity owns an Arc-shared generation-safe native weak token. Its atomic upgrade adopts an already-retained native strong entity, avoiding duplicate retention and numeric-ID resurrection.',
        'borrow':'Private data_ref()/host() use scoped references; public Snapshot.data() returns owned data and project()/changed/stale results retain independent Arc leases. Buffer inputs borrow explicitly and clone only when retained. These adaptations strengthen safe public lifetimes without disabling ownership checks.',
        'optional':'Internal optional owners use private zero-or-one arrays, preserving absence vs presence without the compiler boxed-option temporary cleanup defect. Read-only optional telemetry is borrowed.',
        'await':'GPUI executor drives a cancellable per-tracker maintain_diff queue. Its await-result adapters resolve actual native work. Save/delete tickets start immediately and are joined later; failures retain undo state and are logged/ignored only where upstream does.',
        'external':'GPUI, native CRDT snapshots/anchors/edit histories, BufferDiff, language line_diff, filesystem and project task execution are explicit typed contracts. All selected-source review, routing, rebase, selection and undo decisions execute in V.'}})
    cargo=path.parents[1]/'Cargo.toml'
    cargo_raw=cargo.read_bytes()
    assert b'license = "GPL-3.0-or-later"' in cargo_raw
    write('upstream',{'rank':71,'repository':'https://github.com/zed-industries/zed','commit':COMMIT,'path':SOURCE,
      'url':f'https://github.com/zed-industries/zed/blob/{COMMIT}/{SOURCE}','sha256':SHA,'git_blob':blob(raw),'bytes':len(raw),'lines':raw.count(b'\n'),
      'production_sections':inv['production_sections'],'production_functions':43,'interface_declarations':0,'production_comments':56,
      'production_macros':len(macros),'closures':len(closures),'derives':len(derives),'separate_async_blocks':len(asyncs),
      'excluded_test_helpers':1,'excluded_inline_test_modules':inv['excluded_inline_test_modules'],'license':'GPL-3.0-or-later',
      'license_source':'crates/action_log/Cargo.toml','cargo_git_blob':blob(cargo_raw)})
    assert check('actionlog','action_log_translation_map.json','action_log_source_inventory.json',43)
    print(f'Recorded actionlog: 43 production functions, 1 excluded helper, 56 comments, {len(macros)} macros, {len(closures)} closures, {len(derives)} derives, {len(asyncs)} async blocks.')

if __name__=='__main__':record(Path(sys.argv[1]))
