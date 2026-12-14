#!/usr/bin/env python3
"""Record the pinned rank-27 translation, without translating or executing Rust.

Usage: python scripts/record_multi_buffer_translation.py SOURCE_MULTI_BUFFER_RS
The source ends in production conversions/debug helpers, so inventory the entire
file and exclude the eleven explicitly test/test-support-only helper bodies.
"""
from repository_layout import repo_path
from pathlib import Path
import hashlib
import json
import re
import sys
from source_inventory import inventory

ROOT = Path(__file__).resolve().parents[1]
SOURCE = 'crates/multi_buffer/src/multi_buffer.rs'
COMMIT = '1ee5d079e0c70319134f3579db345be210b808bb'
SHA256 = '3d16e03b46f1534ed0c308d7797935f203a3ccb00aae272779eadd949f0e7a3f'

# The numeric algebra traits are explicit V wrappers or a tagged dimension
# algebra. This table prevents similarly named methods on unrelated types from
# being counted as coverage of an untranslated source body.
ALIASES = {
    181: ['MultiBufferRow.add_usize'],
    188: ['dimension_from_summary'],
    190: ['DimensionValue.add_text_dim'],
    192: ['DimensionValue.add_mb_text_summary'],
    198: ['dimension_from_summary'], 202: ['Point.add'],
    206: ['DimensionValue.add_mb_text_summary'],
    214: ['dimension_from_summary'], 218: ['Point.add'],
    222: ['DimensionValue.add_mb_text_summary'],
    231: ['MultiBufferOffset.str'],
    247: ['new_offset_sampler'], 259: ['new_inclusive_offset_sampler'],
    271: ['MultiBufferOffsetUniformSampler.sample'],
    277: ['dimension_from_summary'], 281: ['MultiBufferOffset.add_assign'],
    285: ['DimensionValue.add_mb_text_summary'],
    291: ['dimension_from_summary'], 295: ['MultiBufferOffsetUtf16.add_assign'],
    299: ['DimensionValue.add_mb_text_summary'],
    308: ['buffer_offset_from_summary'], 311: ['buffer_offset_from_chunk'],
    314: ['BufferOffset.add_assign'], 319: ['dimension_zero'],
    323: ['BufferOffset.add_summary'], 331: ['BufferOffset.sub'],
    337: ['BufferOffset.add_dimension_pair'],
    343: ['BufferOffset.to_point'], 349: ['BufferOffset.to_point_utf16'],
    355: ['BufferOffset.to_offset'], 361: ['BufferOffset.to_offset_utf16'],
    372: ['MultiBufferOffsetUtf16.add_usize'], 380: ['MultiBufferOffsetUtf16.add_usize'],
    386: ['MultiBufferOffsetUtf16.add_assign'], 392: ['MultiBufferOffsetUtf16.add_assign'],
    400: ['MultiBufferOffsetUtf16.sub'], 408: ['MultiBufferOffsetUtf16.sub_units'],
    426: ['MultiBufferOffset.sub'], 434: ['MultiBufferOffset.sub_usize'],
    440: ['MultiBufferOffset.sub_assign'],
    448: ['BufferOffset.add_usize'], 454: ['BufferOffset.add_assign'],
    462: ['MultiBufferOffset.add_usize'], 468: ['MultiBufferOffset.add_assign'],
    476: ['MultiBufferOffset.add_isize'], 484: ['MultiBufferOffset.add'],
    490: ['MultiBufferOffset.add_assign'],
    496: ['ToOffset.to_offset'], 497: ['ToOffset.to_offset_utf16'], 501: ['ToPoint.to_point'], 502: ['ToPoint.to_point_utf16'],
    536: ['DiffStateSnapshot.deref'], 549: ['diff_state_summary_zero'],
    553: ['DiffStateSummary.add_summary'], 563: ['DiffStateSnapshot.summary'],
    576: ['DiffStateSnapshot.key'], 582: ['max_buffer_id_zero'],
    586: ['add_max_buffer_id_summary'],
    613: ['new_diff_state', 'MultiBuffer.observe_diff_event'],
    638: ['new_diff_state', 'MultiBuffer.observe_diff_event'],
    692: ['buffer_status'], 711: ['BufferStatusCounts.add'],
    717: ['BufferStatusCounts.remove'], 734: ['BufferStateSnapshots.deref'],
    755: ['BufferStateSnapshot.debug_string'],
    809: ['DiffTransformHunkInfo.equals'], 815: ['DiffTransformHunkInfo.hash_key'],
    835: ['ExcerptBoundaryInfo.buffer', 'ExcerptBoundaryInfo.missing_buffer_message'],
    873: ['ExcerptBoundaryInfo.debug_string'], 882: ['ExcerptBoundaryInfo.equals'],
    952: ['excerpt_range'], 961: ['ExcerptRange.contains'],
    977: ['excerpt_summary_min'],
    1026: ['mb_summary_from_text_summary'], 1042: ['text_summary_from_mb_summary'],
    1058: ['text_summary'], 1066: ['mb_summary_from_text_summary'],
    1070: ['MBTextSummary.add_assign'], 1074: ['MBTextSummary.add_assign'],
    1080: ['MBTextSummary.add_assign'], 1111: ['MBTextSummary.add_assign'],
    1132: ['dimension_pair_from_summary'],
    1139: ['DimensionPair.add_text_dim'], 1148: ['DimensionPair.add_mb_text_summary'],
    1205: ['diff_transforms_zero'], 1214: ['DiffTransforms.add_summary'],
    1288: ['new_multibuffer'], 1299: ['multibuffer_without_headers'],
    1309: ['singleton_multibuffer'], 1330: ['new_multibuffer_with_snapshot'],
    1344: ['MultiBuffer.clone_buffer'],
    1545: ['MultiBuffer.edit_internal_concrete'],
    1660: ['convert_edits_to_buffer_edits'], 1889: ['merge_excerpt_ranges'],
    2260: ['buffer_content_title'],
    2589: ['sync_from_buffer_changes'], 2750: ['sync_diff_transforms'],
    2889: ['recompute_diff_transforms_for_edit'], 3093: ['append_diff_transforms'],
    3116: ['push_diff_transform'], 3132: ['push_buffer_content_transform'],
    3168: ['extend_last_buffer_content_transform'],
    6132: ['MultiBufferSnapshot.enclosing_indent', 'EnclosingIndentTask.poll', 'EnclosingIndentTask.begin_boundaries', 'EnclosingIndentTask.advance_indent_phase'],
    7485: ['new_excerpt'], 7592: ['Excerpt.equals'],
    7602: ['Excerpt.summary'], 7619: ['DiffTransform.hunk_info'],
    7632: ['DiffTransform.summary'], 7647: ['DiffTransformSummary.excerpt_len'],
    7653: ['diff_transform_summary_zero'], 7660: ['DiffTransformSummary.add_summary'],
    7667: ['path_key_min'], 7671: ['PathKey.add_excerpt_summary'],
    7681: ['dimension_zero'], 7685: ['MultiBufferOffset.add_excerpt_summary'],
    7695: ['excerpt_summary_min'], 7699: ['ExcerptSummary.add_summary'],
    7717: ['Anchor.cmp_excerpt_summary'],
    7755: ['path_key_min'], 7759: ['PathKey.add_path_summary'],
    7772: ['PathKey.cmp_excerpt_summary'],
    7785: ['dimension_zero'], 7789: ['DimensionValue.add_excerpt_summary'],
    7798: ['DimensionValue.equals'], 7804: ['DimensionValue.cmp'],
    7815: ['DimensionValue.sub'], 7826: ['DimensionValue.add'],
    7835: ['DimensionValue.add_assign'], 7844: ['DimensionValue.sub_assign'],
    7853: ['DimensionValue.equals'], 7859: ['DimensionValue.cmp'],
    7865: ['sat_sub'], 7876: ['DimensionValue.sub'], 7887: ['DimensionValue.add'],
    7896: ['DimensionValue.add_assign'], 7905: ['DimensionValue.sub_assign'],
    7911: ['dimension_zero'], 7915: ['MultiBufferOffset.add_diff_summary'],
    7925: ['DimensionValue.cmp_input_summary'],
    7935: ['DimensionValue.cmp_excerpt_dimension'],
    7943: ['dimension_zero'], 7947: ['DimensionValue.add_input_summary'],
    7957: ['DimensionValue.cmp_output_dimension'],
    7965: ['dimension_zero'], 7969: ['DimensionValue.add_output_summary'],
    8497: ['to_multi_buffer_debug_ranges'], 8504: ['to_multi_buffer_debug_ranges'],
    8513: ['to_multi_buffer_debug_range'], 8523: ['to_multi_buffer_debug_ranges'],
    8532: ['to_multi_buffer_debug_range'], 8541: ['to_multi_buffer_debug_ranges'],
    8555: ['to_multi_buffer_debug_range'],
}


def v_functions():
    found = {}
    for path in sorted((ROOT / 'modules/text/multibuffer').glob('*.v')):
        if path.name.endswith('_test.v'):
            continue
        data = path.read_text()
        for match in re.finditer(r'^(?:pub\s+)?fn\s+(?:\(([^\n]*?)\)\s+)?(\w+)', data, re.M):
            receiver = match[1]
            symbol = match[2]
            if receiver:
                typ = receiver.split('[', 1)[0].split()[-1].lstrip('&')
                symbol = typ + '.' + symbol
            found[symbol] = {'file': str(path.relative_to(ROOT)), 'line': data.count('\n', 0, match.start()) + 1}
        for match in re.finditer(r'^pub interface (\w+)', data, re.M):
            found[match[1]] = {'file': str(path.relative_to(ROOT)), 'line': data.count('\n', 0, match.start()) + 1}
            end = data.index('}', match.end())
            for method in re.finditer(r'^\s*(\w+)\(', data[match.end():end], re.M):
                found[match[1] + '.' + method[1]] = {'file': str(path.relative_to(ROOT)), 'line': data.count('\n', 0, match.end()+method.start()) + 1}
    return found


def choose_symbols(fn):
    if fn['source_line'] in ALIASES:
        return ALIASES[fn['source_line']]
    name, owner = fn['rust_name'], fn['rust_owner']
    if owner == 'free':
        return [name]
    if ' for ' in owner:
        target = owner.split(' for ')[-1].split('\n')[0].split('<')[0].strip()
        target = target.split('where')[0].strip()
        if target in {'Point', 'PointUtf16', 'MultiBufferOffset', 'MultiBufferOffsetUtf16', 'BufferOffset'}:
            return [target + '.' + name]
    match = re.search(r'\b(MultiBufferSnapshot|MultiBufferCursor|MultiBufferRows|MultiBufferChunks|ReversedMultiBufferChunks|MultiBufferBytes|ReversedMultiBufferBytes|MultiBufferDiffHunk|MultiBufferOffset|MultiBuffer|BufferStateSnapshots|DiffStateSnapshot|DiffState|ExcerptBoundaryInfo|ExcerptBoundary|ExcerptSummary|ExcerptChunks|Excerpt|MBTextSummary|IndentGuide)\b', owner)
    if match:
        return [match[1] + '.' + name]
    raise AssertionError(f'Unmapped source function: {fn}')


def save(name, value):
    (repo_path(ROOT, Path("docs") / (name))).write_text(json.dumps(value, indent=2, ensure_ascii=False) + '\n')


def record(path):
    original = path.read_bytes()
    assert len(original) == 315775 and len(original.splitlines()) == 8564
    assert hashlib.sha256(original).hexdigest() == SHA256, 'Expected pinned rank-27 source'
    inv = inventory(path, include_production_suffix=True, include_const_fns=True, classify_nested_test_cfg=True)
    inv['file'] = SOURCE
    assert len(inv['functions']) == 432 and len(inv['comments']) == 187
    included = [fn for fn in inv['functions'] if not fn['test_only']]
    excluded = [fn for fn in inv['functions'] if fn['test_only']]
    assert len(included) == 421 and len(excluded) == 11
    assert sum(fn.get('declaration_only', False) for fn in included) == 8
    save('multi_buffer_source_inventory.json', inv)
    symbols = v_functions()
    mapped = []
    for fn in included:
        targets = choose_symbols(fn)
        for target in targets:
            assert target in symbols, f'{fn["source_line"]}: missing V symbol {target}'
        mapped.append({**{key: fn[key] for key in ['rust_owner', 'rust_name', 'source_line', 'end_line']},
                       'status': 'translated', 'kind': 'trait_contract' if fn.get('declaration_only') else 'function_body',
                       'v_symbols': targets, 'v_locations': [symbols[target] for target in targets]})
    save('multi_buffer_translation_map.json', {
        'source': SOURCE, 'commit': COMMIT, 'module': 'multibuffer',
        'production_function_bodies': 413, 'trait_contracts': 8,
        'functions': sorted(mapped + [{**{key: fn[key] for key in ['rust_owner', 'rust_name', 'source_line', 'end_line']}, 'status': 'excluded_test', 'v_symbols': []} for fn in excluded], key=lambda fn: fn['source_line']),
        'macros': [
            {'rust_names': ['assert!', 'assert_eq!', 'debug_assert!', 'debug_assert_eq!'], 'v_symbols': ['MultiBufferSnapshot.anchor_at', 'ExcerptSummary.add_summary'], 'representation': 'V assertions retain production invariants; test-support invariant bodies are excluded.'},
            {'rust_names': ['format!', 'write!', 'panic!', 'unreachable!'], 'v_symbols': ['BufferStateSnapshot.debug_string', 'ExcerptBoundaryInfo.debug_string', 'MultiBufferSnapshot.debug_with_key'], 'representation': 'V interpolation, explicit debug formatting, panic, and exhaustive branches.'},
            {'rust_names': ['vec!', 'matches!'], 'v_symbols': ['sync_diff_transforms', 'recompute_diff_transforms_for_edit'], 'representation': 'Typed V arrays and branch predicates execute the source-local operations.'},
            {'rust_names': ['log::trace!'], 'v_symbols': ['MultiBufferSnapshot.trace', 'recompute_diff_transforms_for_edit'], 'source_lines': [2902, 2911, 2959, 2994, 3040], 'representation': 'All five production trace sites dispatch typed events through the optional snapshot trace sink, disabled by default.'},
            {'rust_names': ['#[derive(...)]', '#[ztracing::instrument(...)]', '#[instrument(...)]', '#[track_caller]'], 'v_symbols': ['MultiBuffer.clone_buffer', 'MultiBufferSnapshot.debug'], 'representation': 'Explicit IClone/value types, comparison/hash helpers and typed callsite debug keys; instrumentation remains non-semantic.'},
        ],
        'excluded_test_functions': [{key: fn[key] for key in ['rust_owner', 'rust_name', 'source_line', 'end_line']} for fn in excluded],
    })
    source_comments = ['// SPDX-License-Identifier: GPL-3.0-or-later', 'module multibuffer', '', '// Exact original source comments; source locations refer to the pinned Rust file.', '']
    ledger = []
    for comment in inv['comments']:
        source_comments += [f'// multi_buffer.rs:{comment["line"]}', *['// ' + line for line in comment['text'].splitlines()], '']
        ledger.append({'source_line': comment['line'], 'text': comment['text'], 'v_files': ['multibuffer/source_comments.v']})
    (ROOT / 'modules/text/multibuffer/source_comments.v').write_text('\n'.join(source_comments))
    save('multi_buffer_comment_preservation.json', {'source': SOURCE, 'comments': ledger})
    # The file has production suffixes after both cfg(test-support) impl blocks.
    excluded_sections = [[2320, 2323], [3232, 3459], [7021, 7153]]
    ranges = [[1, 2319], [2324, 3231], [3460, 7020], [7154, 8564]]
    lines = original.splitlines(keepends=True)
    save('multi_buffer_upstream.json', {
        'repository': 'https://github.com/zed-industries/zed', 'commit': COMMIT,
        'rank': 27, 'file': SOURCE, 'bytes': len(original), 'lines': len(lines), 'sha256': SHA256,
        'production_sections': ranges, 'excluded_test_support_sections': excluded_sections,
        'production_bytes': sum(len(b''.join(lines[a-1:b])) for a, b in ranges),
        'production_function_count': 421, 'production_function_bodies': 413, 'trait_declaration_count': 8,
        'excluded_test_helper_count': 11, 'comment_count': 187,
        'ranking_file': 'top 200.txt', 'retrieval': 'GitHub connector fetch_file at pinned commit; no default-branch source used',
    })
    print('Recorded 413 production bodies, 8 trait contracts, 11 excluded test helpers, and all 187 comments.')


if __name__ == '__main__':
    record(Path(sys.argv[1]))
