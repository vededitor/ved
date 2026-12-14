#!/usr/bin/env python3
"""Record rank 53's complete pinned production function/comment/macro coverage."""
from repository_layout import repo_path
from pathlib import Path
import hashlib
import json
import re
import sys
from source_inventory import inventory, mask_rust
from check_translation import declarations, check, check_ranked_comments_and_macros

ROOT = Path(__file__).resolve().parents[1]
SOURCE = 'crates/migrator/src/migrator.rs'
COMMIT = '1ee5d079e0c70319134f3579db345be210b808bb'
SHA256 = '39ae79bca2fadc6120ce552447743721d3975e7d529106e1f3aa9f94c1aa3613'
HELPERS = {
    'migrate': ['migrate', 'apply_tree_edits', 'compare_edits', 'contains', 'replace_range'],
    'run_migrations': ['run_migrations', 'unicode_blank', 'json_values_equal', 'json_nodes_equal'],
    'migrate_keymap': ['migrate_keymap', 'keymap_migrations', 'prepare_migrations'],
    'migrate_settings': ['migrate_settings', 'settings_migrations', 'prepare_migrations'],
}

def write(name, data):
    (repo_path(ROOT, Path("docs") / (name))).write_text(json.dumps(data, indent=2, ensure_ascii=False) + '\n')

def record(path):
    raw = path.read_bytes()
    assert hashlib.sha256(raw).hexdigest() == SHA256
    assert len(raw) == 166662 and len(raw.splitlines()) == 5423
    inv = inventory(path, include_production_suffix=True, include_const_fns=True, classify_nested_test_cfg=True)
    inv['file'] = SOURCE
    inv['production_last_line'] = 390
    assert inv['production_sections'] == [{'start_line': 1, 'end_line': 390}]
    assert len(inv['functions']) == 4 and len(inv['comments']) == 19
    write('migrator_source_inventory.json', inv)
    ledger = 'migrator/source_comments.v'
    lines = ['// SPDX-License-Identifier: GPL-3.0-or-later', '// Copyright Zed Industries, Inc. Indexed production comments; adapted ownership explanations accompany executable V logic.', 'module migrator', '']
    comments = []
    for i, comment in enumerate(inv['comments'], 1):
        marker = f"migrator.rs:L{comment['line']}:C{i:03d}"
        lines += ['// ' + marker, *['// ' + line for line in comment['text'].splitlines()], '']
        comments.append({'source_line': comment['line'], 'text': comment['text'], 'marker': marker, 'v_files': [ledger]})
    (repo_path(ROOT, ledger)).write_text('\n'.join(lines))
    write('migrator_comment_preservation.json', {'source': SOURCE, 'source_commit': COMMIT, 'comments': comments})
    found = declarations('migrator')
    entries = []
    for function in inv['functions']:
        symbols = HELPERS[function['rust_name']]
        for symbol in symbols:
            assert symbol in found, symbol
        entry = {key: function[key] for key in ('source_line', 'end_line', 'rust_owner', 'rust_name')}
        entry.update(status='translated', v_symbols=symbols, v_files=sorted({found[symbol] for symbol in symbols}))
        entries.append(entry)
    production = ''.join(raw.decode().splitlines(keepends=True)[:390])
    masked, _ = mask_rust(production)
    macros = []
    for match in re.finditer(r'(?<!\w)((?:\w+::)*\w+)!\s*(?:\w+\s*)?[(\[{]', masked):
        line = masked[:match.start()].count('\n') + 1
        enclosing = next((entry for entry in entries if entry['source_line'] <= line <= entry['end_line']), None)
        extra = {}
        if enclosing:
            symbols = enclosing['v_symbols']
        elif match[1] == 'macro_rules':
            symbols = ['prepare_tree', 'join_pattern_source']
            extra = {'definition': 'define_query'}
        else:
            assert match[1] == 'define_query', (line, match[1])
            invocation = re.match(r'define_query!\(\s*(\w+),\s*migrations::(\w+)::(\w+)\s*\)', production[match.start():])
            assert invocation, line
            symbols = ['query_definitions', 'prepare_tree']
            extra = {'query_name': invocation[1], 'module_name': invocation[2], 'member_name': invocation[3]}
        for symbol in symbols:
            assert symbol in found, symbol
        macros.append({'source_line': line, 'rust_name': match[1] + '!', 'status': 'translated', 'v_symbols': symbols, 'v_files': sorted({found[symbol] for symbol in symbols}), **extra})
    assert len(macros) == 31
    registry = {}
    for name in ('migrate_keymap', 'migrate_settings'):
        function = next(function for function in inv['functions'] if function['rust_name'] == name)
        body = '\n'.join(raw.decode().splitlines()[function['source_line'] - 1:function['end_line']])
        matches = re.finditer(r'MigrationType::(TreeSitter|Json)\(\s*migrations::(\w+)::(\w+)(?:\s*,\s*&([A-Z_0-9]+))?\s*,?\s*\)', body)
        registry[name] = [{'kind': match[1], 'module_name': match[2], 'member_name': match[3], 'query_name': match[4] or ''} for match in matches]
    assert len(registry['migrate_keymap']) == 7 and len(registry['migrate_settings']) == 39
    write('migrator_translation_map.json', {
        'source': SOURCE, 'source_commit': COMMIT, 'module': 'migrator',
        'scope': 'All four production functions, 19 comments and 31 macros through line 390; inline Rust tests excluded.',
        'functions': entries, 'macros': macros, 'migration_registry': registry,
        'ownership_adaptations': {
            'Borrows': 'Input strings, pattern/query data, plans and callbacks use explicit shared borrows. EditBatch is an owning argument transferred into apply_tree_edits; results own independent strings.',
            'LazyLock': 'The 26 static LazyLock values become an explicit Migrator-scoped query cache. Every PreparedPlan retains native query owners and survives cache destruction. Public entry points prepare every referenced query before runner early returns.',
            'Native_resources': 'Parser, syntax tree, query and cursor handles own sync.arc.Arc resources. Cloning retains the same allocation; final release invokes the supplied native destructor once. ParsedTree and MatchBatch are explicit Owned collection wrappers.',
            'JSON': 'The serde JSON value is an owning typed arena with deep clone and semantic equality. Old and new documents remain independent while callback updates borrow the mutable new document.',
            'Macros': 'vec! produces typed owning arrays; log::error! routes an edit borrow to the logging adapter; define_query! concatenates pattern query strings without a separator and populates the query cache.',
            'Missing_modules': 'Dated sibling patterns/callbacks, Tree-sitter native operations, settings_json indentation/comment-aware parsing/edit generation use typed Host callbacks with explicit unavailable defaults.',
        },
    })
    write('migrator_upstream.json', {
        'rank': 53, 'repository': 'https://github.com/zed-industries/zed', 'commit': COMMIT, 'path': SOURCE,
        'url': f'https://github.com/zed-industries/zed/blob/{COMMIT}/{SOURCE}',
        'blob_sha': hashlib.sha1(b'blob ' + str(len(raw)).encode() + b'\0' + raw).hexdigest(),
        'sha256': SHA256, 'bytes': len(raw), 'lines': len(raw.splitlines()),
        'production_sections': inv['production_sections'], 'production_lines': inv['production_lines'], 'production_bytes': inv['production_bytes'],
        'production_functions': 4, 'production_comments': 19, 'production_macros': 31,
        'excluded_inline_test_modules': inv['excluded_inline_test_modules'], 'excluded_test_helpers': 0,
        'license': 'GPL-3.0-or-later', 'license_source': 'crates/migrator/Cargo.toml',
    })
    assert check('migrator', 'migrator_translation_map.json', 'migrator_source_inventory.json', expected_production_count=4)
    assert check_ranked_comments_and_macros('migrator', 'migrator', 'migrator.rs', 19, 390, minimum_macros=31)
    print('migrator: four production functions, 19 comments and 31 macros recorded')

if __name__ == '__main__':
    if len(sys.argv) != 2:
        raise SystemExit('usage: record_migrator_translation.py PATH_TO_PINNED_migrator.rs')
    record(Path(sys.argv[1]))
