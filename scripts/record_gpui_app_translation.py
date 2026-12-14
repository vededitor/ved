#!/usr/bin/env python3
"""Record exact pinned rank-57 production code, comments and V lowering sites."""
from repository_layout import repo_path
from pathlib import Path
import hashlib
import json
import re
import sys
from source_inventory import inventory, mask_rust
from check_translation import declarations

ROOT = Path(__file__).resolve().parents[1]
SOURCE = 'crates/gpui/src/app.rs'
COMMIT = '1ee5d079e0c70319134f3579db345be210b808bb'
SHA256 = '93b8e684ba0bd64dfeaa090667d72805d1aa3b29f9f6c03ad3fff842b4aa5af5'

def symbols_for(item):
    name, owner = item['rust_name'], item['rust_owner']
    if owner == 'impl std::fmt::Display for AppBorrowError': return ['AppBorrowError.str']
    if owner == 'impl std::fmt::Debug for AppBorrowError': return ['AppBorrowError.debug']
    if owner.startswith('impl Drop for AppRefMut'): return ['AppRefMut.drop']
    if owner.startswith('impl Drop for AppRef'): return ['AppRef.drop']
    if owner == 'impl Application':
        if name in ('run','run_embedded'): return ['run_embedded_owned', 'launch_request', name]
        if name in ('on_open_urls','on_reopen'): return ['Application.' + name + '_owned', 'Application.' + name]
        if name.startswith('with_') or name == 'new_inaccessible': return [name]
        return ['Application.' + name]
    if owner == 'impl ApplicationHandle': return ['ApplicationHandle.' + name]
    if owner == 'impl SystemWindowTab': return ['new_tab']
    if owner == 'impl SystemWindowTabController':
        return [{'new': 'new_tab_controller', 'init': 'init_tab_controller'}.get(name, 'SystemWindowTabController.' + name)]
    if owner == 'impl GpuiMode': return ['GpuiMode.' + name]
    if owner == 'impl DisplayState': return ['DisplayState.' + name]
    if owner == 'impl MissingGlyphCallbackSlot':
        if name == 'invoke': return ['App.invoke_missing_glyphs', 'invoke_glyph_callback']
        if name == 'replace': return ['MissingGlyphCallbackSlot.replace_owned', 'MissingGlyphCallbackSlot.replace']
        return ['MissingGlyphCallbackSlot.' + name]
    if owner == 'impl AppCell': return ['AppCell.' + name]
    if owner == 'impl App':
        if name == 'new_app': return ['new_app', 'App.handle_platform_event']
        getter_copies = {'keyboard_layout':'copy_keyboard_layout','keyboard_mapper':'copy_keyboard_mapper','background_executor':'clone_background_executor','foreground_executor':'clone_foreground_executor','asset_source':'clone_asset_source','text_system':'clone_text_system','key_bindings':'copy_key_bindings','deprecated_actions_to_preferred_actions':'copy_deprecated_actions_to_preferred_actions','action_deprecation_messages':'copy_action_deprecation_messages','action_documentation':'copy_action_documentation'}
        if name in getter_copies: return ['App.' + name, 'App.' + getter_copies[name]]
        if name == 'trail': return ['App.trail_window']
        if name == 'spawn': return ['App.spawn_owned', 'App.prepare_spawn', 'run_scheduled_request']
        if name == 'defer': return ['App.defer_owned', 'invoke_app_callback_once']
        owned = {'observe','subscribe','observe_global','observe_new','observe_release','observe_release_in','on_keyboard_layout_change','on_text_scale_factor_change','on_thermal_state_change','on_system_sleep','on_system_wake','on_app_lifecycle','on_memory_warning','observe_displays','on_app_restart','on_window_closed','observe_keystrokes','intercept_keystrokes','on_app_quit','on_action','on_missing_glyphs','on_system_notification_response','spawn_with_priority','background_spawn','set_prompt_builder','set_inspector_renderer','register_inspector_element'}
        if name in owned: return ['App.' + name + '_owned', 'App.' + name]
        return ['App.' + name]
    if owner == 'impl AppContext for App':
        if name == 'background_spawn': return ['App.background_spawn_owned', 'run_scheduled_request']
        return ['App.' + ('new_entity' if name == 'new' else name)]
    if owner == 'impl std::fmt::Debug for Effect': return ['Effect.str']
    if 'GlobalLease' in owner:
        return ['new_global_lease' if name == 'new' else 'GlobalLease.' + name]
    if 'GpuiBorrow' in owner:
        return ['App.as_mut', 'GpuiBorrow.drop'] if name in ('new','drop') else ['GpuiBorrow.' + name]
    if owner == 'impl HttpClient for NullHttpClient': return ['NullHttpClient.' + name]
    if owner == 'free': return [name]
    raise AssertionError((owner, name))

def write(name, value):
    (repo_path(ROOT, Path("docs") / (name))).write_text(json.dumps(value, indent=2, ensure_ascii=False) + '\n')

def record(path):
    raw = path.read_bytes()
    assert hashlib.sha256(raw).hexdigest() == SHA256, 'expected exact pinned app.rs'
    inv = inventory(path, True, True, True, True)
    inv['file'] = SOURCE
    assert len(inv['functions']) == 269
    assert sum(not f['test_only'] for f in inv['functions']) == 266
    assert len(inv['comments']) == 585
    found = declarations('gpuiapp')
    entries = []
    missing = []
    for item in inv['functions']:
        entry = {key: item[key] for key in ('source_line','end_line','rust_owner','rust_name')}
        if item['test_only']:
            entry.update(status='excluded_test', v_symbols=[], v_files=[])
        else:
            symbols = symbols_for(item)
            missing += [s for s in symbols if s not in found]
            entry.update(status='translated', v_symbols=symbols, v_files=sorted({found[s] for s in symbols if s in found}))
        entries.append(entry)
    assert not missing, sorted(set(missing))
    lines = ['// SPDX-License-Identifier: Apache-2.0', '// Complete production comment ledger from the pinned Rust source.', '// Rust doc notation is retained as V comments; implementation comments explain V ownership.', 'module gpuiapp', '']
    comments = []
    for index, comment in enumerate(inv['comments'], 1):
        marker = f"app.rs:L{comment['line']}:C{index:04d}"
        lines += ['// ' + marker] + ['// ' + line for line in comment['text'].splitlines()] + ['']
        comments.append({'source_line':comment['line'], 'text':comment['text'], 'marker':marker, 'v_file':'gpuiapp/source_comments.v'})
    (ROOT/'modules/gpui/gpuiapp/source_comments.v').write_text('\n'.join(lines).rstrip() + '\n')
    write('gpui_app_source_inventory.json', inv)
    write('gpui_app_comment_preservation.json', {'source':SOURCE, 'source_commit':COMMIT, 'comments':comments})
    production = ''.join(raw.decode().splitlines(keepends=True)[:3836])
    masked,_ = mask_rust(production)
    def mapped_site(line):
        candidates = [f for f in inv['functions'] if f['source_line'] <= line <= f['end_line'] and not f['test_only']]
        if candidates:
            owner = min(candidates, key=lambda f:f['end_line']-f['source_line'])
            return symbols_for(owner)
        return ['new_app']
    sites = {}
    for kind, pattern in [('macros',r'(?<!\w)((?:\w+::)*\w+)!\s*[(\[{]'), ('derives',r'#\[derive\(([^]]*)\)\]'), ('async_blocks',r'\basync\s+(?:move\s+)?\{')]:
        result = []
        for match in re.finditer(pattern, masked):
            line = masked[:match.start()].count('\n')+1
            if any(f['test_only'] and f['source_line'] <= line <= f['end_line'] for f in inv['functions']): continue
            symbols = mapped_site(line)
            result.append({'source_line':line, 'rust_name':match[1]+'!' if kind=='macros' else match[0], 'status':'translated', 'v_symbols':symbols, 'v_files':sorted({found[s] for s in symbols})})
        sites[kind] = result
    from audit_ranks_57_59_61 import closure_sites
    def test_only(line):
        return any(f['test_only'] and f['source_line'] <= line <= f['end_line'] for f in inv['functions'])
    sites['closures'] = []
    for line, parameters in closure_sites(production, masked, test_only):
        symbols = mapped_site(line)
        sites['closures'].append({'source_line':line,'source_parameters':parameters,'status':'translated','v_symbols':symbols,'v_files':sorted({found[s] for s in symbols})})
    derive_symbols = {
        184:['AppRef.read'],197:['AppRefMut.update'],408:['clone_display_state'],
        472:['new_missing_glyph_slot'],525:['quit_mode_default'],540:['cursor_hide_mode_default'],
        553:['clone_system_window_tab'],574:['new_tab_controller'],995:['clone_window_update_entry'],
        3722:['clone_tooltip'],3737:['input_preference_name'],3746:['keystroke_event_debug'],
    }
    for site in sites['derives']:
        symbols = derive_symbols[site['source_line']]
        site.update(v_symbols=symbols,v_files=sorted({found[s] for s in symbols}))
    write('gpui_app_translation_map.json', {
        'source':SOURCE, 'source_commit':COMMIT, 'module':'gpuiapp',
        'scope':'All 266 production function entries in lines 1–3836; the inline test module and three test-only helpers are excluded.',
        'functions':entries, **sites,
        'ownership_adaptations': {
            'Rc<RefCell<App>>':'Arc-owned shared App with runtime reader/exclusive-writer counts. Guards intentionally retain a strong owner, so the originating AppCell may move or drop safely. Scoped callback results are restricted to closed known-owned types.',
            'Rc/Arc/Weak':'Explicit Arc clones retain the original allocation. Weak handles fail after final-owner drop; native release callbacks run from final-owner destructors.',
            'Box<dyn Any>':'Closed owning Value variants prevent borrowed lifetime erasure. Missing typed sibling values use ResourceValue with a dynamic type id and a real owned native allocation. Global/entity leases move values out and restore them after updates.',
            'Option<owning>':'Zero-or-one owning arrays implement take/pop transitions without copying resources.',
            'FnOnce futures':'Explicit CallbackCapture owners replace V closure environments. Subscriptions cancel captures immediately; invocation takes captures out and restores recurring callbacks only while current. Executor requests own continuations and weak AsyncApp contexts. Launch requests hold a strong AppCell until their one-shot launch callback runs; ApplicationHandle retains the application for the external run loop. Results move out once and terminal completion registries retire.',
            'borrowed projections':'Globals, tab groups, cache entries, mutable entity leases, executor/resource getters, keyboard identifiers, bindings and action maps use lexical inspectors because this compiler does not enforce live loans of returned reference-containing wrapper structs. Generic readers reject unchecked borrowed result types.',
            'static function pointers':'Explicit unsafe static-dispatch constructors assert noncapturing native function pointers; closed capture records own all retained state. This unsafe boundary does not disable move checking on captures.',
            'native platform':'Complete selected gpuiplatform clipboard, notification, path-prompt and window-option values are retained in typed adapters. Missing Window::new and Colors::default return an explicit error/panic until installed.',
        }
    })
    write('gpui_app_upstream.json', {'rank':57,'repository':'https://github.com/zed-industries/zed','commit':COMMIT,'path':SOURCE,'url':f'https://github.com/zed-industries/zed/blob/{COMMIT}/{SOURCE}','blob_sha':hashlib.sha1(b'blob '+str(len(raw)).encode()+b'\0'+raw).hexdigest(),'sha256':SHA256,'bytes':len(raw),'lines':len(raw.splitlines()),'production_sections':inv['production_sections'],'production_lines':inv['production_lines'],'production_bytes':inv['production_bytes'],'production_functions':266,'production_comments':585,'excluded_test_helpers':3,'excluded_inline_test_modules':inv['excluded_inline_test_modules'],'license':'Apache-2.0','license_source':'crates/gpui/Cargo.toml'})
    print('gpuiapp: recorded 266 production functions and 585 comments')

if __name__ == '__main__': record(Path(sys.argv[1]))
