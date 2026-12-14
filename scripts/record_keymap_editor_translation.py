#!/usr/bin/env python3
"""Record rank 51's complete pinned production function/comment/macro coverage."""
from repository_layout import repo_path
from pathlib import Path
import hashlib
import json
import re
import sys
from source_inventory import inventory, mask_rust
from check_translation import declarations
ROOT = Path(__file__).resolve().parents[1]
SOURCE = 'crates/keymap_editor/src/keymap_editor.rs'
COMMIT = '1ee5d079e0c70319134f3579db345be210b808bb'
SHA256 = 'f287122a4b6f62049f78a08c9be79ab36cb0abd31f5b8f32c7d895e599feba51'
NEW = {'KeymapEventChannel':'new_event_channel','ConflictOrigin':'new_conflict_origin','ConflictState':'new_conflict_state','KeymapEditor':'new_keymap_editor','HumanizedActionNameCache':'new_name_cache','KeyBinding':'new_key_binding','ActionInformation':'new_action_information','SyntaxHighlightedText':'new_syntax_highlighted_text','KeybindingEditorModal':'new_modal','KeybindingEditorModalFocusState':'new_focus_state','ActionArgumentsEditor':'new_arguments_editor'}
ALIASES = {'get':'name_cache_get','context':'binding_context','action':'binding_action','cmp':'binding_cmp','error':'input_error'}
HELPERS = {
 'open_binding_modal_after_loading':['observe_editor_updated'],
 'on_query_changed':['complete_search_telemetry','filter_buffer_edited','keystroke_input_changed'],
 'update_matches':['complete_matches','execute_match_request','partial_sequence_matches'],
 'on_keymap_changed':['execute_catalog_request','complete_catalog_request','complete_catalog','restore_previous_edit'],
 'render_filter_dropdown':['refresh_filter_dropdown','activate_filter_entry'],
 'create_row_button':['row_button_clicked'],
 'delete_binding':['complete_remove_binding','detach_editor_mutations','execute_mutation_request'],
 'save':['complete_save','detach_modal_mutations','execute_mutation_request'],
 'collect_contexts_from_assets':['valid_node'],
 'normalized_ctx_eq':['compare_predicates'],
 'flatten_and':['flatten_predicate'],
 'flatten_or':['flatten_predicate'],
}
def symbol(f):
    name, owner = f['rust_name'], f['rust_owner']
    if name == 'new': return NEW[owner.removeprefix('impl ')]
    if name == 'invert': return 'search_mode_invert' if 'SearchMode' in owner else 'filter_state_invert'
    if name == 'focus_handle':
        return 'modal_focus_handle' if 'KeybindingEditorModal' in owner else 'arguments_focus_handle' if 'ActionArgumentsEditor' in owner else 'editor_focus_handle'
    if name == 'render':
        return {'impl RenderOnce for KeybindContextString':'render_context', 'impl RenderOnce for SyntaxHighlightedText':'render_syntax_text', 'impl Render for KeymapEditor':'render_editor', 'impl Render for KeybindingEditorModal':'render_modal', 'impl Render for ActionArgumentsEditor':'render_arguments'}[owner]
    if name == 'get_action_mapping' and 'KeybindInformation' in owner: return 'information_mapping'
    if name == 'key_context' and 'KeybindingEditorModal' in owner: return 'modal_key_context'
    if name == 'focus_next' and owner == 'impl KeybindingEditorModal': return 'modal_focus_next'
    if name == 'focus_prev': return 'modal_focus_prev'
    return ALIASES.get(name,name)
def write(name,data):
    (repo_path(ROOT, Path("docs") / (name))).write_text(json.dumps(data,indent=2,ensure_ascii=False)+'\n')
def record(path):
    raw=path.read_bytes()
    assert hashlib.sha256(raw).hexdigest()==SHA256
    assert len(raw)==173913 and len(raw.splitlines())==4539
    inv=inventory(path,include_production_suffix=True,include_const_fns=True,classify_nested_test_cfg=True)
    inv['file']=SOURCE
    inv['production_last_line']=4054
    assert inv['production_sections']==[{'start_line':1,'end_line':4054}]
    assert len(inv['functions'])==146 and len(inv['comments'])==57
    write('keymap_editor_source_inventory.json',inv)
    ledger='keymapeditor/source_comments.v'
    lines=['// SPDX-License-Identifier: GPL-3.0-or-later','// Copyright Zed Industries, Inc. Indexed production comments; adapted ownership explanations accompany executable V logic.','module keymapeditor','']
    comments=[]
    for i,c in enumerate(inv['comments'],1):
        marker=f"keymap_editor.rs:L{c['line']}:C{i:03d}"
        lines += ['// '+marker,*['// '+t for t in c['text'].splitlines()],'']
        comments.append({'source_line':c['line'],'text':c['text'],'marker':marker,'v_files':[ledger]})
    (repo_path(ROOT, ledger)).write_text('\n'.join(lines))
    write('keymap_editor_comment_preservation.json',{'source':SOURCE,'source_commit':COMMIT,'comments':comments})
    found=declarations('keymapeditor')
    entries=[]
    for f in inv['functions']:
        symbols=[symbol(f),*HELPERS.get(f['rust_name'],[])]
        if f['rust_name']=='new' and f['rust_owner']=='impl KeymapEditor': symbols+=['execute_setup_request','complete_setup_request','complete_temp_directory','fail_editor_request']
        if f['rust_name']=='new' and f['rust_owner']=='impl KeybindingEditorModal': symbols+=['execute_context_request','complete_context_request','complete_context_language','execute_context_language']
        if f['rust_name']=='new' and f['rust_owner']=='impl ActionArgumentsEditor': symbols+=['execute_arguments_buffer_request','complete_arguments_load','complete_arguments_buffer','fail_arguments_buffer','execute_arguments_request','arguments_focus_in']
        if f['rust_name']=='render' and f['rust_owner']=='impl Render for KeymapEditor': symbols+=['row_clicked','row_right_clicked','editor_mouse_moved','editor_scrolled','dispatch_action','activate_context_entry']
        for s in symbols: assert s in found,s
        entry={k:f[k] for k in ('source_line','end_line','rust_owner','rust_name')}
        entry.update(status='translated',v_symbols=symbols,v_files=sorted({found[s] for s in symbols}))
        entries.append(entry)
    masked,_=mask_rust(''.join(raw.decode().splitlines(keepends=True)[:4054]))
    macros=[]
    for match in re.finditer(r'(?<!\w)((?:\w+::)*\w+)!\s*(?:\w+\s*)?[(\[{]',masked):
        line=masked[:match.start()].count('\n')+1
        enclosing=next((e for e in entries if e['source_line']<=line<=e['end_line']),None)
        symbols=enclosing['v_symbols'] if enclosing else ['init'] if line==60 else ['save_keybinding_editor','get_keybinding_editor']
        macros.append({'source_line':line,'rust_name':match[1]+'!','status':'translated','v_symbols':symbols,'v_files':sorted({found[s] for s in symbols}),**({'data':['database_domain','database_dependencies','migration_sql','save_keybinding_editor_sql','get_keybinding_editor_sql']} if line>=4015 else {})})
    assert len(macros)==61,len(macros)
    write('keymap_editor_translation_map.json',{'source':SOURCE,'source_commit':COMMIT,'module':'keymapeditor','scope':'All 146 production functions, 57 comments and 61 macros through line 4054; inline tests excluded.','functions':entries,'macros':macros,'ownership_adaptations':{
      'Entity_Arc':'NativeHandle owns sync.arc.Arc; clones retain the same native allocation and the final strong release invokes its native destructor once.',
      'WeakEntity':'WeakHandle owns sync.arc.Weak; completions validate live identity and accept the owner as a per-call exclusive borrow.',
      'Callbacks':'Owned request/render/menu models carry strong or weak handles matching their source captures, with typed adapter operations and explicit completion functions.',
      'Borrows':'Source receivers and native callback inputs use explicit shared & or exclusive mut borrows. Unsupported returned loans become owned clones or populated Owned collection wrappers.',
      'Tasks':'One-second telemetry replacement drops the native task lease. Independent fuzzy completions preserve source out-of-order application; filters and search mode are read at completion.',
      'Persistence':'Concrete migration and parameterized SQL remain V constants; adapters perform real database calls or return explicit missing-adapter errors.',
      'Temporary_files':'Native temp-directory handles run their cleanup callbacks at final release. Editor/modal/buffer owners keep required backing resources live.',
    }})
    write('keymap_editor_upstream.json',{'rank':51,'repository':'https://github.com/zed-industries/zed','commit':COMMIT,'path':SOURCE,'url':f'https://github.com/zed-industries/zed/blob/{COMMIT}/{SOURCE}','blob_sha':hashlib.sha1(b'blob '+str(len(raw)).encode()+b'\0'+raw).hexdigest(),'sha256':SHA256,'bytes':len(raw),'lines':len(raw.splitlines()),'production_sections':inv['production_sections'],'production_lines':inv['production_lines'],'production_bytes':inv['production_bytes'],'production_functions':146,'production_comments':57,'production_macros':61,'excluded_inline_test_modules':inv['excluded_inline_test_modules'],'excluded_test_helpers':0,'license':'GPL-3.0-or-later','license_source':'crates/keymap_editor/Cargo.toml','supplemental_sources':[{'path':'crates/settings/src/keymap_file.rs','commit':COMMIT,'sha256':'3068240bd5b4967185ea23f00fdab563257ca863efa136e853502510bc99f498','blob_sha':'bf504afa610894fd8b4b0dce52882f9235ddc7fc','evidence':'KeybindSource enum at lines 1408–1415 derives Ord in User, Vim, Base, Default, Unknown order; name() immediately follows.'}]})
    print('keymapeditor: 146 production functions, 57 comments, 61 macros recorded')
if __name__=='__main__':
    if len(sys.argv)!=2:raise SystemExit('usage: record_keymap_editor_translation.py PATH_TO_PINNED_keymap_editor.rs')
    record(Path(sys.argv[1]))
