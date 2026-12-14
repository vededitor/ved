#!/usr/bin/env python3
"""Pinned rank-56 production bodies, comments, macros and ownership provenance."""
from repository_layout import repo_path
from pathlib import Path
import hashlib
import json
import re
import sys
from source_inventory import inventory
from check_translation import declarations

ROOT = Path(__file__).resolve().parents[1]
SOURCE = 'crates/buffer_diff/src/buffer_diff.rs'
COMMIT = '1ee5d079e0c70319134f3579db345be210b808bb'
SHA256 = '926c3b05a08f0413cf49166d49b9bb2a540306f2a4a8f60d5fd1f3ecf6cf4dd5'


def write(name, value):
    (repo_path(ROOT, Path("docs") / (name))).write_text(json.dumps(value, indent=2, ensure_ascii=False) + '\n')


def record(path):
    raw = path.read_bytes()
    assert hashlib.sha256(raw).hexdigest() == SHA256
    source = raw.decode()
    inv = inventory(path, include_production_suffix=True, include_const_fns=True,
                    classify_nested_test_cfg=True, include_qualified_fns=True)
    inv['file'] = SOURCE
    assert len(inv['functions']) == 100
    assert sum(item['test_only'] for item in inv['functions']) == 11
    assert len(inv['comments']) == 105
    assert inv['production_sections'] == [{'start_line': 1, 'end_line': 2455}]
    write('buffer_diff_source_inventory.json', inv)
    write('buffer_diff_upstream.json', {
        'rank': 56, 'repository': 'https://github.com/zed-industries/zed',
        'commit': COMMIT, 'path': SOURCE,
        'url': f'https://github.com/zed-industries/zed/blob/{COMMIT}/{SOURCE}',
        'sha256': SHA256,
        'blob_sha': hashlib.sha1(b'blob ' + str(len(raw)).encode() + b'\0' + raw).hexdigest(),
        'bytes': len(raw), 'lines': len(raw.splitlines()),
        'production_sections': inv['production_sections'],
        'production_lines': inv['production_lines'], 'production_bytes': inv['production_bytes'],
        'production_functions': 89, 'production_function_bodies': 86,
        'trait_declarations': 3, 'excluded_test_helpers': 11,
        'production_comments': 105,
        'excluded_inline_test_modules': inv['excluded_inline_test_modules'],
        'license': 'GPL-3.0-or-later',
        'license_evidence': f'https://github.com/zed-industries/zed/blob/{COMMIT}/crates/buffer_diff/Cargo.toml',
        'license_evidence_blob_sha': 'c66cbd85afab9f462ad41dd2ee13f9071b32886e',
        'ownership_reference': 'https://github.com/vlang/v/blob/master/doc/ownership.md',
        'supplemental_sources': [
            {'path': 'crates/text/src/patch.rs', 'blob_sha': '4b72d10f3cf1e8c072eea77af11d02f7af4b9c4c', 'sections': 'Point-specialized production Patch algorithms'},
            {'path': 'crates/rope/src/point.rs', 'blob_sha': 'a2491f6b0ec9152f775aba037d3fdc0603bbdc9d', 'sections': 'Point arithmetic and ordering'},
            {'path': 'crates/clock/src/clock.rs', 'blob_sha': '57612c5ff70ad7088dc4ff4bc348377b78184bae', 'sections': 'Global equality and changed_since'},
            {'path': 'crates/text/src/anchor.rs', 'blob_sha': '3108959f5f01e5c843916dcb3836d52443c53282', 'sections': 'Anchor identity, sentinels and native comparison boundary'},
            {'path': 'crates/text/src/text.rs', 'blob_sha': '6718afdecb5266fcec91e42b74afff241d71e160', 'sections': 'BufferSnapshot anchor operations and LineEnding::normalize_arc'},
            {'path': 'crates/language/src/text_diff.rs', 'blob_sha': 'e82c0a75ac266cc364bcab89b57ef03ae62d5c7a', 'sections': 'DiffOptions defaults and word_diff_ranges boundary'},
        ],
    })
    lines = ['// SPDX-License-Identifier: GPL-3.0-or-later',
             '// Every comment in the pinned rank-56 production prefix is preserved.',
             '// Comments within excluded test-support helpers remain documentary evidence.',
             'module bufferdiff', '']
    comments = []
    for index, comment in enumerate(inv['comments'], 1):
        marker = f"buffer_diff.rs:L{comment['line']}:C{index:03d}"
        lines.extend(['// ' + marker, *['// ' + text for text in comment['text'].splitlines()], ''])
        comments.append({'source_line': comment['line'], 'text': comment['text'],
                         'marker': marker, 'v_file': 'bufferdiff/source_comments.v'})
    (ROOT / 'modules/text/bufferdiff/source_comments.v').write_text('\n'.join(lines).rstrip() + '\n')
    write('buffer_diff_comment_preservation.json', {'source': SOURCE, 'source_commit': COMMIT, 'comments': comments})
    found = declarations('bufferdiff')
    functions = []
    extra = {
        'diff_update_diff': ['normalize_base_text', 'run_update_task'],
        'diff_set_base_text': ['poll_set_base_text', 'advance_base_task', 'take_base_task_work', 'complete_base_task_work', 'run_base_task_background'],
        'compute_hunks': ['hunk_sink_process_change'],
        'diff_unstage_staged_hunks': ['stable_sort_index_edits', 'compare_edit_order'],
        'snapshot_compute_uncommitted_index_edits': ['merge_index_edit', 'validate_index_edits'],
        'snapshot_patch_for_buffer_range': ['patch_compose', 'patch_old_to_new'],
        'snapshot_patch_for_base_text_range': ['patch_compose'],
    }
    for item in inv['functions']:
        entry = {key: item[key] for key in ['rust_owner', 'rust_name', 'source_line', 'end_line']}
        if item['test_only']:
            entry.update(status='excluded_test', v_symbols=[], v_files=[],
                         note='cfg(test/test-support) helper, excluded by the production scope')
            functions.append(entry)
            continue
        name, owner = item['rust_name'], item['rust_owner']
        if owner == 'pub trait DiffOperations': symbol = 'operations_' + ('default_' if name in ('stage', 'unstage') else '') + name
        elif owner == 'impl DiffOperations for RestoreDiffOperations': symbol = 'restore_' + name
        elif owner == 'impl std::fmt::Debug for BufferDiffSnapshot': symbol = 'snapshot_debug'
        elif owner == 'impl BufferDiffUpdate': symbol = 'update_' + name
        elif owner == 'impl PendingHunk': symbol = 'pending_hunk_' + name
        elif owner == 'impl sum_tree::Item for InternalDiffHunk': symbol = 'internal_hunk_summary'
        elif owner == 'impl sum_tree::Item for PendingHunk': symbol = 'pending_hunk_summary'
        elif owner == 'impl sum_tree::Summary for DiffHunkSummary': symbol = 'summary_' + ('add' if name == 'add_summary' else name)
        elif 'SeekTarget' in owner: symbol = ('anchor_' if owner.endswith('for Anchor') else 'offset_') + 'summary_cmp'
        elif owner == 'impl BufferDiffSnapshot': symbol = 'snapshot_' + name
        elif 'HunkSink' in owner: symbol = 'hunk_sink_' + name
        elif owner == 'impl std::fmt::Debug for BufferDiff': symbol = 'diff_debug'
        elif owner == 'impl BufferDiff': symbol = 'diff_' + name
        elif owner == 'impl DiffHunk': symbol = 'hunk_' + name
        elif owner == 'impl DiffHunkStatus': symbol = 'status_' + name
        else: symbol = name
        symbols = [symbol, *extra.get(symbol, [])]
        assert all(value in found for value in symbols), (item, symbols)
        entry.update(status='translated', v_symbols=symbols, v_files=sorted(set(found[value] for value in symbols)))
        functions.append(entry)
    macros, excluded = [], []
    prefix = '\n'.join(source.splitlines()[:2455])
    for match in re.finditer(r'\b((?:\w+::)*\w+)!\s*[({\[]', prefix):
        line = prefix.count('\n', 0, match.start()) + 1
        name = match.group(1)
        if line == 2453:
            excluded.append({'source_line': line, 'name': name, 'status': 'excluded_test'})
            continue
        if line in (573, 690): symbols = ['snapshot_patch_for_buffer_range' if line == 573 else 'snapshot_patch_for_base_text_range']
        elif line <= 1016: symbols = ['snapshot_compute_uncommitted_index_edits', 'merge_index_edit', 'validate_index_edits']
        elif line == 1299: symbols = ['hunk_sink_compute_line_offsets']
        elif line in (1976, 1980): symbols = ['diff_update_diff']
        elif line == 2034: symbols = ['diff_set_snapshot_with_secondary']
        elif line == 2212: symbols = ['diff_snapshot']
        elif line <= 2283: symbols = ['advance_base_task', 'poll_set_base_text']
        elif line == 2349: symbols = ['status_has_secondary_hunk']
        else: symbols = ['status_is_pending']
        macros.append({'source_line': line, 'name': name, 'status': 'translated', 'v_symbols': symbols})
    assert len(macros) == 23 and len(excluded) == 1
    write('buffer_diff_translation_map.json', {
        'source': SOURCE, 'source_commit': COMMIT, 'module': 'bufferdiff',
        'production_function_bodies': 86, 'trait_declarations': 3,
        'functions': functions, 'macros': macros, 'excluded_macros': excluded,
        'ownership_adaptations': {
            'Arc<str>': 'SharedText retains Arc allocation identity; OptionalText has private zero-or-one owned storage.',
            'Arc<BufferDiffSnapshot>': 'SharedSnapshot retains immutable snapshots; explicit copies keep native TextSnapshot leases alive.',
            'Entity/WeakEntity/Task': 'NativeHandle/WeakHandle own Arc/Weak native resources. Final Drop releases or cancels through the supplied hook.',
            'SumTree/cursors': 'Sorted owned arrays and monotonic cursor indices preserve inclusive Left seeks, preceding/suffix slices, filtering and row summaries.',
            'borrowed iterators': 'Hunks owns the fully materialized output for an immutable snapshot; iterator closure bodies execute in source order.',
            'async move': 'UpdateTask owns its captures. SetBaseTextTask uses explicit pending phases and a weak target, two source version checks, native request leases, and background completion delivery.',
            'borrowed accessors': 'Public snapshot/lease accessors return retained owners instead of unchecked nested Arc views.',
            'ordinary functions': 'Explicit receiver functions preserve pinned compiler local/return cleanup metadata; only IClone/Drop hooks are methods.',
            'owning result arrays': 'Owned aggregate wrappers retain array cleanup metadata; no owning Option/map conditional projections.',
        },
        'native_adapter_boundaries': [
            'imara_diff Histogram computation AND postprocess_lines canonicalization',
            'language::word_diff_ranges and LanguageSettings::resolve',
            'text CRDT anchor creation/resolution/order/validity and edit history',
            'GPUI native buffer/entity operations, tasks, executor dispatch, event delivery',
            'language buffer diff, set_line_ending, snapshot_with_edits and fast_forward',
        ],
    })
    print('bufferdiff: 86 bodies + 3 trait declarations, 11 excluded helpers, 105 comments, 23 production macros recorded')


if __name__ == '__main__':
    if len(sys.argv) != 2:
        raise SystemExit('usage: record_buffer_diff_translation.py PATH_TO_EXACT_buffer_diff.rs')
    record(Path(sys.argv[1]))
