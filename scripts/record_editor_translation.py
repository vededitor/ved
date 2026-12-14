#!/usr/bin/env python3
"""Record rank-12 source provenance, function mappings, and original comments.

This inventories source text and declarations; it does not run behavioral tests.
"""
from repository_layout import repo_path
from pathlib import Path
import hashlib
import json
import sys
from source_inventory import inventory
from check_translation import declarations

ROOT = Path(__file__).resolve().parents[1]
SOURCE = 'crates/editor/src/editor.rs'
COMMIT = '1ee5d079e0c70319134f3579db345be210b808bb'
SHA256 = '7cd155fec327867a487ee795c4d6f40b3c97b5d4c9872c80fa79d8200aedd9ce'


def write(name, data):
    (repo_path(ROOT, Path("docs") / (name))).write_text(json.dumps(data, indent=2, ensure_ascii=False) + '\n')


def root_symbols(item):
    owner, name, line = item['rust_owner'], item['rust_name'], item['source_line']
    exact = {
        428: ['StateSnippetState.invalidation_ranges'],
        560: ['EditorStyle.default_style'],
        741: ['BreadcrumbsVisibility.from_settings'],
        745: ['BreadcrumbsVisibility.new_visibility'],
        775: ['BufferSerialization.new_serialization'],
        837: ['ChangeList.new_list'],
        1391: ['SelectionEffects.default_effects'],
        1402: ['SelectionEffects.with_unfold'],
        1411: ['SelectionEffects.with_scroll'],
        1425: ['SelectionEffects.with_completions'],
        1432: ['SelectionEffects.with_nav_history'],
        1439: ['SelectionEffects.with_from_search'],
        1500: ['SelectionHistory.transaction_mut', 'SelectionHistory.update_transaction'],
        1555: ['RowHighlightOptions.default_options'],
        1592: ['SelectNextState.debug_string'],
        12022: ['default_debugger_hover'],
        12240: ['SemanticsProvider.range_for_rename', 'SemanticTask.complete_range_for_rename'],
        12518: ['EditorSnapshot.focused'],
        12745: ['EditorSnapshot.deref_display'],
        12829: ['Editor.focus_handle_value'],
        13030: ['InvalidationStack.default_stack'],
        13038: ['InvalidationStack.values'],
        13044: ['InvalidationStack.replace_values'],
        13050: ['StateSnippetState.invalidation_ranges'],
        13252: ['PromptEditor.new_prompt'],
    }
    if line in exact:
        return exact[line]
    if owner == 'free':
        symbols = [name]
        if name == 'init':
            symbols += ['editor_workspace_created', 'editor_workspace_project_event',
                        'editor_global_new_file', 'editor_workspace_opened', 'erased_editor_factory']
        return symbols
    if 'ErasedEditorImpl' in owner:
        return ['StateErasedEditorHandle.' + name]
    if 'CollaborationHub' in owner:
        return ['CollaborationHub.' + name]
    if 'SemanticsProvider' in owner:
        return ['SemanticsProvider.' + name]
    if 'SelectionExt' in owner:
        return ['Selection.' + name]
    if 'InvalidationStack' in owner:
        return ['InvalidationStack.' + name]
    if 'RangeToAnchorExt' in owner:
        return ['OffsetRange.' + name]
    if 'RowRangeExt' in owner:
        return ['RowRange.' + name]
    if 'RowExt' in owner:
        return [('MultiBufferRow.' if 'MultiBufferRow' in owner else 'DisplayRow.') + name]
    if 'Addon' in owner:
        return ['Addon.' + name]
    if ' for ' in owner:
        return [owner.split(' for ')[-1] + '.' + name]
    if owner.startswith('impl '):
        return [owner[5:] + '.' + name]
    raise ValueError(item)


def record(path):
    data = path.read_bytes()
    assert hashlib.sha256(data).hexdigest() == SHA256, 'Expected the pinned rank-12 source'
    inv = inventory(path)
    inv['file'] = SOURCE
    assert len(inv['functions']) == 523 and len(inv['comments']) == 349
    write('editor_source_inventory.json', inv)
    found = declarations('editorcore')
    mapping = []
    by_line = {}
    for part in ['state', 'editing', 'events']:
        document = json.loads((repo_path(ROOT, f'docs/editor_{part}_map.json')).read_text())
        for item in document['functions']:
            by_line[item['source_line']] = item
    for item in inv['functions']:
        line = item['source_line']
        entry = {key: item[key] for key in ['source_line', 'end_line', 'rust_owner', 'rust_name']}
        if item.get('test_only'):
            entry.update(status='excluded_test', v_symbols=[])
        elif line in by_line:
            source = by_line[line]
            entry.update(status='translated', v_symbols=source.get('v_symbols') or [source['v_symbol']])
        else:
            entry.update(status='interface_declaration' if item.get('declaration_only') else 'translated',
                         v_symbols=root_symbols(item))
        entry['v_files'] = sorted({found[symbol] for symbol in entry['v_symbols'] if symbol in found})
        mapping.append(entry)
    write('editor_translation_map.json', {
        'source': SOURCE, 'commit': COMMIT, 'module': 'editorcore', 'functions': mapping,
        'ownership_adaptations': {
            'Arc_entities': 'Explicit entity IDs and borrowed registry handles; snapshots and retained data are cloned.',
            'async_tasks': 'Typed task state plus explicit completion methods and cancellation/generation guards.',
            'mutable_hash_map_entries': 'Owned copy, mutation, and explicit writeback.',
            'InvalidationStack_DerefMut': 'Owned values/replace_values API for the concrete SnippetState implementation.',
            'source_callbacks': 'Named V handlers; native framework delivery remains a host responsibility.',
        },
    })
    comments = ['// SPDX-License-Identifier: GPL-3.0-or-later', 'module editorcore', '',
                '// Exact source comments for the shared types and helper implementations.', '']
    ledger = []
    for comment in inv['comments']:
        line = comment['line']
        part = 'state' if 1820 <= line <= 5247 else 'editing' if 5248 <= line <= 8881 else 'events' if 8882 <= line <= 11826 else 'source'
        if part == 'source':
            comments.extend([f'// editor.rs:{line}', *['// ' + text for text in comment['text'].splitlines()], ''])
        ledger.append({'source_line': line, 'text': comment['text'], 'v_files': ['editorcore/editor_events_comments.v' if part == 'events' else f'editorcore/{part}_comments.v']})
    (ROOT / 'modules/editor/editorcore/source_comments.v').write_text('\n'.join(comments))
    write('editor_comment_preservation.json', {'source': SOURCE, 'comments': ledger})
    excluded = [{'rust_name': f['rust_owner'] + '::' + f['rust_name'], 'range': [f['source_line'], f['end_line']]} for f in inv['functions'] if f.get('test_only')]
    write('editor_upstream.json', {
        'repository': 'https://github.com/zed-industries/zed', 'commit': COMMIT,
        'clone_depth': 1, 'rank': 12, 'file': SOURCE,
        'bytes': len(data), 'lines': len(data.splitlines()), 'sha256': SHA256,
        'production_range': [1, 13476], 'production_function_count': 491,
        'trait_declaration_count': 26, 'source_comment_count': 349,
        'excluded_test_helpers': excluded,
        'excluded_inline_test_items': ['GutterButtonTooltip.on_render', 'GutterButtonTooltip.render test-only recording branch', 'test modules/imports'],
        'ranking_file': 'top 200.txt',
    })
    missing = [(entry['source_line'], symbol) for entry in mapping for symbol in entry['v_symbols'] if symbol not in found]
    if missing:
        print('Missing V symbols:', missing)
        return False
    print('Recorded 491 production function bodies, 26 trait declarations, six excluded test helpers, and all 349 comments.')
    return True


if __name__ == '__main__':
    sys.exit(0 if record(Path(sys.argv[1])) else 1)
