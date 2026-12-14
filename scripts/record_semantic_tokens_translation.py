#!/usr/bin/env python3
"""Record rank 92 production bodies, comments, macros and captured continuations."""
from repository_layout import repo_path
from pathlib import Path
import hashlib
import json
import re
import sys
from source_inventory import inventory, mask_rust
from check_translation import declarations, check

ROOT = Path(__file__).resolve().parents[1]
SOURCE = 'crates/editor/src/semantic_tokens.rs'
COMMIT = '1ee5d079e0c70319134f3579db345be210b808bb'
SHA = '994bd60433d9dfcda697641cf8deb751c8a6d439ac909da75adca64040ee0f5a'
FUNCTIONS = {
    38: ['new_state'], 50: ['state_enabled'], 54: ['toggle_enabled'],
    63: ['invalidate_buffer'], 67: ['update_rules', 'rules_equal', 'rgba_equal', 'rgba_option_equal', 'override_equal'],
    78: ['supports_semantic_tokens'], 93: ['semantic_highlights_enabled'],
    97: ['toggle_semantic_highlights'], 108: ['invalidate_semantic_tokens', 'clear_fetched'],
    115: ['refresh_semantic_tokens', 'fetched_order', 'highlight_order', 'collection_order', 'collect_query_buffers', 'lookup_buffer', 'read_buffer_info', 'contains_buffer', 'notify_editor', 'poll_update', 'poll_task', 'begin_update', 'launch_queries', 'poll_queries', 'apply_results', 'apply_buffer_tokens', 'current_language', 'cached_version', 'cache_version', 'version_changed_since', 'clear_highlights', 'invalidate_highlights', 'insert_highlights', 'make_unique', 'copied_highlight_map', 'stable_sort_highlights', 'highlight_compare'],
    345: ['server_precedences', 'precedence_for'],
    379: ['buffer_into_editor_highlights'],
    411: ['convert_token', 'no_style_defined', 'rule_matches', 'has_modifier', 'named_style', 'apply_rule', 'decoration_color', 'convert_color'],
}
CLOSURES = [
    (84, '|this, cx|'), (85, '|buffer|'), (123, '|display_map, _|'),
    (140, '|(buffer_id, _)|'), (147, '|p|'), (155, '|buffer|'),
    (156, '|buffer_id|'), (157, '|editor_buffer|'), (177, '|buffer_id|'),
    (178, '|buffer_id|'), (183, '|buffer|'), (194, '|display_map, _|'),
    (199, '|editor, cx|'), (204, '|editor, cx|'), (207, '|(buffer_id, buffer)|'),
    (213, '|known_version|'), (218, '|task|'), (232, '|editor, cx|'),
    (233, '|display_map, _|'), (251, '|display_map, _|'), (286, '|buf|'),
    (286, '|l|'), (300, '|display_map, cx|'), (301, '|lsp_store, cx|'),
    (324, '|a, b|'), (328, '||'), (352, '|language_name|'), (358, '|id|'),
    (358, '|max|'), (362, '|&server_id|'), (365, '|adapter|'),
    (368, '|ordered_adapter|'), (391, '|token|'),
    (396, '|((multi_buffer_start, multi_buffer_end), token)|'),
    (418, '|rule: &&SemanticTokenRule|'), (421, '|m|'), (434, '|style|'),
    (445, '||'), (445, '|s|'), (465, '|w|'), (474, '|s|'), (480, '|u|'), (495, '|s|'),
]
OWNERS = ['new_native', 'clone_native', 'retain_native', 'native_count', 'downgrade_native', 'upgrade_native', 'release_native', 'call', 'one_handle', 'drop_editor', 'drop_task', 'consume_task', 'new_highlight_map', 'drop_map_core', 'drop_highlight_set', 'highlight_map_count', 'snapshot_highlights', 'editor_highlights', 'new_editor', 'Native.clone', 'Native.drop', 'NativeCore.drop', 'WeakNative.clone', 'WeakNative.drop', 'Editor.drop', 'RefreshTask.drop', 'HighlightMap.clone', 'HighlightMap.drop', 'MapCore.drop', 'HighlightSet.clone', 'HighlightSet.drop', 'HighlightSetCore.drop', 'missing_request', 'missing_color']

def write(stem, value):
    (repo_path(ROOT, Path("docs") / ('semantic_tokens_' + stem + '.json'))).write_text(json.dumps(value, indent=2, ensure_ascii=False) + '\n')

def closure_symbols(line):
    if line < 100: return ['supports_semantic_tokens']
    if line == 123: return ['refresh_semantic_tokens', 'clear_highlights']
    if line == 140: return ['fetched_order', 'clear_fetched']
    if line == 147: return ['downgrade_native', 'refresh_semantic_tokens']
    if line in (155, 156, 157): return ['collect_query_buffers', 'lookup_buffer', 'read_buffer_info']
    if line in (177, 178, 183): return ['refresh_semantic_tokens', 'contains_buffer', 'lookup_buffer', 'read_buffer_info']
    if line == 194: return ['invalidate_highlights']
    if line == 199: return ['refresh_semantic_tokens', 'poll_update', 'poll_task', 'drop_task']
    if line in (204, 207): return ['begin_update', 'launch_queries', 'cached_version']
    if line == 213: return ['version_changed_since']
    if line == 218: return ['launch_queries', 'poll_queries']
    if line in (232, 233): return ['apply_results', 'invalidate_highlights', 'invalidate_buffer']
    if line == 251: return ['invalidate_highlights']
    if line == 286: return ['current_language']
    if line in (300, 301): return ['apply_buffer_tokens', 'insert_highlights']
    if line in (324, 328): return ['stable_sort_highlights', 'highlight_compare']
    if line <= 368: return ['server_precedences']
    if line in (391, 396): return ['buffer_into_editor_highlights']
    if line == 418: return ['rule_matches']
    if line == 421: return ['has_modifier']
    if line == 434: return ['named_style']
    if line in (480, 495): return ['apply_rule', 'decoration_color']
    return ['apply_rule']

def record(path):
    raw = path.read_bytes()
    assert hashlib.sha256(raw).hexdigest() == SHA
    inv = inventory(path, include_production_suffix=True, include_const_fns=True, classify_nested_test_cfg=True, include_qualified_fns=True)
    inv['file'] = SOURCE
    assert len(inv['functions']) == 14 and len(inv['comments']) == 3
    assert sum(not f['test_only'] for f in inv['functions']) == 13
    assert inv['production_sections'] == [{'start_line': 1, 'end_line': 507}]
    write('source_inventory', inv)
    ledger = 'semantictokens/source_comments.v'
    lines = ['// SPDX-License-Identifier: GPL-3.0-or-later', '// Copyright Zed Industries, Inc. Original production comments retained verbatim.', 'module semantictokens', '']
    comments = []
    for index, comment in enumerate(inv['comments'], 1):
        marker = f"semantic_tokens.rs:L{comment['line']}:C{index:03d}"
        lines += ['// ' + marker] + ['// ' + text for text in comment['text'].splitlines()] + ['']
        comments.append({'source_line': comment['line'], 'text': comment['text'], 'marker': marker, 'v_files': [ledger, 'semantictokens/style.v'], 'implementation_symbol': 'server_precedences'})
    (repo_path(ROOT, ledger)).write_text('\n'.join(lines))
    implementation = (ROOT / 'modules/editor/semantictokens/style.v').read_text()
    comment_block = '\n'.join('\t' + comment['text'] for comment in inv['comments'])
    assert comment_block + '\n\tbase :=' in implementation, 'server precedence rationale must remain beside its translated calculation'
    write('comment_preservation', {'source': SOURCE, 'comments': comments})
    found = declarations('semantictokens')
    def target(symbols):
        assert all(symbol in found for symbol in symbols), symbols
        return {'v_symbols': symbols, 'v_files': sorted({found[symbol] for symbol in symbols})}
    functions = []
    for function in inv['functions']:
        item = {key: function[key] for key in ['rust_owner', 'rust_name', 'source_line', 'end_line']}
        if function['test_only']:
            item.update(status='excluded_test', reason='Explicit #[cfg(test)] take_update_task accessor; trailing inline Rust tests are separately excluded.', v_symbols=[], v_files=[])
        else: item.update(status='translated', **target(FUNCTIONS[function['source_line']]))
        functions.append(item)
    production = ''.join(raw.decode().splitlines(keepends=True)[:507])
    masked, _ = mask_rust(production)
    macros = []
    for match in re.finditer(r'(?<!\w)((?:\w+::)*\w+)!\s*(?:\w+\s*)?[(\[{]', masked):
        line = masked[:match.start()].count('\n') + 1
        symbols = ['apply_results'] if match[1] == 'log::error' else ['apply_rule']
        macros.append({'source_line': line, 'rust_name': match[1] + '!', 'status': 'translated', **target(symbols)})
    assert [(m['source_line'], m['rust_name']) for m in macros] == [(257, 'log::error!'), (436, 'macro_rules!'), (450, 'overwrite!'), (456, 'overwrite!'), (462, 'overwrite!'), (471, 'overwrite!'), (480, 'overwrite!'), (492, 'overwrite!')]
    closures = []
    for line, parameters in CLOSURES:
        assert parameters in raw.decode().splitlines()[line - 1], (line, parameters)
        ownership = 'Synchronous borrowing closure translated as an ordinary function or a local loop; no native owner escapes without a retained Arc lease.'
        if line == 199:
            ownership = 'Spawn is captured into a unique RefreshTask: buffer owners, provider Arc, Host service Arc, invalidation IDs and original-identity Weak editor/project. First poll starts the 50ms timer. Replacement drops old timers/query receivers before capture/context parents.'
        elif line == 218:
            ownership = 'The query task, buffer ID and independently owned vector-clock snapshot move into Fetch. All tasks are created before polling; join completion preserves original query-map order regardless of readiness order.'
        elif line == 396:
            ownership = 'Source lifetime-generic iterator borrows tokens/stylizer/theme/snapshot/interner. Its only caller immediately extends a Vec; V performs the same ordered loop while those borrows remain live, returning owned Copy highlights.'
        closures.append({'source_line': line, 'source_parameters': parameters, 'status': 'translated', 'ownership': ownership, 'async_move': line == 199, **target(closure_symbols(line))})
    assert len(closures) == 43
    write('translation_map', {
        'source': SOURCE, 'commit': COMMIT, 'module': 'semantictokens', 'functions': functions,
        'macros': macros, 'closures': closures, 'derives': [],
        'async_blocks': [{'source_line': 218, 'status': 'translated', 'async_move': True, 'ownership': 'Fetch owns the captured buffer ID, vector clock and native query receiver through readiness or cancellation.', **target(['launch_queries', 'poll_queries', 'drop_task'])}],
        'native_ownership': target(OWNERS),
        'ownership_adaptations': {
            'mode': 'Actual unchanged V -ownership. Owning strings/arrays and explicit Owned aggregates, Arc/Weak native entities, custom Drop for tasks and Arc-backed COW maps.',
            'contexts': 'retain_native attaches service parents in original Arc control-block storage. Weak identity survives retention. Final native child callback runs before releasing service parent owners, outside parent-state locks.',
            'options': 'Zero-or-one owner arrays replace owning Options. Copy-only style/anchor options use present-plus-value wrappers, and rule equality ignores absent payloads.',
            'async': 'Foreground poll_update drives created/timer/launch/queries/apply/done. Genuine native timer/query leaves may remain pending; missing adapters report explicit errors.',
            'iterator': 'buffer_into_editor_highlights preserves tuple pairing, zip truncation, missing anchors, conversion order and interner effects. Source lifetime generics remain scoped borrows and the eager result is owned.',
            'modifier_names': 'The rules iterator lends each name to has_modifier as &string. An owned caller name remains usable without an implicit consuming copy.',
            'collections': 'Local V filtering/deduplication/cache mutation is authoritative; a typed native standard-collection order primitive replays full insertion/removal/clear history and validates exact live key sets. Original server-token map iteration order is supplied directly by the owning query reply.',
            'dependency_values': 'Global.changed_since is locally translated vector-clock comparison. Rules retain exact active-payload equality; HighlightStyleInterner Eq/Hash, anchor cmp and Rgba->Hsla remain typed pinned-native leaves.',
        },
    })
    dependencies = json.loads((ROOT / 'translations/reports/semantic_tokens_dependency_contracts.json').read_text())
    write('upstream', {
        'rank': 92, 'repository': 'https://github.com/zed-industries/zed', 'commit': COMMIT,
        'path': SOURCE, 'url': f'https://github.com/zed-industries/zed/blob/{COMMIT}/{SOURCE}',
        'git_blob': '34f955760da5f3fcc54ecc405da1b9cd85b32b36', 'sha256': SHA,
        'bytes': len(raw), 'lines': raw.count(b'\n'), 'production_sections': inv['production_sections'],
        'production_functions': 13, 'excluded_cfg_test_helpers': 1, 'production_comments': 3,
        'production_macros': 8, 'closures': 43, 'derives': 0, 'separate_async_blocks': 1,
        'excluded_inline_test_modules': inv['excluded_inline_test_modules'],
        'license': 'GPL-3.0-or-later', 'license_source': 'crates/editor/Cargo.toml',
        'cargo_git_blob': '4aeb91daea2fa983ff38c281d55885e783920ff9',
        'cargo_sha256': 'd1933150887c22c215c7e5afc2031de89a584d4673a05dee0c42acb6aa5fe0d0',
        'dependency_contracts': dependencies,
    })
    assert check('semantictokens', 'semantic_tokens_translation_map.json', 'semantic_tokens_source_inventory.json', 13)
    print('Recorded 13 production bodies, 1 excluded test helper, 3 comments, 8 macros, 43 closures, 0 derives and 1 separate async block.')

if __name__ == '__main__':
    record(Path(sys.argv[1]))
