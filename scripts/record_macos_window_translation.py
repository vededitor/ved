#!/usr/bin/env python3
"""Reproduce the complete rank-52 inventory, native registrations and comment ledger."""
from repository_layout import repo_path
from pathlib import Path
import hashlib
import json
import re
import sys
from source_inventory import inventory, mask_rust
from check_translation import declarations

ROOT = Path(__file__).resolve().parents[1]
SOURCE = 'crates/gpui_macos/src/window.rs'
COMMIT = '1ee5d079e0c70319134f3579db345be210b808bb'
SHA256 = '3baeb7ff7e597fe9b2300085ee144a8f80298cbcad68074490324ffef875ec79'

def write(name, value):
    (repo_path(ROOT, Path("docs") / (name))).write_text(json.dumps(value, indent=2, ensure_ascii=False) + '\n')

def base_symbols_for(item):
    name, owner = item['rust_name'], item['rust_owner']
    if owner == 'impl MacWindowState':
        names = {'bounds': 'state_bounds', 'content_size': 'state_content_size', 'scale_factor': 'state_scale_factor',
                 'is_maximized': 'state_is_maximized', 'is_fullscreen': 'state_is_fullscreen',
                 'window_bounds': 'state_window_bounds', 'toggle_simple_fullscreen': 'state_toggle_simple_fullscreen',
                 'start_display_link': 'state_start_display_link', 'stop_display_link': 'state_stop_display_link'}
        return [names.get(name, name)]
    if owner == 'free' and name in ('merge_all_windows', 'move_tab_to_new_window'):
        return ['native_' + name]
    if owner == 'impl Drop for MacWindow': return ['drop_mac_window', 'destroy_window', 'run_task_borrowed', 'run_teardown']
    if name == 'open': return ['open_window']
    extras = {
        'build_classes': ['class_registrations', 'dispatch_native_callback', 'dispatch_state_snapshot', 'dispatch_window_callback'],
        'build_window_class': ['class_registrations'],
        'prompt': ['run_task_borrowed', 'complete_prompt', 'drop_prompt_state'],
        'frame_waker': ['wake_frame', 'wake_frame_owners'], 'start_external_drag': ['drag_image_provider', 'extension_for_path'],
        'handle_key_event': ['handle_key_down_event', 'run_input_callback', 'native_input_context_event'],
        'report_visibility': ['run_task_borrowed'], 'report_display_change': ['run_task_borrowed'],
        'synthetic_drag': ['synthetic_drag_tick', 'synthetic_drag_upgraded', 'synthetic_drag_tick_active'],
        'if_window_not_closed': ['run_task_borrowed'],
        'toggle_simple_fullscreen': ['run_task_borrowed', 'state_toggle_simple_fullscreen', 'apply_simple_fullscreen_plan'],
        'titlebar_double_click': ['run_titlebar_double_click'],
        'window_did_change_key_status': ['transaction_frame', 'run_task_borrowed'],
        'display_layer': ['transaction_frame'],
    }
    task_methods = {'resize', 'merge_all_windows', 'move_tab_to_new_window', 'activate', 'request_attention',
                    'show_character_palette', 'zoom', 'toggle_fullscreen', 'update_ime_position'}
    symbols = [name] + extras.get(name, [])
    if owner == 'impl PlatformWindow for MacWindow' and name in task_methods: symbols += ['run_task_borrowed']
    return list(dict.fromkeys(symbols))

OWNING_SNAPSHOT_HELPERS = {'debug_state': ['debug_layer_json', 'debug_frame_source_json'],
 'display_id_for_screen': ['display_id_for_descriptions'],
 'get_scale_factor': ['scale_factor_for_screens'],
 'state_bounds': ['bounds_for_screens'],
 'state_content_size': ['content_size_for_views'],
 'state_is_maximized': ['maximized_for_screens'],
 'titlebar_container': ['titlebar_for_button_containers'],
 'capture_traffic_light_frames': ['capture_traffic_light_buttons', 'capture_traffic_light_containers'],
 'update_native_titlebar_visibility': ['update_native_titlebar_containers'],
 'restore_traffic_light': ['restore_traffic_light_buttons', 'restore_traffic_light_containers'],
 'move_traffic_light': ['move_traffic_light_buttons', 'move_traffic_light_containers'],
 'state_toggle_simple_fullscreen': ['enter_simple_fullscreen_screens'],
 'open_window': ['open_window_content_views', 'open_window_main_windows', 'dialog_sheet_parent'],
 'dispatch_window_callback': ['dispatch_attributed_substrings'],
 'blurred_view_update_layer': ['blurred_view_update_layers'],
 'remove_layer_background': ['remove_layer_background_with_filters', 'remove_sublayer_backgrounds'],
 'add_titlebar_accessory_view_controller': ['hide_titlebar_accessory_views'],
 'native_input_context_event': ['native_input_context_event_with_contexts'],
 'is_ime_input_source_active': ['ime_input_source_active_with_sources'],
 'set_active_window_cursor_style': ['set_active_window_cursor_from_key',
                                    'set_active_window_cursor_from_windows',
                                    'set_active_window_cursor_from_owners'],
 'reset_cursor_rects': ['reset_cursor_rects_with_cursor'],
 'external_paths_from_event': ['external_paths_from_boards'],
 'run_task_borrowed': ['update_ime_contexts'],
 'state_start_display_link': ['state_start_display_link_with_screens'],
 'step': ['step_with_frames'],
 'display_link_frame': ['display_link_frame_with_frames'],
 'draw_after_input': ['draw_after_input_with_frames'],
 'display': ['display_with_screens'],
 'prompt': ['prompt_set_initial_responder_with_windows'],
 'set_background_appearance': ['set_blurred_background_with_views'],
 'tab_bar_visible': ['tab_bar_visible_with_groups']}

def symbols_for(item):
    symbols = base_symbols_for(item)
    for symbol in symbols:
        for helper in OWNING_SNAPSHOT_HELPERS.get(symbol, []):
            if helper not in symbols: symbols.append(helper)
    return symbols

def record(path):
    raw = path.read_bytes()
    assert hashlib.sha256(raw).hexdigest() == SHA256, 'Expected exact pinned rank-52 source'
    text = raw.decode()
    inv = inventory(path, include_production_suffix=True, include_const_fns=True,
                    classify_nested_test_cfg=True, include_qualified_fns=True)
    inv['file'] = SOURCE
    assert len(inv['functions']) == 207
    assert sum(not entry['test_only'] for entry in inv['functions']) == 206
    assert len(inv['comments']) == 289
    assert inv['production_sections'] == [{'start_line': 1, 'end_line': 4337}]
    write('macos_window_source_inventory.json', inv)
    write('macos_window_upstream.json', {
        'repository': 'https://github.com/zed-industries/zed', 'commit': COMMIT, 'path': SOURCE,
        'rank': 52, 'rank_file': 'top 200.txt', 'url': f'https://github.com/zed-industries/zed/blob/{COMMIT}/{SOURCE}',
        'blob_sha': hashlib.sha1(b'blob ' + str(len(raw)).encode() + b'\0' + raw).hexdigest(),
        'sha256': SHA256, 'bytes': len(raw), 'lines': len(raw.splitlines()),
        'production_sections': inv['production_sections'], 'production_lines': inv['production_lines'],
        'production_bytes': inv['production_bytes'], 'production_function_entries': 206,
        'production_functions': 206, 'production_comments': 289, 'production_macro_invocations': 428,
        'excluded_test_helpers': 1, 'excluded_inline_test_modules': inv['excluded_inline_test_modules'],
        'license': 'Apache-2.0',
        'license_evidence': f'https://github.com/zed-industries/zed/blob/{COMMIT}/crates/gpui_macos/Cargo.toml',
        'inventory_options': ['--include-production-suffix', '--include-const-fns', '--classify-nested-test-cfg', '--include-qualified-fns'],
    })
    comments, lines = [], ['// SPDX-License-Identifier: Apache-2.0', '// Exact production comment ledger for the pinned GPUI macOS window source.', 'module macoswindow', '']
    for index, comment in enumerate(inv['comments'], 1):
        marker = f"window.rs:L{comment['line']}:C{index:04d}"
        lines += ['// ' + marker] + ['// ' + line for line in comment['text'].splitlines()] + ['']
        comments.append({'source_line': comment['line'], 'marker': marker, 'text': comment['text'], 'v_file': 'macoswindow/source_comments.v'})
    (ROOT / 'modules/platform/macos/macoswindow/source_comments.v').write_text('\n'.join(lines).rstrip() + '\n')
    write('macos_window_comment_preservation.json', {'source': SOURCE, 'source_commit': COMMIT, 'comments': comments})
    found, entries = declarations('macoswindow'), []
    for item in inv['functions']:
        entry = {k: item[k] for k in ['source_line', 'end_line', 'rust_owner', 'rust_name']}
        symbols = [] if item['test_only'] else symbols_for(item)
        for symbol in symbols: assert symbol in found, (item['source_line'], symbol)
        entry.update(status='excluded_test' if item['test_only'] else 'translated', v_symbols=symbols,
                     v_files=sorted({found[symbol] for symbol in symbols}))
        entries.append(entry)
    production = ''.join(text.splitlines(keepends=True)[:4337])
    masked, _ = mask_rust(production)
    macros = []
    for match in re.finditer(r'(?<!\w)((?:\w+::)*\w+)!\s*(?:\w+\s*)?[(\[{]', masked):
        line = masked[:match.start()].count('\n') + 1
        owner = min((f for f in inv['functions'] if f['source_line'] <= line <= f['end_line']),
                    key=lambda f: f['end_line'] - f['source_line'])
        assert not owner['test_only']
        macros.append({'source_line': line, 'rust_name': match[1] + '!', 'status': 'translated',
                       'v_symbols': symbols_for(owner), 'source_function': owner['rust_name']})
    assert len(macros) == 428
    selector_pattern = re.compile(r'decl\.add_method\(\s*sel!\((.*?)\),\s*(\w+)\s+as\s+extern\s+"C"\s+(fn\([^;]*?)\s*,?\s*\);', re.S)
    selectors = []
    v_registration = (ROOT / 'modules/platform/macos/macoswindow/registration.v').read_text()
    for match in selector_pattern.finditer(production):
        selector = re.sub(r'\s+', '', match[1])
        handler = match[2]
        symbol = 'native_' + handler if handler in ('merge_all_windows', 'move_tab_to_new_window') else handler
        assert symbol in found
        assert f"selector: '{selector}'" in v_registration or re.search(r"selector:\s*'" + re.escape(selector) + "'", v_registration)
        selectors.append({'source_line': production[:match.start()].count('\n') + 1,
                          'selector': selector, 'callback': handler, 'signature': ' '.join(match[3].split()),
                          'v_symbols': [symbol, 'dispatch_native_callback']})
    assert len(selectors) == 72
    classes = []
    source_methods = {(item['selector'], item['callback'], item['signature']): item['source_line'] for item in selectors}
    used_methods = set()
    for match in re.finditer(r'ClassRegistration\{', v_registration):
        start, depth, stop = match.end(), 1, match.end()
        while depth:
            depth += (v_registration[stop] == '{') - (v_registration[stop] == '}')
            stop += 1
        body = v_registration[start:stop-1]
        field = lambda name: re.search(name + r":\s*'([^']*)'", body)[1]
        methods = []
        for method in re.finditer(r"MethodRegistration\{\s*selector:\s*'([^']*)'\s*,?\s*callback:\s*\.(\w+)\s*,?\s*signature:\s*'([^']*)'\s*,?\s*\}", body):
            selector, callback, signature = method.groups()
            key = (selector, callback, signature)
            assert key in source_methods, key
            used_methods.add(key)
            methods.append({'selector': selector, 'callback': callback, 'signature': signature, 'source_line': source_methods[key]})
        protocols = re.search(r'protocols:\s*\[([^\]]*)\]', body)[1]
        classes.append({'name': field('name'), 'superclass': field('superclass'),
                        'protocols': re.findall(r"'([^']*)'", protocols),
                        'state_ivar': re.search(r'state_ivar:\s*(true|false)', body)[1] == 'true',
                        'external_methods': field('external_methods'), 'methods': methods})
    assert len(classes) == 6 and sum(len(c['methods']) for c in classes) == 101
    assert used_methods == set(source_methods)
    write('macos_window_selector_registration.json', {'source': SOURCE, 'source_commit': COMMIT,
        'classes': classes, 'unique_callbacks': 55, 'registrations': 101, 'source_statements': 72})
    write('macos_window_translation_map.json', {
        'source': SOURCE, 'source_commit': COMMIT, 'module': 'macoswindow',
        'scope': 'All 206 production bodies, including unsafe/extern functions, 289 comments and all 428 macros; one test-support helper and the trailing inline tests excluded.',
        'production_function_bodies': 206, 'functions': entries, 'macros': macros,
        'native_selectors': selectors, 'native_selector_source_statements': 72,
        'native_selector_expanded_registrations': 101, 'native_callback_bodies': 55,
        'ownership_adaptations': {
            'Rc<Mutex<MacWindowState>>': 'Arc-owned core containing synchronized shared state; real strong/weak handles and explicit final cleanup of owning shared descendants.',
            'Retained/Arc/Weak': 'Owned native bridge leases with release callbacks, atomic shared cursor/closed state, weak callbacks and frame wakers.',
            'Box<FnMut>/FnOnce': 'Consumed callback owners are removed under the state lock, invoked unlocked and restored; the close callback remains consumed.',
            'Foreground futures': 'Owned Task captures consumed by a host executor; run_task executes every source continuation with its closed/weak/generation checks.',
            'Ownership compiler lowering': 'Ordinary functions with explicit borrowed parameters; zero-or-one owning containers and guarded indexed clones avoid observed imported-method and optional-owner cleanup defects.',
            'Raw Cocoa allocation': 'Native adapters distinguish the source raw allocation/autorelease obligation from each bridge lease; teardown clears state-held native leases before the deferred native close finishes.',
        },
    })
    print('macoswindow: 206 production bodies, 289 comments, 428 macros, 72 source selectors / 101 registrations recorded')

if __name__ == '__main__':
    if len(sys.argv) != 2: raise SystemExit('usage: record_macos_window_translation.py PATH_TO_PINNED_window.rs')
    record(Path(sys.argv[1]))
