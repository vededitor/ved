#!/usr/bin/env python3
"""Reproduce rank-77 production coverage, comment preservation and provenance."""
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
SOURCE = 'crates/git_ui/src/branch_picker.rs'
COMMIT = '1ee5d079e0c70319134f3579db345be210b808bb'
SHA = 'b8e91a1fc33db763ebf594655b38781b2f3f33b1fdb18310154ed365d89bf648'
FUNCTIONS = {
52:['checkout_branch'], 61:['switch'], 70:['open'], 91:['popover'],
111:['select_popover'], 136:['select_modal'], 159:['select_embedded'],
192:['create_embedded'], 219:['new_list','BranchList.on_picker_dismiss'],
237:['new_inner'], 258:['new_select','BranchList.on_picker_dismiss'],
291:['new_inner_with_behavior','BranchList.repository_changed','BranchList.finish_loader'],
417:['new_embedded'], 444:['BranchList.handle_modifiers_changed'],
456:['BranchList.handle_delete'], 472:['BranchList.handle_force_delete'],
488:['BranchList.set_branch_filter'], 505:['BranchList.branch_filter_menu_open'],
513:['BranchList.cycle_branch_filter'], 522:['BranchList.focus_handle'],
528:['BranchList.render','BranchList.dispatch','BranchList.mouse_down_out'],
601:['Entry.as_branch'],608:['Entry.name'],639:['BranchFilter.next'],647:['BranchFilter.label'],
660:['branch_filter_menu','BranchList.select_filter_menu'],
725:['BranchSelectionBehavior.selected_branch'],734:['BranchSelectionBehavior.is_select_only'],
748:['selection_context'],778:['BranchSelectionContext.priority'],
794:['BranchSelectionContext.is_active_branch'],800:['BranchSelectionContext.is_active_upstream'],
806:['BranchSelectionContext.is_on_active_branch_remote'],832:['delete_branch_command'],
845:['BranchDeleteForceDeletePrompt.matches'],858:['unmerged_branch_force_delete_prompt'],
862:['force_delete_prompt_for_branch_delete_error'],884:['new_delete_tooltip'],
903:['DeleteBranchTooltip.render'],946:['branch_matches_ref'],950:['branch_remote_name'],
959:['sort_branch_entries','compare_entry_keys'],985:['process_branches','compare_branch_keys'],
1024:['new_delegate'],1065:['BranchListDelegate.is_select_only'],
1069:['BranchListDelegate.branch_filter_trigger'],1078:['branch_filter_tooltip'],
1090:['BranchListDelegate.is_force_delete_hovering_index'],1094:['BranchList.create_branch'],
1120:['BranchList.create_remote'],1140:['BranchList.delete_at'],1260:['remote_provider_icons'],
1283:['picker_name'],1287:['BranchListDelegate.placeholder_text'],1298:['BranchListDelegate.no_matches_text'],
1307:['BranchList.render_editor'],1389:['BranchListDelegate.editor_position'],
1400:['BranchListDelegate.render_header'],1423:['BranchListDelegate.has_another_open_menu'],
1428:['BranchListDelegate.match_count'],1432:['BranchListDelegate.selected_index'],
1436:['BranchListDelegate.set_selected_index'],
1445:['BranchListDelegate.update_matches','BranchListDelegate.begin_update','MatchJob.evaluate','BranchListDelegate.finish_update'],
1581:['BranchList.confirm'],1659:['BranchList.dismissed'],
1664:['BranchList.render_match','BranchList.dispatch_binding','BranchListDelegate.set_delete_hover'],
2021:['BranchList.render_footer','footer_button'],
}

# Explanations live next to the translated logic, in addition to the exact ledger.
GROUPS = [
(35,35,'types.v',['BranchList.handle_delete'], '// Delete a branch; a remote branch means only its local tracking ref.'),
(37,37,'types.v',['BranchList.handle_force_delete'], '// Force-delete a branch; a remote branch still means only its local tracking ref.'),
(39,39,'types.v',['BranchList.dispatch'], '// Show all branches.'),
(41,41,'types.v',['BranchList.dispatch'], '// Show only local branches.'),
(43,43,'types.v',['BranchList.dispatch'], '// Show only remote branches.'),
(45,45,'types.v',['BranchList.cycle_branch_filter'], '// Cycle through branch filters.'),
(47,47,'types.v',['BranchList.dispatch'], '// Toggle the branch filter menu.'),
(159,160,'picker.v',['select_embedded'], '// Embedded selectors let their parent draw the surface and own dismissal.'),
(180,181,'picker.v',['select_embedded'], '// A submenu would obscure this popover\'s filter. Disable the hidden menu and\n\t// reset only this delegate to All so a saved global filter cannot trap users.'),
(568,569,'picker.v',['BranchList.mouse_down_out'], '// The deferred filter popover lies outside the picker bounds but belongs to\n\t// the same interaction. Clicking inside it must not cancel the branch list.'),
(630,630,'types.v',['BranchFilter.accepts'], '// Show both local and remote branches.'),
(632,632,'types.v',['BranchFilter.accepts'], '// Only show local branches.'),
(634,634,'types.v',['BranchFilter.accepts'], '// Only show remote branches.'),
(822,822,'types.v',['BranchListDelegate.finish_update'], '// Display the list of branches and remote candidates.'),
(824,824,'types.v',['BranchListDelegate.finish_update'], '// Enter the URL of a new remote.'),
(826,826,'types.v',['BranchList.confirm'], '// The URL has been accepted; enter its remote name next.'),
(828,828,'types.v',['BranchListDelegate.finish_update'], '// Enter a new branch name.'),
(862,863,'types.v',['force_delete_prompt_for_branch_delete_error'], '// Git exposes these failures as localized stderr. This deliberately best-effort\n// English check falls back to the unmodified error toast for other locales.'),
(904,905,'render.v',['DeleteBranchTooltip.render'], '// `git branch -dr` always skips the merged check; remote-tracking refs have\n\t// no distinct force-delete affordance and do not delete the remote branch.'),
(985,987,'types.v',['process_branches'], '// Collapse tracked remote refs for checkout to avoid detached HEAD. Keep them for\n// diff-base selection because a local branch and its upstream can point at different commits.'),
(1541,1542,'picker.v',['BranchListDelegate.finish_update'], '// Only a creation-only list changes state; matching existing branches keep\n\t\t// List state so the usual footer buttons remain visible.'),
(1639,1640,'actions.v',['BranchList.confirm'], '// Keep the modal and its focus so the user can name the remote first.'),
]

def write(suffix, data):
    (repo_path(ROOT, Path("docs") / (f'branch_picker_{suffix}.json'))).write_text(json.dumps(data, indent=2, ensure_ascii=False)+'\n')

def blob(raw):
    return hashlib.sha1(b'blob '+str(len(raw)).encode()+b'\0'+raw).hexdigest()

def record(path):
    raw=path.read_bytes()
    assert hashlib.sha256(raw).hexdigest()==SHA
    inv=inventory(path,True,True,True,True)
    inv['file']=SOURCE
    assert inv['production_sections']==[{'start_line':1,'end_line':2187}]
    assert sum(not f['test_only'] for f in inv['functions'])==67
    assert len(inv['comments'])==31
    write('source_inventory',inv)
    declared=declarations('branchpicker')
    def targets(symbols):
        assert symbols and all(s in declared for s in symbols), symbols
        return {'v_symbols':symbols,'v_files':sorted({declared[s] for s in symbols})}
    functions=[]
    for f in inv['functions']:
        result={k:f[k] for k in ('source_line','end_line','rust_owner','rust_name')}
        if f['test_only']:
            result.update(status='excluded_test',v_symbols=[],v_files=[],reason='top50 excludes inline tests and their inspection helpers')
        else:
            result.update(status='translated',**targets(FUNCTIONS[f['source_line']]))
        functions.append(result)
    adapted={}
    for first,last,name,symbols,comment in GROUPS:
        assert comment in (ROOT/'modules/git/branchpicker'/name).read_text(), (name,comment)
        assert all(s in declared for s in symbols)
        for line in range(first,last+1):
            adapted[line]={'translated_v_file':'branchpicker/'+name,'translated_comment':comment,'implementation_symbols':symbols}
    ledger='branchpicker/source_comments.v'
    out=['// SPDX-License-Identifier: GPL-3.0-or-later','// Copyright Zed Industries, Inc. Original production comments retained verbatim.','module branchpicker','']
    comments=[]
    for i,c in enumerate(inv['comments'],1):
        marker=f"branch_picker.rs:L{c['line']}:C{i:03d}"
        out+=['// '+marker]+['// '+line for line in c['text'].splitlines()]+['']
        comments.append({'source_line':c['line'],'text':c['text'],'marker':marker,'v_file':ledger,**adapted[c['line']]})
    (repo_path(ROOT, ledger)).write_text('\n'.join(out).rstrip()+'\n')
    write('comment_preservation',{'source':SOURCE,'comments':comments})
    production=''.join(raw.decode().splitlines(keepends=True)[:2187])
    masked,_=mask_rust(production)
    def mapped(line):
        owner=next((f for f in inv['functions'] if f['source_line']<=line<=f['end_line']),None)
        if owner and owner['test_only']:return {'status':'excluded_test','v_symbols':[],'v_files':[]}
        symbols=FUNCTIONS[owner['source_line']] if owner else ['BranchList.dispatch']
        return {'status':'translated',**targets(symbols)}
    macros=[]
    for m in re.finditer(r'(?<!\w)((?:\w+::)*\w+)!\s*(?:\w+\s*)?[(\[{]',masked):
        line=masked[:m.start()].count('\n')+1
        macros.append({'source_line':line,'rust_name':m[1]+'!',**mapped(line)})
    ownership=('Move captures become owned MatchJob snapshots, Task tickets or render plans. '
        'Task repository captures exist only for create/change/delete branch; create-remote and loader tasks own the returned receiver without retaining the initiating entity. DetachedTaskCaptures transfers the Host and the actual capture set; failed detachment preserves the original task. '
        'Repository/focus/selection-callback captures use explicit Arc-backed Entity clones; '
        'workspace and tooltip references use generation-safe native WeakEntity leases. '
        'Scoped predicate and layout reads borrow; retained UI bindings own their lease arrays. '
        'Native await callbacks must serialize updates and never retain borrowed V arguments.')
    closures=[{'source_line':line,'source_parameters':production[start:end],'ownership':ownership,**mapped(line)}
        for line,start,end in closure_sites(masked)]
    asyncs=[]
    for m in re.finditer(r'\basync\s+(?:move\s+)?\{',masked):
        line=masked[:m.start()].count('\n')+1
        asyncs.append({'source_line':line,'ownership':ownership,**mapped(line)})
    derives=[]
    for m in re.finditer(r'#\[derive\([^]]*\)\]',masked):
        derives.append({'source_line':masked[:m.start()].count('\n')+1,'status':'translated','v_files':['branchpicker/types.v','branchpicker/native.v'],
            'adaptation':'Scalar enums retain value copying, equality and enum formatting; owned Branch/Entry/Text/context snapshots implement IClone; Entry has structural equality including its branch and highlighted positions. PickerState uses a tag with a separately owned URL and is inspected without consuming the delegate. Retained native captures clone Arc identity rather than underlying UI state.'})
    write('translation_map',{'source':SOURCE,'commit':COMMIT,'module':'branchpicker','functions':functions,'macros':macros,'closures':closures,'async_blocks':asyncs,'derives':derives,
        'ownership_adaptations':{'mode':'Unmodified V -ownership; no unsafe blocks or ownership-checker bypasses.',
            'owners':'BranchList, MatchJob, MatchResult, Task, DetachedTaskCaptures and Subscription are unique owners. Arrays, maps and strings retain inferred owned destruction.',
            'shared':'Entity and Host clones share real sync.arc allocations. Selection callbacks retain their original capture token; WeakEntity uses native identity plus generation.',
            'borrows':'Accessors and predicates borrow receivers through &. Entry.as_branch returns an independent owning Branch snapshot because the pinned compiler accepted an optional receiver-linked reference escaping local storage; the removed borrowing API and accepted probe are documented. Async/render boundaries also use owning snapshots.',
            'async':'MatchJob captures snapshot/filter/selection before matching. finish_update reads the current state and restore selection. Default loaders start independently. Task retains a repository Entity only for create/change/delete branch; create-remote/default-branch/remote-URL tasks own only their receivers. DetachedTaskCaptures transfers the Host plus actual per-operation Entity captures; failure leaves the original Task cancellable. Unique Task drop cancels unfinished work; detach transfers native ownership exactly once. The native await bridge runs serialized without mutable reentry.',
            'render':'UiNode owns exact layout choices and action bindings, including cloned focus/picker leases. The host provides GPUI layout/render primitives and dispatches bindings into the V methods.'}})
    cargo=path.parents[1]/'Cargo.toml'
    cargo_raw=cargo.read_bytes()
    assert b'license = "GPL-3.0-or-later"' in cargo_raw
    write('upstream',{'rank':77,'repository':'https://github.com/zed-industries/zed','commit':COMMIT,'path':SOURCE,'url':f'https://github.com/zed-industries/zed/blob/{COMMIT}/{SOURCE}',
        'sha256':SHA,'git_blob':blob(raw),'bytes':len(raw),'lines':raw.count(b'\n'),'production_sections':inv['production_sections'],
        'production_functions':67,'interface_declarations':0,'production_comments':31,'production_macros':sum(item['status']!='excluded_test' for item in macros),'closures':len(closures),'derives':len(derives),'separate_async_blocks':len(asyncs),
        'excluded_test_helpers':2,'excluded_inline_test_modules':inv['excluded_inline_test_modules'],'license':'GPL-3.0-or-later','license_source':'crates/git_ui/Cargo.toml','cargo_git_blob':blob(cargo_raw)})
    assert check('branchpicker','branch_picker_translation_map.json','branch_picker_source_inventory.json',67)
    print(f'branchpicker: 31 comments, {sum(item['status']!='excluded_test' for item in macros)} production macros, {len(closures)} closures and {len(asyncs)} async blocks recorded')

if __name__=='__main__':
    supplied=Path(sys.argv[1])
    record(supplied/SOURCE if supplied.is_dir() else supplied)
