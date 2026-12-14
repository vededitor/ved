#!/usr/bin/env python3
"""Record rank-18 source coverage without creating or running tests."""
from repository_layout import repo_path
from pathlib import Path
import hashlib
import json
import re
import sys
from source_inventory import inventory
from check_translation import declarations

ROOT = Path(__file__).resolve().parents[1]
SOURCE = 'crates/zed/src/zed.rs'
COMMIT = '1ee5d079e0c70319134f3579db345be210b808bb'
SHA256 = 'a2cbdab2c7cc5095e1d10a3622a55535a306dad7a5063bc109d5a49d7a6fbe80'
ROOT_SYMBOLS = {
    168: ['accessibility_tree_dump'],
    2425: ['initialize_new_window', 'attach_editor_snapshot'],
    2449: ['open_new_ssh_project_from_project', 'advance_file_tasks'],
    2483: ['open_project_settings_file'],
    2500: ['open_project_tasks_file'],
    2517: ['open_worktree_setup_tasks_file', 'file_check_worktree_example', 'advance_file_tasks'],
    2566: ['open_project_debug_tasks_file'],
    2583: ['open_local_file', 'file_worktree', 'file_create_or_open', 'file_request_open', 'file_install_editor', 'advance_file_tasks'],
    2667: ['open_bundled_file', 'activate_editor_snapshot', 'file_capture_project', 'advance_file_tasks'],
    2735: ['open_settings_file', 'file_capture_project', 'file_release_lease', 'advance_file_tasks'],
}


def write(name, value):
    (repo_path(ROOT, Path("docs") / (name))).write_text(json.dumps(value, indent=2, ensure_ascii=False) + '\n')


def action_macros(source):
    lines = source.splitlines()
    result = []
    for start, end, namespace, debug in [(121, 151, 'zed', False), (153, 166, 'dev', False), (181, 187, 'dev', True)]:
        entries, docs = [], []
        for raw in lines[start - 1:end]:
            line = raw.strip()
            if line.startswith('///'):
                docs.append(line[3:].strip())
            elif re.fullmatch(r'[A-Z]\w*,?', line):
                entries.append({'name': line.rstrip(','), 'description': '\n'.join(docs)})
                docs = []
        result.append({'source_line': start, 'end_line': end, 'rust_name': 'actions!',
                       'namespace': namespace, 'debug_only': debug, 'action_count': len(entries),
                       'actions': entries, 'v_symbols': ['builtin_action_definitions', 'define_builtin_action_types'],
                       'v_files': ['zedapp/actions_definitions.v', 'zedapp/types.v']})
    assert [entry['action_count'] for entry in result] == [13, 3, 1]
    return result


def record(path):
    data = path.read_bytes()
    assert hashlib.sha256(data).hexdigest() == SHA256, 'Expected pinned rank-18 source'
    source = data.decode()
    inv = inventory(path, include_production_suffix=True)
    inv['file'] = SOURCE
    inv['production_last_line'] = max(s['end_line'] for s in inv['production_sections'])
    assert inv['production_sections'] == [{'start_line': 1, 'end_line': 2884}]
    assert len(inv['functions']) == 59 and len(inv['comments']) == 89
    assert sum(bool(f.get('declaration_only')) for f in inv['functions']) == 1
    assert not any(f.get('test_only') for f in inv['functions'])
    write('zed_app_source_inventory.json', inv)

    comment_source = ['// SPDX-License-Identifier: GPL-3.0-or-later', 'module zedapp', '',
                      '// Complete indexed production comment ledger for crates/zed/src/zed.rs.',
                      '// Ownership, native-boundary and continuation adaptations also accompany V logic.', '']
    ledger = []
    for comment in inv['comments']:
        line = comment['line']
        comment_source.extend([f'// zed.rs:{line}', *['// ' + text for text in comment['text'].splitlines()], ''])
        ledger.append({'source_line': line, 'text': comment['text'], 'v_files': ['zedapp/source_comments.v']})
    (ROOT / 'modules/application/zedapp/source_comments.v').write_text('\n'.join(comment_source))
    write('zed_app_comment_preservation.json', {'source': SOURCE, 'comments': ledger})

    found = declarations('zedapp')
    by_line = {}
    for part in ['workspace', 'actions', 'settings']:
        document = json.loads((repo_path(ROOT, f'docs/zed_app_{part}_map.json')).read_text())
        for item in document['functions']:
            line = item['source_line']
            assert line not in ROOT_SYMBOLS and line not in by_line, f'Duplicate ownership at {line}'
            by_line[line] = item
    mapping = []
    for item in inv['functions']:
        line = item['source_line']
        symbols = ROOT_SYMBOLS[line] if line in ROOT_SYMBOLS else by_line[line]['v_symbols']
        entry = {key: item[key] for key in ['source_line', 'end_line', 'rust_owner', 'rust_name']}
        entry.update(status='interface_declaration' if item.get('declaration_only') else 'translated',
                     v_symbols=symbols, v_files=sorted({found[s] for s in symbols if s in found}))
        mapping.append(entry)
    macros = action_macros(source)
    write('zed_app_translation_map.json', {
        'source': SOURCE, 'commit': COMMIT, 'module': 'zedapp', 'functions': mapping, 'macros': macros,
        'ownership_adaptations': {
            'Entity_Arc_and_WeakEntity': 'Stable owned identities and context snapshots; strong-capture leases and phase-specific weak upgrades preserve lifetimes.',
            'async_await_and_callbacks': 'Explicit Task and Host request/completion records retain source-local continuations; absent replies remain pending.',
            'parallel_joins': 'All independent panel/log/theme requests launch before polling; barriers preserve completion and restoration rules.',
            'native_operation_order': 'Requests and effects share operation_order; replies carry completion_order for source ordering constraints.',
            'captured_values': 'Owned task records explicitly clone retained strings, maps, configuration, IDs and data snapshots.',
            'source_local_callbacks': 'Named V handlers implement registrations, observers, UI actions, font arithmetic and callback branches.',
            'quit_atomic': 'A process-wide atomic gate protects quit confirmation; native prompt and preparation results remain separate.',
            'FFI_declaration': 'The external puts declaration is represented by request_puts_crash and an explicit native ABI adapter.',
        },
    })
    literal_match = re.search(r'const WORKTREE_SETUP_TASK_EXAMPLE: &str = r#"(.*?)"#;', source, re.S)
    literal = literal_match[1]
    literal_line = source[:literal_match.start()].count('\n') + 1
    write('zed_app_upstream.json', {
        'repository': 'https://github.com/zed-industries/zed', 'commit': COMMIT, 'clone_depth': 1,
        'rank': 18, 'file': SOURCE, 'bytes': len(data), 'lines': len(data.splitlines()), 'sha256': SHA256,
        'production_sections': inv['production_sections'], 'production_section_lines': inv['production_lines'],
        'production_section_bytes': inv['production_bytes'], 'production_function_count': 58,
        'external_declaration_count': 1, 'external_declarations': [{'name': 'puts', 'source_line': 210}],
        'source_comment_count': 89, 'action_macro_count': 3, 'action_declaration_count': 17,
        'debug_only_action_count': 1, 'excluded_test_modules': [[2885, 10686]], 'ranking_file': 'top 200.txt',
        'worktree_task_literal': {'source_line': literal_line, 'utf8_bytes': len(literal.encode()),
                                  'sha256': hashlib.sha256(literal.encode()).hexdigest(),
                                  'v_file': 'zedapp/files_example.v'},
        'license': 'GPL-3.0-or-later', 'license_source': 'crates/zed/Cargo.toml',
    })
    missing = [(entry['source_line'], symbol) for entry in mapping + macros
               for symbol in entry['v_symbols'] if symbol not in found]
    if missing:
        print('Missing V symbols:', missing)
        return False
    print('Recorded 58 production bodies, one external declaration, 17 actions, and all 89 comments.')
    return True


if __name__ == '__main__':
    sys.exit(0 if record(Path(sys.argv[1])) else 1)
