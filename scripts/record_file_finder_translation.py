#!/usr/bin/env python3
"""Record and audit the exact rank-103 source and all production comments."""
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
SOURCE = 'crates/file_finder/src/file_finder.rs'
COMMIT = '1ee5d079e0c70319134f3579db345be210b808bb'
BLOB = 'bf936b5872248401e1dc2ff092a4bea1263a547a'
MAP = {
74:['init'],81:['register','FileFinder.toggle'],112:['open','FinderOpenTask.run'],
167:['seed_query'],201:['new_file_finder'],232:['FileFinder.handle_modifiers_changed'],
249:['FileFinder.handle_select_prev'],259:['FileFinder.handle_toggle_ignored'],
278:['FileFinder.go_to_file_split_left'],287:['FileFinder.go_to_file_split_right'],
296:['FileFinder.go_to_file_split_up'],305:['FileFinder.go_to_file_split_down'],
314:['FileFinder.go_to_file_split_inner','OpenTask.run'],349:['FileFinder.open_without_dismiss'],
360:['modal_max_width'],368:['sanitize_file_query'],378:['FileFinder.focus_handle'],384:['FileFinder.render'],
438:['project_panel_cmp'],455:['project_panel_partial_cmp'],483:['Match.relative_path'],491:['Match.abs_path'],
502:['Match.panel_match'],510:['Match.resolve_project_path'],553:['new_selected_match'],
562:['SelectedMatch.equals'],570:['SelectedMatch.equals_match'],589:['Matches.len'],593:['Matches.get'],
597:['Matches.position'],627:['Matches.push_new_matches'],698:['cmp_matches'],753:['match_score'],
764:['matching_history_items'],861:['should_hide_root_in_entry_path'],878:['worktree_names_for_history_matching'],
899:['project_path_for_search_match'],925:['new_found_path'],929:['FoundPath.is_file'],968:['FileSearchQuery.path_query'],
975:['FileSearchQuery.selection_range'],987:['parse_file_search_query'],1021:['parse_line_range_query'],
1041:['buffer_range_for_line_range'],1063:['new_delegate'],1107:['FileFinderDelegate.subscribe_to_updates'],
1132:['FileFinderDelegate.refresh_history','HistoryTask.run'],1194:['FileFinderDelegate.remove_invalid_paths'],
1232:['FileFinderDelegate.prepend_selected_matches'],1261:['FileFinderDelegate.spawn_search','SearchTask.run'],
1386:['FileFinderDelegate.set_search_matches'],1569:['FileFinderDelegate.labels_for_match'],
1722:['FileFinderDelegate.labels_for_path_match'],1770:['FileFinderDelegate.should_strip_diff_prefix'],
1809:['FileFinderDelegate.lookup_absolute_path','AbsoluteTask.run'],1870:['FileFinderDelegate.calculate_selected_index'],
1903:['FileFinderDelegate.key_context'],1909:['FileFinderDelegate.open_selected_file'],
1928:['FileFinderDelegate.open_match','OpenTask.run'],2048:['FileFinderDelegate.confirm_without_dismiss'],
2056:['FileFinderDelegate.open_selected_in_one_split'],2112:['full_path_budget'],2124:['delegate_name'],
2128:['FileFinderDelegate.placeholder_text'],2132:['FileFinderDelegate.searchbar_trailer'],
2169:['FileFinderDelegate.match_count'],2173:['FileFinderDelegate.selected_index'],
2177:['FileFinderDelegate.set_hovered_index'],2182:['FileFinderDelegate.set_selected_index'],
2188:['FileFinderDelegate.separators_after_indices'],2206:['FileFinderDelegate.update_matches','UpdateTask.run'],
2327:['FileFinderDelegate.confirm'],2336:['FileFinderDelegate.supports_multi_select'],
2340:['FileFinderDelegate.is_item_selected'],2347:['FileFinderDelegate.toggle_item_selected'],
2372:['FileFinderDelegate.selected_item_count'],2376:['FileFinderDelegate.clear_selection'],
2380:['FileFinderDelegate.confirm_multi'],2394:['FileFinderDelegate.dismissed'],
2400:['FileFinderDelegate.try_get_preview_data_for_match','create_file_preview'],2421:['FileFinderDelegate.render_match'],
2431:['FileFinderDelegate.render_match_with_checkbox'],2442:['FileFinderDelegate.actions_menu'],
2465:['FileFinderDelegate.render_match_impl'],2558:['new_path_component_slice'],2582:['PathComponentSlice.elision_range']}
IMPL=json.loads((ROOT/'translations/reports/file_finder_method_cleanup_adaptations.json').read_text())['implementations']
for source_line,symbols in MAP.items():
    MAP[source_line]=[entry for symbol in symbols for entry in ([symbol,IMPL[symbol]] if symbol in IMPL else [symbol])]

OWNERSHIP = (
    'V -ownership; synchronous reads borrow with & and mutations with mut. '
    'Host and Target clones are actual sync.arc owners and WeakTarget retains '
    'non-owning entity identity. Native resolver tickets are unique Drop owners. '
    'SearchTask, HistoryTask, AbsoluteTask, UpdateTask, FinderOpenTask and OpenTask '
    'own their captures and are consumed by run or the native executor. '
    'Direct whole-query loans use named lifetimes. String query prefixes, relative paths, indexed matches and PathComponentSlice return independent owned snapshots; compiler misuse probes showed projected references and returned aggregate loans were not retained. Independent '
    'project/path/match snapshots explicitly clone their owned strings and arrays.'
)

DERIVES = {
    434: ('ProjectPanelOrdMatch', ['project_panel_cmp', 'project_panel_partial_cmp'],
          'The transparent Rust wrapper is represented by PathMatch. IClone generates deep owned clones of its path strings and highlight array; V structural equality provides field equality and compiler-generated str provides diagnostic formatting. The separate source Ord/PartialOrd implementations are translated by project_panel_cmp/project_panel_partial_cmp. No Copy ownership is introduced.'),
    460: ('Matches', ['Matches.len', 'Matches.get'],
          'Matches{} supplies the Rust Default state: separate_history=false and an empty owned items array. V compiler-generated str supplies diagnostic formatting. The additional IClone support explicitly clones independent arrays when a snapshot is needed.'),
    466: ('Match', ['history_match', 'search_match', 'Match.relative_path'],
          'Match uses a MatchKind discriminant plus owned variant payload fields. IClone deep-clones all nested strings, arrays and optional path matches; V compiler-generated str supplies diagnostic formatting. Rust shared immutable path allocation identity is not observed by this source, so the clone adaptation owns independent snapshots.'),
    549: ('SelectedMatch', ['new_selected_match', 'SelectedMatch.equals', 'SelectedMatch.equals_match'],
          'IClone clones the wrapped Match and its owned payload. The separately hand-written Rust PartialEq/Eq implementations are translated by equals/equals_match with worktree-qualified file identity; they are not replaced by structural equality.'),
    918: ('FoundPath', ['new_found_path', 'FoundPath.equals', 'ProjectPath.key'],
          'IClone deep-clones the project path and absolute path, and equals compares both fields in source declaration order. V compiler-generated str supplies diagnostic formatting. The source never invokes the derived FoundPath Ord/PartialOrd or hashes a FoundPath: its maps and sets are keyed by ProjectPath, translated as worktree-qualified ProjectPath.key strings. Those unused derived traits therefore require no callable V comparator/hash implementation; no claim of a V FoundPath hash API is made.'),
    959: ('FileSearchQuery', ['FileSearchQuery.path_query', 'FileSearchQuery.selection_range'],
          'IClone deep-clones owned query and position strings while copying scalar positions and line-range data. V compiler-generated str supplies diagnostic formatting. The direct whole-query loan has a named lifetime; returned query prefixes are independent owned snapshots.'),
    2550: ('PathComponentSlice', ['new_path_component_slice', 'PathComponentSlice.clone', 'PathComponentSlice.equals'],
           'Explicit clone copies the owned path string and component-range array; equals compares both representations, and V compiler-generated str supplies diagnostic formatting. Rust Cow borrowing is adapted to an owned snapshot because the pinned V compiler accepted moving the source while a returned borrowed aggregate remained live. ComponentRange/ByteRange metadata uses Copy; the aggregate path and array remain owned.'),
}

def write(name,value):
    (repo_path(ROOT, Path("docs") / (f'file_finder_{name}.json'))).write_text(json.dumps(value,indent=2,ensure_ascii=False)+'\n')

def record(path):
    raw=path.read_bytes()
    blob=hashlib.sha1(b'blob '+str(len(raw)).encode()+b'\0'+raw).hexdigest()
    assert blob == BLOB, (blob,BLOB)
    inv=inventory(path,True,True,True,True)
    inv['file']=SOURCE
    assert len(inv['functions'])==86 and len(inv['comments'])==83
    assert inv['production_sections']==[{'start_line':1,'end_line':2666}]
    write('source_inventory',inv)
    found=declarations('filefinder')
    def targets(symbols):
        missing=[s for s in symbols if s not in found]
        assert not missing, missing
        return {'v_symbols':symbols,'v_files':sorted({found[s] for s in symbols})}
    def owner(line):
        return next((f for f in inv['functions'] if f['source_line']<=line<=f['end_line']),None)
    functions=[]
    for f in inv['functions']:
        entry={k:f[k] for k in ('source_line','end_line','rust_owner','rust_name')}
        entry.update(status='translated',**targets(MAP[f['source_line']]))
        functions.append(entry)
    masked,_=mask_rust(raw.decode())
    line_at=lambda pos:masked.count('\n',0,pos)+1
    macros=[]
    for match in re.finditer(r'(?<!\w)((?:\w+::)*\w+)!\s*(?:\w+\s*)?[(\[{]',masked):
        line=line_at(match.start());f=owner(line)
        symbols=MAP[f['source_line']] if f else ['init','register']
        macros.append({'source_line':line,'rust_name':match[1]+'!','status':'translated',**targets(symbols)})
    closures=[]
    for line,start,end in closure_sites(masked):
        f=owner(line);symbols=MAP[f['source_line']] if f else ['register']
        closures.append({'source_line':line,'source_parameters':raw.decode()[start:end],'status':'translated','ownership':OWNERSHIP,**targets(symbols)})
    asyncs=[]
    for match in re.finditer(r'\basync\s+(?:move\s+)?\{',masked):
        line=line_at(match.start());f=owner(line)
        asyncs.append({'source_line':line,'status':'translated','ownership':OWNERSHIP,**targets(MAP[f['source_line']])})
    async_closures=[]
    for match in re.finditer(r'\basync\s+(?:move\s+)?\|',masked):
        line=line_at(match.start())
        matches=[closure for closure in closures if closure['source_line']==line]
        assert len(matches)==1,(line,matches)
        async_closures.append(dict(matches[0]))
    assert [entry['source_line'] for entry in async_closures]==[140,334,1175,1354,1820,1999,2016,2082,2266]
    assert not re.search(r'\basync\s+fn\b',masked)
    derives=[]
    for match in re.finditer(r'#\[derive\(([^]]*)\)\]',masked):
        line=line_at(match.start());rust_owner,symbols,adaptation=DERIVES[line]
        derives.append({'source_line':line,'rust_owner':rust_owner,'rust_derives':[name.strip() for name in match[1].split(',')],'status':'translated','adaptation':adaptation,**targets(symbols)})
    assert [entry['source_line'] for entry in derives]==list(DERIVES)
    write('translation_map',{'source':SOURCE,'commit':COMMIT,'module':'filefinder','functions':functions,'macros':macros,'closures':closures,'async_blocks':asyncs,'async_closures':async_closures,'async_functions':[],'derives':derives,'ownership_adaptations':{'mode':'unmodified V -ownership','contracts':OWNERSHIP,'external_services':'NativeApi isolates Project/Workspace/GPUI/fuzzy_nucleo/ChannelStore/filesystem/Unicode services. MissingNativeApi reports missing runtime operations; source control flow lives in this module. RenderedMatch and FinderRender own exact render decisions for a GPUI renderer.'}})
    for target in (ROOT/'modules/search/filefinder').glob('*.v'):
        if target.name=='source_comments.v':continue
        value=re.sub(r'^// BEGIN file_finder adapted L\d+\n.*?^// END file_finder adapted\n','',target.read_text(),flags=re.M|re.S)
        target.write_text(value)
    ledger=['// SPDX-License-Identifier: GPL-3.0-or-later','// Copyright Zed Industries, Inc. Original production comment ledger.','module filefinder','']
    comments=[]
    for i,c in enumerate(inv['comments'],1):
        line=c['line'];marker=f'file_finder.rs:L{line}:C{i:03d}'
        ledger+=['// '+marker]+['// '+part for part in c['text'].splitlines()]+['']
        f=owner(line)
        if line==58:symbol='FileFinder.handle_select_prev'
        elif line in (60,61):symbol='FileFinder.open_without_dismiss'
        elif 427<=line<=433:symbol='project_panel_cmp'
        elif line==548:symbol='new_selected_match'
        else:
            assert f, (line,c)
            symbol=MAP[f['source_line']][0]
        adapted=re.sub(r'^\s*//[/!]?\s?','',c['text'])
        adapted=adapted.replace('HashMap','V map').replace('Vec<Match>','[]Match').replace('Ordering::Greater','1').replace('ProjectPanelOrdMatch','PathMatch')
        if line==429:adapted="V order example: [PathMatch{score: 0.5, path: 'c/d'}, PathMatch{score: 0.5, path: '/a/b'}]."
        if line==432:adapted="Preferred V order: [PathMatch{score: 0.5, path: '/a/b'}, PathMatch{score: 0.5, path: 'c/d'}]."
        if not adapted:adapted='Continue the explanation below.'
        symbol=IMPL.get(symbol,symbol)
        filename=found[symbol];target=repo_path(ROOT, filename);value=target.read_text();name=symbol.split('.')[-1]
        rx=r'^(?:pub\s+)?fn\s+(?:\([^\n]*\)\s+)?'+re.escape(name)+r'(?:\[[^\n]*?\])?\('
        matches=list(re.finditer(rx,value,re.M))
        if '.' in symbol:
            typename=symbol.split('.')[0]
            matches=[m for m in matches if re.search(r'\([^)]*\b'+re.escape(typename)+r'(?:\[[^\n]*?\])?\)',m[0])]
        assert matches,(line,symbol,filename)
        block=f'// BEGIN file_finder adapted L{line}\n// {adapted}\n// END file_finder adapted\n'
        position=matches[0].start();target.write_text(value[:position]+block+value[position:])
        comments.append({'source_line':line,'text':c['text'],'marker':marker,'v_file':'filefinder/source_comments.v','translated_v_file':filename,'translated_comment':adapted,'implementation_symbols':[symbol]})
    (ROOT/'modules/search/filefinder/source_comments.v').write_text('\n'.join(ledger).rstrip()+'\n')
    write('comment_preservation',{'source':SOURCE,'comments':comments})
    write('upstream',{'rank':103,'repository':'https://github.com/zed-industries/zed','commit':COMMIT,'path':SOURCE,'url':f'https://github.com/zed-industries/zed/blob/{COMMIT}/{SOURCE}','git_blob':BLOB,'sha256':hashlib.sha256(raw).hexdigest(),'bytes':len(raw),'lines':raw.count(b'\n'),'production_bytes':inv['production_bytes'],'production_sections':inv['production_sections'],'production_functions':86,'interface_declarations':0,'production_comments':83,'production_macros':len(macros),'production_derives':len(derives),'closures':len(closures),'separate_async_blocks':len(asyncs),'async_closures':len(async_closures),'async_functions':0,'excluded_test_helpers':0,'excluded_inline_test_modules':[],'excluded_test_modules':['crates/file_finder/src/file_finder_tests.rs','crates/file_finder/src/multi_select_tests.rs'],'license':'GPL-3.0-or-later','license_source':'crates/file_finder/Cargo.toml','helper_dependencies':['existing utilpaths module: std::path components','settings_content/src/settings_content.rs: ModalWidthContent::to_pixels conversion, same pinned revision']})
    assert check('filefinder','file_finder_translation_map.json','file_finder_source_inventory.json',86)
    print(f'Recorded rank 103: 86 functions, 83 comments, {len(macros)} macros, {len(closures)} closures, {len(derives)} derives, {len(asyncs)} async blocks, {len(async_closures)} async closures, 0 async functions.')

if __name__=='__main__':
    if len(sys.argv)!=2:raise SystemExit('usage: record_file_finder_translation.py /path/to/file_finder.rs')
    record(Path(sys.argv[1]))
