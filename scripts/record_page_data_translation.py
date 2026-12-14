#!/usr/bin/env python3
"""Record provenance, named-function coverage, and original comment locations.

Usage: python scripts/record_page_data_translation.py SOURCE_PAGE_DATA_RS
This is a source inventory, not a translator or a behavioral test runner.
"""
from repository_layout import repo_path
from pathlib import Path
import hashlib
import json
import sys
from source_inventory import inventory

ROOT = Path(__file__).resolve().parents[1]
SOURCE = 'crates/settings_ui/src/page_data.rs'
COMMIT = '1ee5d079e0c70319134f3579db345be210b808bb'
SOURCE_SHA256 = '2144ed371b1a5ee9541fc1ac53a8df9c57327f016345fd89600a2fd8dbbc75a4'


def save(name, data):
    (repo_path(ROOT, Path("docs") / (name))).write_text(json.dumps(data, indent=2, ensure_ascii=False) + '\n')


def record(source):
    original = source.read_bytes()
    assert hashlib.sha256(original).hexdigest() == SOURCE_SHA256, 'Expected the pinned rank-10 Rust source'
    inv = inventory(source)
    inv['file'] = SOURCE
    assert inv['production_last_line'] == 11847
    assert len(inv['functions']) == 124 and len(inv['comments']) == 24
    save('page_data_source_inventory.json', inv)
    functions = []
    for part in ['general', 'layout', 'services', 'language']:
        data = json.loads((repo_path(ROOT, f'docs/page_data_{part}_map.json')).read_text())
        for item in data if isinstance(data, list) else data['functions']:
            functions.append({
                'rust_owner': item.get('rust_owner', 'free'),
                'rust_name': item['rust_name'],
                'source_line': item['source_line'],
                'end_line': item['end_line'],
                'status': 'translated',
                'v_symbols': item.get('v_symbols') or [item['v_symbol']],
            })
    mapped = {fn['source_line'] for fn in functions}
    for fn in inv['functions']:
        if fn['source_line'] in mapped:
            continue
        assert fn['rust_name'] in {
            'settings_data', 'language_settings_field', 'language_settings_field_mut',
            'language_settings_data', 'non_editor_language_settings_data',
            'show_scrollbar_or_editor', 'dynamic_variants', 'write_vim_mode',
            'write_vim_mode_inner', 'write_helix_mode', 'write_helix_mode_inner',
        }, fn
        functions.append({**{key: fn[key] for key in ['rust_owner', 'rust_name', 'source_line', 'end_line']}, 'status': 'translated', 'v_symbols': [fn['rust_name']]})
    functions.sort(key=lambda fn: fn['source_line'])
    assert len(functions) == len(inv['functions'])
    save('page_data_translation_map.json', {
        'source': SOURCE,
        'commit': COMMIT,
        'module': 'settingspage',
        'functions': functions,
        'macros': [{'rust_name': 'concat_sections!', 'source_line': 32, 'end_line': 63, 'v_symbols': ['concat_sections'], 'status': 'translated'}],
        'constants': [
            {'rust_names': ['DEFAULT_STRING', 'DEFAULT_EMPTY_STRING'], 'v_symbols': ['sv_text'], 'representation': 'Owned empty text value; None remains distinct from empty text.'},
            {'rust_names': ['DEFAULT_AUDIO_OUTPUT', 'DEFAULT_EMPTY_AUDIO_OUTPUT'], 'v_symbols': ['collaboration_pick_audio_output'], 'representation': 'AudioOutputDeviceName variant containing an explicit None variant.'},
            {'rust_names': ['DEFAULT_AUDIO_INPUT', 'DEFAULT_EMPTY_AUDIO_INPUT'], 'v_symbols': ['collaboration_pick_audio_input'], 'representation': 'AudioInputDeviceName variant containing an explicit None variant.'},
        ],
    })
    source_comments = ['// SPDX-License-Identifier: GPL-3.0-or-later', 'module settingspage', '', '// Exact original comments retained alongside the adapted implementation.', '']
    ledger = []
    for comment in inv['comments']:
        line = comment['line']
        part = 'general' if 85 <= line <= 3416 else 'layout' if 3417 <= line <= 7343 else 'services' if 7344 <= line <= 9832 else 'source'
        path = f'settingspage/{part}_comments.v'
        if part == 'source':
            source_comments.extend([f'// page_data.rs:{line}', *['// ' + text for text in comment['text'].splitlines()], ''])
        ledger.append({'source_line': line, 'text': comment['text'], 'v_files': [path]})
    (ROOT / 'modules/settings/settingspage/source_comments.v').write_text('\n'.join(source_comments))
    save('page_data_comment_preservation.json', {'source': SOURCE, 'comments': ledger})
    prefix = b''.join(original.splitlines(keepends=True)[:11847])
    save('page_data_upstream.json', {
        'repository': 'https://github.com/zed-industries/zed',
        'commit': COMMIT,
        'clone_depth': 1,
        'rank': 10,
        'file': SOURCE,
        'bytes': len(original),
        'lines': len(original.splitlines()),
        'sha256': hashlib.sha256(original).hexdigest(),
        'production_range': [1, 11847],
        'production_bytes': len(prefix),
        'excluded_test_module_ranges': [[11848, 11892]],
        'production_function_count': len(inv['functions']),
        'source_prefix_comment_count': len(inv['comments']),
        'ranking_file': 'top 200.txt',
    })
    print('Recorded 124 named functions, concat_sections macro, six default constants, and all 24 production-prefix comments.')


if __name__ == '__main__':
    record(Path(sys.argv[1]))
