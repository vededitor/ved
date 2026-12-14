#!/usr/bin/env python3
"""Reproduce rank-39 source identity, complete site maps and comment preservation."""
from repository_layout import repo_path
from pathlib import Path
import hashlib,json,re,sys
from source_inventory import inventory,mask_rust
from check_translation import declarations,check,check_ranked_comments_and_macros
from audit_ranks_94_96_98 import closure_sites
ROOT=Path(__file__).resolve().parents[1]
SOURCE='crates/agent_ui/src/message_editor.rs'
COMMIT='1ee5d079e0c70319134f3579db345be210b808bb'
SHA='7c79ba68fce9ec616d2ff0c07872a97365410cef32aa698f1994ab9fcca1835a'
BLOB='722767b647822849920faf4e77688c943af06785'
GROUPS=[
(209,211,'capabilities.v','pub fn (d &MessageEditorCompletionDelegate) slash_autocomplete_invoked','MessageEditorCompletionDelegate.slash_autocomplete_invoked','A completion callback can run synchronously inside a MessageEditor update, including a paste. Upgrade and retain the entity, then defer its event so updating it is not reentrant.'),
(253,255,'capabilities.v','pub fn (d &MessageEditorCompletionDelegate) slash_autocomplete_invoked','MessageEditorCompletionDelegate.slash_autocomplete_invoked','SlashAutocompleteOpened tells ThreadView to trigger NativeAgent.ensure_skills_scan_started for the global skills scan.'),
(257,260,'capabilities.v','pub fn (d &MessageEditorCompletionDelegate) run_local_command','MessageEditorCompletionDelegate.run_local_command','Confirming a local slash command emits LocalCommandInvoked with its owned command. ThreadView handles scrolling, exporting, feedback and the corresponding action in handle_message_editor_event.'),
(270,272,'capabilities.v','pub fn slash_commands','slash_commands','Only ACP Command variants are exposed as /name. Unknown or other command types are excluded from this slash catalog; AcpThread retains the complete list.'),
(366,367,'tasks.v','if reply.images.len>0 {','BackgroundTask.poll_clipboard_context','Clipboard bitmaps and external image files commonly refer to one screenshot. Suppress image-file insertion when any clipboard bitmap exists, and never reinterpret a recognized image file as an ordinary project file.'),
(814,839,'content.v','pub fn validate_parsed_command','validate_parsed_command','Accept a registered command or skill name directly, including server-prefixed MCP names. Otherwise split the last colon into scope and bare skill name. Skill names have no colons, but worktree scope labels may have them. Empty scope denotes a global skill, so /:name is valid when that global skill is registered. Both bare name and scope must match one available skill; this accepts disambiguated popup entries while rejecting unsupported commands.'),
(872,877,'content.v','pub fn format_available_commands','format_available_commands','List trusted skills as /scope:name, including /:name for globals, before ordinary /command names. These are the exact popup forms and distinguish global and project-local skills sharing the same name.'),
(968,969,'messages.v','pub fn (e &MessageEditor) draft_content_blocks_snapshot','MessageEditor.draft_content_blocks_snapshot','Take the editor draft snapshot immediately without awaiting pending mention resolution; known unresolved mention URIs become resource links.'),
(1145,1149,'paste.v','mut should_insert:=false','MessageEditor.paste_item','A pasted selection becomes a crease only when there is exactly one selection, an associated file path, more than one source line, and a matching file in the current project.'),
(1271,1272,'paste.v','mut clipboard_text:=','MessageEditor.paste_item','Handle text containing Markdown mention links before clipboard context entries, so Markdown text remains text even when bitmap or file entries coexist.'),
(1306,1306,'paste.v','inserted:=after.text','MessageEditor.paste_item','Parse the actual inserted buffer text using resolved biased selection anchors; autoindent can make it differ from the original clipboard bytes.'),
(1340,1341,'paste.v','confirmation:=e.host.call','MessageEditor.paste_item','Dispatch confirmation by MentionUri through the external MentionSet resolver, which loads file contents, fetches URLs and resolves the appropriate context.'),
(1364,1364,'paste.v','e.host.effect(NativeRequest{op:.insert_mention,handles:resources','MessageEditor.paste_item','Keep the crease readiness sender alive through mention insertion, then drop it to signal that the crease is ready.'),
(1756,1757,'messages.v','pub fn (mut e MessageEditor) set_message','MessageEditor.set_message','Programmatic message replacement uses set_text even for read-only transcript content. An ordinary editor clear action intentionally cannot edit those buffers.'),
(2168,2169,'content.v','pub fn build_chunks_from_creases','build_chunks_from_creases','Traverse creases in display order and interleave plain text from the buffer with resolved mention blocks, retaining the same whitespace and cursor advancement rules.'),
(2282,2283,'content.v','pub fn parse_mention_links','parse_mention_links','Parse Markdown mention links in the form [@name](uri). Each result owns its URI and reports the original UTF-8 byte range of the entire link.'),
(2291,2292,'content.v','name_relative:=find_matching_bracket','parse_mention_links','Begin at the opening square bracket and balance nested brackets to find the name terminator. On a malformed name resume after the initial [@.'),
(2299,2299,'content.v','if name_end+1>=','parse_mention_links','Require an opening parenthesis immediately after the matching name bracket; otherwise resume after that bracket.'),
(2305,2305,'content.v','uri_relative:=find_matching_bracket','parse_mention_links','Balance parentheses in the URI, including nested parentheses, and resume at the URI start when no terminator exists.'),
(2316,2316,'content.v','if uri:=host.parse_uri','parse_mention_links','Ask the external MentionUri parser to validate the URI for the project path style; invalid URIs are skipped and scanning resumes after the complete link.'),
(2327,2329,'content.v','pub fn find_matching_bracket','find_matching_bracket','Starting at an opening bracket, count nested delimiters and return the matching closing bracket position relative to the input. The returned index is a UTF-8 byte offset.'),
]
EXTRA={
'MessageEditor.new':['custom_context_menu','MessageEditor.focus_event','MessageEditor.handle_editor_event','BackgroundTask.poll_markdown'],
'MessageEditor.validate_slash_commands':['validate_slash_commands','validate_parsed_command','unsupported_command_error'],
'MessageEditor.format_available_commands':['format_available_commands'],
'MessageEditor.contents':['MessageEditor.contents','ContentTask.poll'],
'MessageEditor.draft_contents':['MessageEditor.draft_contents','ContentTask.poll'],
'MessageEditor.build_content_blocks':['MessageEditor.build_content_blocks','ContentTask.poll'],
'MessageEditor.insert_context_prefix':['MessageEditor.insert_context_prefix','BackgroundTask.poll'],
'MessageEditor.paste_item':['MessageEditor.paste_item','BackgroundTask.poll_selection_mention'],
'MessageEditor.paste_raw':['MessageEditor.paste_raw','BackgroundTask.poll'],
'MessageEditor.handle_pasted_context':['MessageEditor.handle_pasted_context','BackgroundTask.poll_clipboard_context','BackgroundTask.poll_insert_context'],
'MessageEditor.insert_dragged_files':['MessageEditor.insert_dragged_files','BackgroundTask.poll'],
'MessageEditor.insert_branch_diff_crease':['MessageEditor.insert_branch_diff_crease','BackgroundTask.poll_branch_diff'],
'MessageEditor.add_images_from_picker':['MessageEditor.add_images_from_picker','BackgroundTask.poll_image_picker'],
'MessageEditor.serialize_selection_with_mentions':['MessageEditor.serialize_selection_with_mentions','serialize_snapshot_selection'],
'resolve_pasted_context_items':['resolve_pasted_context_items','BackgroundTask.poll_clipboard_context'],
'insert_resolved_pasted_context_items':['insert_resolved_pasted_context_items','BackgroundTask.poll_insert_context','BackgroundTask.poll'],
}
def write(suffix,data): (repo_path(ROOT, Path("docs") / (f'message_editor_{suffix}.json'))).write_text(json.dumps(data,indent=2,ensure_ascii=False)+'\n')
def blob(raw):return hashlib.sha1(b'blob '+str(len(raw)).encode()+b'\0'+raw).hexdigest()
def record(source_root):
    path=source_root/SOURCE;raw=path.read_bytes()
    assert hashlib.sha256(raw).hexdigest()==SHA and blob(raw)==BLOB
    inv=inventory(path,True,True,True,True);inv['file']=SOURCE
    assert len(inv['functions'])==87 and sum(not f['test_only'] for f in inv['functions'])==85 and len(inv['comments'])==74
    assert inv['production_sections']==[{'start_line':1,'end_line':2344}]
    write('source_inventory',inv)
    declared=declarations('messageeditor')
    def symbols(f):
        owner=f['rust_owner']
        if owner=='free': name=f['rust_name']
        else: name=owner.split(' for ')[-1].removeprefix('impl ')+'.'+f['rust_name']
        names=EXTRA.get(name,[name])
        if name=='MessageEditor.new':names=[name]+names
        assert all(n in declared for n in names),(name,names)
        return names
    def targets(names):return {'v_symbols':names,'v_files':sorted({declared[n] for n in names})}
    def enclosing(line):
        current=[f for f in inv['functions'] if f['source_line']<=line<=f['end_line']]
        return min(current,key=lambda f:f['end_line']-f['source_line']) if current else next((f for f in inv['functions'] if f['source_line']>=line),inv['functions'][-1])
    def site(line):
        f=enclosing(line)
        if f['test_only']:return {'source_line':line,'status':'excluded_test','v_symbols':[],'v_files':[]}
        return {'source_line':line,'status':'translated',**targets(symbols(f))}
    functions=[]
    for f in inv['functions']:
        item={k:f[k] for k in ['rust_owner','rust_name','source_line','end_line']}
        item.update({'status':'excluded_test','v_symbols':[],'v_files':[]} if f['test_only'] else {'status':'translated',**targets(symbols(f))})
        functions.append(item)
    production=''.join(raw.decode().splitlines(keepends=True)[:2344]);masked,_=mask_rust(production)
    ownership='Synchronous callbacks borrow inputs; retained strings, arrays and snapshots own their storage. Entity and shared-capability clones preserve Arc allocation identity, weak entities upgrade only while alive, and poll continuations own all native future/worktree leases until completion or cancellation. No borrowed local escapes into the native executor.'
    macros=[{**site(masked[:m.start()].count('\n')+1),'rust_name':m[1]+'!'} for m in re.finditer(r'(?<!\w)((?:\w+::)*\w+)!\s*(?:\w+\s*)?[(\[{]',masked)]
    closures=[{**site(line),'source_parameters':production[a:b],'ownership':ownership} for line,a,b in closure_sites(masked)]
    asyncs=[{**site(masked[:m.start()].count('\n')+1),'ownership':ownership} for m in re.finditer(r'\basync\s+(?:move\s+)?\{',masked)]
    derives=[{'source_line':masked[:m.start()].count('\n')+1,'status':'translated','v_files':['messageeditor/types.v'],'adaptation':'V defaults preserve default fields; IClone on payload records makes independent owning copies while NativeHandle and shared state clone their Arc, preserving Rust Entity/Arc identity. Scalar enums and ranges remain Copy.'} for m in re.finditer(r'#\[derive\([^]]*\)\]',masked)]
    write('translation_map',{'source':SOURCE,'commit':COMMIT,'module':'messageeditor','functions':functions,'macros':macros,'closures':closures,'async_blocks':asyncs,'derives':derives,'ownership_adaptations':{'mode':'V -ownership, no checker bypasses or unsafe code','shared':'SharedSessionCapabilities and SharedLocalCommands use Arc with locked shared storage; Drop clears owning collections. Native entities use reference-counted leases and weak upgrades. Each native resource owns a Runtime Arc, preserving native runtime lifetime after Host drops.','values':'Arrays/strings and task aggregates transfer ownership; read-only inputs and receivers borrow. Public capability catalog getters return independent owned snapshots because the pinned compiler does not retain a returned array-field loan across moving its source.','async':'Unique BackgroundTask and ContentTask state machines own captured leases, cloned settings and text. The supplied foreground executor owns detached tasks and calls poll until complete.','native':'NativeRequest tags are primitive calls into editor, mention_set, completion_provider, GPUI, project, workspace, image and protocol dependencies. Missing operational calls return an explicit error; selected-file sequencing stays in V.'}})
    adaptations={}
    for filename in {g[2] for g in GROUPS}:
        dest=ROOT/'modules/agent/messageeditor'/filename
        text=re.sub(r'^[ \t]*// message_editor\.rs adapted L\d+-L\d+\n.*?^[ \t]*// end message_editor\.rs adapted\n','',dest.read_text(),flags=re.M|re.S)
        for start,end,_,anchor,symbol,explanation in [g for g in GROUPS if g[2]==filename]:
            norm=lambda s:re.sub(r'\s+','',s)
            lines=text.splitlines(keepends=True)
            compact=[];positions=[]
            for offset,char in enumerate(text):
                if not char.isspace():compact.append(char);positions.append(offset)
            match=''.join(compact).find(norm(anchor))
            assert match>=0,(filename,anchor)
            index=text[:positions[match]].count('\n')
            indent=re.match(r'[ \t]*',lines[index])[0]
            marker=f'message_editor.rs adapted L{start}-L{end}'
            block=''.join(indent+'// '+line+'\n' for line in [marker,explanation,'end message_editor.rs adapted'])
            lines.insert(index,block);text=''.join(lines)
            for line in range(start,end+1):adaptations[line]={'implementation_symbols':[symbol],'translated_v_file':str(dest.relative_to(ROOT)),'translated_marker':marker,'translated_comment':explanation}
        dest.write_text(text)
    ledger=['// SPDX-License-Identifier: GPL-3.0-or-later','// Copyright Zed Industries, Inc. Original production comments retained verbatim.','module messageeditor','']
    comments=[]
    for i,c in enumerate(inv['comments'],1):
        marker=f"message_editor.rs:L{c['line']}:C{i:03d}"
        ledger+=['// '+marker]+['// '+line for line in c['text'].splitlines()]+['']
        comments.append({'source_line':c['line'],'text':c['text'],'marker':marker,'v_file':'messageeditor/source_comments.v','v_files':['messageeditor/source_comments.v'],**adaptations[c['line']]})
    (ROOT/'modules/agent/messageeditor/source_comments.v').write_text('\n'.join(ledger))
    write('comment_preservation',{'source':SOURCE,'comments':comments})
    cargo=(source_root/'crates/agent_ui/Cargo.toml').read_bytes();assert b'license = "GPL-3.0-or-later"' in cargo
    write('upstream',{'rank':39,'repository':'https://github.com/zed-industries/zed','commit':COMMIT,'path':SOURCE,'url':f'https://github.com/zed-industries/zed/blob/{COMMIT}/{SOURCE}','git_blob':BLOB,'sha256':SHA,'bytes':len(raw),'lines':raw.count(b'\n'),'production_sections':inv['production_sections'],'production_functions':85,'interface_declarations':0,'production_comments':74,'production_macros':len(macros),'closures':len(closures),'derives':len(derives),'separate_async_blocks':len(asyncs),'excluded_inline_test_modules':inv['excluded_inline_test_modules'],'license':'GPL-3.0-or-later','license_source':'crates/agent_ui/Cargo.toml','cargo_git_blob':blob(cargo),'cargo_sha256':hashlib.sha256(cargo).hexdigest()})
    assert check('messageeditor','message_editor_translation_map.json','message_editor_source_inventory.json',85)
    assert check_ranked_comments_and_macros('messageeditor','message_editor','message_editor.rs',74,2344)
    print(f'{len(macros)} macros, {len(closures)} closures, {len(asyncs)} async blocks, {len(derives)} derives')
if __name__=='__main__':
    if len(sys.argv)!=2:raise SystemExit('Usage: record_message_editor_translation.py /path/to/pinned/zed')
    record(Path(sys.argv[1]))
