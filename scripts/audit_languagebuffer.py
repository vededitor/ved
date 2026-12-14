#!/usr/bin/env python3
"""Regenerate the rank-38 inventory, symbol map and exact comment ledger.

This validates the pinned source and declaration coverage. Native behavior,
resource lifetimes and public ownership rejection have separate test gates.
"""
from repository_layout import repo_path
import hashlib
import json
from pathlib import Path
import re
import sys

from source_inventory import inventory

ROOT = Path(__file__).resolve().parent.parent
SOURCE = 'crates/language/src/buffer.rs'
COMMIT = '1ee5d079e0c70319134f3579db345be210b808bb'
SHA256 = 'f3d88d5502e370bbfaeeab95a65ceb17b9938600f226f365640fd3dc5e40c854'
EXCEPTIONS = {
    'TreeSitterData.new': 'new_tree_sitter_data',
    'CursorShape.from': 'cursor_shape_from_settings',
    'HighlightedTextBuilder.highlighted_chunks': 'highlighted_chunks',
    'EditPreview.unchanged': 'unchanged_preview',
    'Buffer.set_language_': 'Buffer.set_language_internal',
    'Buffer.edit_for_indent_size_adjustment': 'edit_for_indent_size_adjustment',
    'BufferSnapshot.goto_node_enclosing_range': 'goto_node_enclosing_range',
    'BufferChunks.new': 'new_buffer_chunks',
    'BufferChunks.with_cached_highlights': 'chunks_with_cached_highlights',
    'BufferChunks.init': 'init_buffer_chunks',
}
for constructor in ('local', 'local_normalized', 'remote', 'from_proto', 'build', 'build_snapshot'):
    EXCEPTIONS['Buffer.' + constructor] = constructor
for method in ('initialize_diagnostic_endpoints', 'update_diagnostic_depths', 'current_diagnostic_severity', 'current_code_is_unnecessary'):
    EXCEPTIONS['BufferChunks.' + method] = 'InternalBufferChunks.' + method

ITERATOR_IMPLEMENTATIONS = {
    'BufferChunks.' + method: ['InternalBufferChunks.' + method]
    for method in ('seek', 'offset', 'range', 'next')
}

CONTINUATIONS = {
    'Buffer.preview_edits': ['PreviewWork.run'],
    'Buffer.snapshot_with_edits': ['SnapshotEditWork.run'],
    'Buffer.build_snapshot': ['BuildSnapshotWork.run'],
    'Buffer.diff': ['DiffWork.run'],
    'Buffer.remove_trailing_whitespace': ['WhitespaceWork.run'],
    'Buffer.reparse': ['ParseWork.run', 'Buffer.complete_parse'],
    'Buffer.reload_impl': ['ReloadWork.run', 'Buffer.complete_reload', 'Buffer.complete_reload_diff', 'Buffer.fail_reload'],
    'Buffer.compute_autoindents': ['AutoindentPlan.run'],
    'Buffer.request_autoindent': ['AutoindentWork.run', 'Buffer.complete_autoindent'],
}


def rust_symbol(owner, name):
    if owner == 'free':
        return name
    if owner.startswith(('pub trait File:', 'pub trait LocalFile:')):
        return 'FileHandle.' + name
    if ' for ' in owner:
        owner = owner.rsplit(' for ', 1)[1]
    else:
        owner = re.sub(r'^impl(?:<.*?>)?\s+', '', owner)
    owner = owner.split('<', 1)[0]
    return owner + '.' + name


def main():
    path = Path(sys.argv[1])
    raw = path.read_bytes()
    assert len(raw) == 232250, 'source byte length differs'
    assert raw.count(b'\n') == 6282, 'source line count differs'
    assert hashlib.sha256(raw).hexdigest() == SHA256, 'source hash differs'
    inv = inventory(path, include_production_suffix=True, include_const_fns=True, classify_nested_test_cfg=True)
    inv['file'] = SOURCE
    production = [item for item in inv['functions'] if not item['test_only']]
    excluded = [item for item in inv['functions'] if item['test_only']]
    declarations = [item for item in production if item.get('declaration_only')]
    assert len(production) == 263 and len(excluded) == 17 and len(declarations) == 12
    assert len(inv['comments']) == 535
    assert inv['production_sections'] == [{'start_line': 1, 'end_line': 6237}]

    locations = {}
    rx = re.compile(r'^(?:pub\s+)?fn\s+(?:\(([^\n]*?)\)\s+)?(?:(\w+)\.)?(\w+)(?:\[[^\n]*?\])?\(', re.M)
    for file in sorted((ROOT / 'modules/language/languagebuffer').glob('*.v')):
        if file.name.endswith('_test.v'):
            continue
        text = file.read_text()
        for match in rx.finditer(text):
            owner = match[1].split('[', 1)[0].split()[-1].lstrip('&') if match[1] else match[2]
            symbol = (owner + '.' if owner else '') + match[3]
            assert symbol not in locations, ('duplicate V declaration', symbol)
            locations[symbol] = {'file': str(file.relative_to(ROOT)), 'line': text.count('\n', 0, match.start()) + 1}

    mapped = []
    for item in inv['functions']:
        result = {key: item[key] for key in ('rust_owner', 'rust_name', 'source_line', 'end_line')}
        if item['test_only']:
            result.update(status='excluded_test', v_symbols=[], v_locations=[], notes='Rust inline/test-support helper excluded under the top 200.txt production-source scope.')
        else:
            original_symbol = rust_symbol(item['rust_owner'], item['rust_name'])
            symbols = [EXCEPTIONS.get(original_symbol, original_symbol)] + CONTINUATIONS.get(original_symbol, []) + ITERATOR_IMPLEMENTATIONS.get(original_symbol, [])
            for symbol in symbols:
                assert symbol in locations, (item['source_line'], original_symbol, symbol)
            result.update(status='translated', v_symbols=symbols, v_locations=[locations[symbol] for symbol in symbols])
            if item.get('declaration_only'):
                result['declaration_only'] = True
                result['notes'] = 'The File/LocalFile declaration is implemented by the Arc-owned FileHandle and typed native file callbacks; this entry is not a production function body.'
            elif original_symbol in CONTINUATIONS:
                result['notes'] = 'The Rust future is lowered to an owning work object with explicit run/completion methods. Captured resources remain owned across scheduling and cancellation.'
            elif original_symbol in ITERATOR_IMPLEMENTATIONS:
                result['notes'] = 'The public iterator retains an explicit snapshot borrow; yielded chunks retain the shared text allocation. The private iterator executes the source chunk algorithm.'
        mapped.append(result)

    ledger = []
    lines = [
        '// SPDX-License-Identifier: GPL-3.0-or-later',
        'module languagebuffer', '',
        '// Exact upstream source-prefix comments, indexed independently of V formatting.',
        '// Source-local logic and adapted explanations live in the corresponding V files.',
        '// Comments inside excluded test helpers remain here to preserve the full prefix.', '',
    ]
    for index, comment in enumerate(inv['comments'], 1):
        marker = f"buffer.rs:L{comment['line']}:C{index:03d}"
        lines += ['// ' + marker] + ['// ' + line for line in comment['text'].splitlines()] + ['']
        ledger.append({'source_line': comment['line'], 'text': comment['text'], 'marker': marker, 'v_files': ['languagebuffer/source_comments.v']})

    artifacts = {
        'language_buffer_source_inventory.json': inv,
        'language_buffer_translation_map.json': {
            'source': SOURCE, 'commit': COMMIT, 'module': 'languagebuffer',
            'production_function_bodies': 251, 'trait_declarations': 12,
            'functions': mapped,
            'ownership': 'Owned Buffer, work objects and DTO aggregates; actual Arc/Weak resources and explicit completion/cancellation ownership. TextView and snapshot/buffer cursors carry named-lifetime owner borrows. Yielded diagnostics and groups own payload copies; chunks and selections retain their existing text/array Arcs; syntax results own selected node/layer DTOs and retain native tree resource Arcs.',
        },
        'language_buffer_comment_preservation.json': {'source': SOURCE, 'commit': COMMIT, 'comments': ledger},
        'language_buffer_upstream.json': {
            'rank': 38, 'repository': 'https://github.com/zed-industries/zed', 'commit': COMMIT,
            'path': SOURCE, 'url': f'https://github.com/zed-industries/zed/blob/{COMMIT}/{SOURCE}',
            'sha256': SHA256, 'bytes': len(raw), 'lines': raw.count(b'\n'),
            'production_prefix_lines': 6237, 'production_prefix_bytes': inv['production_bytes'],
            'production_sections': inv['production_sections'], 'production_functions': 251,
            'trait_declarations': 12, 'production_entries': 263, 'source_prefix_comments': 535,
            'excluded_test_helpers': len(excluded), 'excluded_inline_test_modules': inv['excluded_inline_test_modules'],
            'license': 'GPL-3.0-or-later',
        },
    }
    for name, value in artifacts.items():
        (repo_path(ROOT, Path("docs") / (name))).write_text(json.dumps(value, indent=2, ensure_ascii=False) + '\n')
    (ROOT / 'modules/language/languagebuffer/source_comments.v').write_text('\n'.join(lines).rstrip() + '\n')
    print('languagebuffer: exact pinned source; 251 production bodies, 12 trait declarations, 17 excluded helpers, 535 prefix comments')


if __name__ == '__main__':
    main()
