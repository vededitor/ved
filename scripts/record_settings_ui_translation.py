#!/usr/bin/env python3
"""Record rank-28 provenance and source-to-V coverage; does not execute tests."""
from repository_layout import repo_path
from pathlib import Path
import hashlib
import json
import re
import sys
from source_inventory import inventory, mask_rust
from check_translation import declarations

ROOT = Path(__file__).resolve().parents[1]
SOURCE = 'crates/settings_ui/src/settings_ui.rs'
COMMIT = '1ee5d079e0c70319134f3579db345be210b808bb'
SHA256 = '6c0d48fd713a69d528f620a202e40f04c65fb4615dbe7e58468a8a3f9409b6a2'
FUNCTION = re.compile(r'^(?:pub\s+)?fn\s+(?:\(([^\n]*?)\)\s+)?(?:(\w+)\.)?(\w+)(?:\[[^\n]*?\])?\(', re.M)

def save(name, value):
    (repo_path(ROOT, Path("docs") / (name))).write_text(json.dumps(value, indent=2, ensure_ascii=False) + '\n')

def symbol(match):
    receiver = match[1].split()[-1].lstrip('&') if match[1] else match[2]
    return (receiver + '.' if receiver else '') + match[3]

def record(source):
    raw = source.read_bytes()
    assert hashlib.sha256(raw).hexdigest() == SHA256, 'Expected pinned rank-28 source'
    inv = inventory(source, include_production_suffix=True)
    inv['file'] = SOURCE
    assert len(inv['functions']) == 144 and len(inv['comments']) == 189
    assert sum(f.get('declaration_only', False) for f in inv['functions']) == 7
    assert inv['production_sections'] == [{'start_line': 1, 'end_line': 5448}, {'start_line': 7796, 'end_line': 7796}]
    assert inv['excluded_inline_test_modules'] == [{'start_line': 5449, 'end_line': 7795}, {'start_line': 7797, 'end_line': 8162}]
    assert inv['production_bytes'] == 213177
    save('settings_ui_source_inventory.json', inv)
    comments = ['// SPDX-License-Identifier: GPL-3.0-or-later', 'module settingsui', '',
                '// Exact production comments retained with their original source positions.', '']
    ledger = []
    for item in inv['comments']:
        marker = 'settings_ui.rs:' + str(item['line'])
        comments.extend(['// ' + marker, *['// ' + s for s in item['text'].splitlines()], ''])
        ledger.append({'source_line': item['line'], 'text': item['text'], 'marker': marker,
                       'v_files': ['settingsui/source_comments.v']})
    (ROOT / 'modules/settings/settingsui/source_comments.v').write_text('\n'.join(comments))
    save('settings_ui_comment_preservation.json', {'source': SOURCE, 'comments': ledger})
    found = declarations('settingsui')
    by_line = {}
    for path in sorted((ROOT / 'modules/settings/settingsui').glob('*.v')):
        if path.name == 'source_comments.v': continue
        text = path.read_text()
        markers = list(re.finditer(r'^// Rust: settings_ui.rs:(\d+)[^\n]*', text, re.M))
        for i, marker in enumerate(markers):
            body = text[marker.end():markers[i + 1].start() if i + 1 < len(markers) else len(text)]
            names = [symbol(m) for m in FUNCTION.finditer(body)]
            if names: by_line.setdefault(int(marker[1]), []).extend(names)
    for line, name in [(177,'field_as_any'),(178,'field_type_name'),(179,'field_type_id'),(180,'file_set_in'),(182,'reset_to_default_fn'),(189,'field_json_path'),(191,'is_overridden_by_organization')]:
        by_line[line] = [name]
    functions = []
    for fn in inv['functions']:
        entry = {k: fn[k] for k in ['rust_owner', 'rust_name', 'source_line', 'end_line']}
        names = by_line.get(fn['source_line'], [])
        assert names, ('Unmapped production item', fn)
        assert all(n in found for n in names), ('Missing V symbol', names)
        entry.update(status='translated', v_symbols=names, v_files=sorted({found[n] for n in names}))
        if fn.get('declaration_only'): entry['declaration_only'] = True
        functions.append(entry)
    rust = raw.decode()
    fields = re.findall(r'^    (?:pub\([^)]*\) )?(\w+)\s*:', rust[rust.index('pub struct SettingsWindow {'):rust.index('\nstruct SearchDocument')], re.M)
    constructor = [{'rust_field':f,'v_field':'skill_creator' if f=='skill_creator_page' else f,'v_files':['settingsui/types.v','settingsui/state.v']} for f in fields]
    assert len(constructor) == 40
    actions = ['Minimize','ToggleFocusNav','ExpandNavEntry','CollapseNavEntry','FocusNextFile','FocusPreviousFile','OpenCurrentFile','FocusPreviousRootNavEntry','FocusNextRootNavEntry','FocusFirstNavEntry','FocusLastNavEntry','FocusNextNavEntry','FocusPreviousNavEntry','FocusFile(u32)']
    save('settings_ui_translation_map.json', {'source':SOURCE,'commit':COMMIT,'module':'settingsui',
      'functions':functions,'constructor_fields':constructor,
      'macros':[{'rust_name':'actions! and derive(Action)','source_line':76,'end_line':113,'actions':actions,'v_symbols':['SettingsWindow.dispatch_action','init','register_workspace_actions'],'status':'translated'},
                {'rust_name':'LazyLock<RwLock<Option<SharedString>>> ACTIVE_LANGUAGE','source_line':942,'v_symbols':['active_language','set_active_language','new_sub_page','SubPage.drop'],'status':'translated','representation':'Host.page_context.active_language is shared with settingspage pick/write callbacks on the serial UI executor.'}],
      'adapter_boundaries': {'settingspage':'Existing catalog, field lenses, dynamic callbacks, page actions and language lifecycle imported one way.',
      'native_services':'Typed requests and authoritative snapshots; window, fuzzy, font, JSONC, buffer, filesystem and native page operations require real host completions.',
      'ownership':'V -ownership snapshots plus native retain/release tokens; weak captures revalidated at each source continuation; registry has the single owning SettingsWindow state.',
      'source_callbacks':'UI binding enum and explicit dispatch, search and serial project update state machines, frame and observer callbacks contain source-local decisions.'}})
    # Preserve the exact renderer installation sequence including duplicated entries.
    init_body=rust[rust.index('fn init_renderers('):rust.index('#[derive(Clone, Copy)]\nenum SettingsFileTarget')]
    registrations=re.findall(r'\.add_basic_renderer::<(.*?)>\((\w+)\)',init_body)
    renderer_text=(ROOT/'modules/settings/settingsui/renderers.v').read_text()
    actual=re.findall(r"add_basic_renderer\('([^']+)'",renderer_text)
    assert actual == [ty for ty,_ in registrations], 'Renderer registration order differs'
    save('settings_ui_renderer_inventory.json', {'source':SOURCE,'registrations':[{'rust_type':ty,'rust_renderer':render} for ty,render in registrations], 'unimplemented_renderer':True})
    save('settings_ui_upstream.json', {'repository':'https://github.com/zed-industries/zed','commit':COMMIT,'clone_depth':1,'rank':28,'file':SOURCE,'bytes':len(raw),'lines':len(raw.splitlines()),'sha256':SHA256,'production_sections':inv['production_sections'],'production_lines':inv['production_lines'],'production_bytes':inv['production_bytes'],'production_function_count':137,'trait_declaration_count':7,'source_comment_count':189,'excluded_test_modules':[[5449,7795],[7797,8162]],'constructor_field_count':40,'action_declaration_count':14,'renderer_registration_count':len(registrations)+1,'license':'GPL-3.0-or-later','license_source':'crates/settings_ui/Cargo.toml','v_source_bytes':sum(p.stat().st_size for p in (ROOT/'modules/settings/settingsui').glob('*.v')),'v_files_sha256':{str(p.relative_to(ROOT)):hashlib.sha256(p.read_bytes()).hexdigest() for p in sorted((ROOT/'modules/settings/settingsui').glob('*.v'))}})
    print(f'Recorded 137 production bodies, seven trait declarations, 189 comments, 40 constructor fields, 14 actions and {len(registrations)+1} renderer registrations; both test modules excluded.')

if __name__ == '__main__':
    record(Path(sys.argv[1]))
