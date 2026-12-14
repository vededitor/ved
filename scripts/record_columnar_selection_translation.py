#!/usr/bin/env python3
"""Reproduce rank 93 provenance, all body/site mappings, and its empty comment ledger."""
from repository_layout import repo_path
from pathlib import Path
import hashlib
import json
import re
import sys

from source_inventory import inventory, mask_rust
from check_translation import declarations, check
from audit_ranks_94_96_98 import closure_sites

ROOT = Path(__file__).resolve().parents[1]
SOURCE = 'crates/editor/src/columnar_selection.rs'
COMMIT = '1ee5d079e0c70319134f3579db345be210b808bb'
SHA = 'a961e829a82b11d35047bd3226154cf1113292495473766f201b90f30c0e8e75'
BLOB = '99654c89c25628737b1ae9f81584aa1372623e6c'
FUNCTIONS = {
    16: ['new_rows'],
    20: ['ColumnarSelectionRows.columns_for_ranges', 'columns_for_ranges', 'endpoint_less'],
    50: ['ColumnarSelectionRows.points_for_rows', 'points_for_rows', 'query_endpoint_less', 'ordered_pair'],
    123: ['ColumnarSelectionRows.point_for_cursor'],
    211: ['ColumnarSelectionRows.floor_buffer_point', 'floor_cursor'],
    245: ['ColumnarSelectionRows.buffer_row_cursor'],
    256: ['ColumnarSelectionRows.buffer_row'],
    268: ['ColumnarSelectionRows.row'],
    339: ['row_text'], 343: ['row_text_with_tabs'],
    353: ['RowText.cursor'], 364: ['RowText.forward_cursor'],
    373: ['RowText.floor_forward'], 403: ['RowText.advance_columns'],
    417: ['RowText.floor_at'], 439: ['RowText.retreat_to'],
    453: ['RowText.next_boundary'], 466: ['RowText.previous_boundary'],
    479: ['RowChunks.chunk', 'RowChunks.chunk_text'],
    505: ['RowChunks.locate'],
    516: ['RowChunks.resolve', 'RowChunks.resolve_text', 'last_scalar_start', 'first_scalar_end'],
    596: ['BoundaryCursor.byte'],
}


def git_blob(raw):
    return hashlib.sha1(b'blob ' + str(len(raw)).encode() + b'\0' + raw).hexdigest()


def write(stem, value):
    (repo_path(ROOT, Path("docs") / (f'columnar_selection_{stem}.json'))).write_text(
        json.dumps(value, indent=2, ensure_ascii=False) + '\n')


def record(path):
    raw = path.read_bytes()
    assert len(raw) == 113955 and raw.count(b'\n') == 2852
    assert hashlib.sha256(raw).hexdigest() == SHA and git_blob(raw) == BLOB
    inv = inventory(path, True, True, True, True)
    inv['file'] = SOURCE
    assert len(inv['functions']) == 25 and not inv['comments']
    assert inv['production_sections'] == [{'start_line': 1, 'end_line': 600}]
    assert sum(f['test_only'] for f in inv['functions']) == 3
    write('source_inventory', inv)
    found = declarations('columnarselection')

    def target(symbols):
        assert all(symbol in found for symbol in symbols), symbols
        return {'v_symbols': symbols, 'v_files': sorted({found[symbol] for symbol in symbols})}

    def owner(line):
        return next(f for f in inv['functions'] if f['source_line'] <= line <= f['end_line'])

    functions = []
    for f in inv['functions']:
        entry = {key: f[key] for key in ('rust_owner', 'rust_name', 'source_line', 'end_line')}
        if f['test_only']:
            entry.update(status='excluded_test', v_symbols=[], v_files=[],
                         reason='Explicit #[cfg(test)] helper, excluded by top 200.txt scope.')
        else:
            entry.update(status='translated', **target(FUNCTIONS[f['source_line']]))
        functions.append(entry)

    production = ''.join(raw.decode().splitlines(keepends=True)[:600])
    masked, _ = mask_rust(production)
    macros = []
    for match in re.finditer(r'(?<!\w)((?:\w+::)*\w+)!\s*(?:\w+\s*)?[(\[{]', masked):
        line = masked[:match.start()].count('\n') + 1
        macros.append({'source_line': line, 'rust_name': match[1] + '!', 'status': 'translated',
                       **target(FUNCTIONS[owner(line)['source_line']])})
    closures = []
    for line, start, end in closure_sites(masked):
        f = owner(line)
        entry = {'source_line': line, 'source_parameters': production[start:end]}
        if f['test_only'] or line in (497, 518):
            entry.update(status='excluded_test', v_symbols=[], v_files=[],
                         reason='Explicit #[cfg(test)] ROW_WORK instrumentation; no production effect.')
        else:
            entry.update(status='translated',
                         ownership='Synchronous borrowing closure translated to a loop, scalar comparator or local conditional. Snapshot text remains borrowed through the explicit lifetime; result/cache collections retain independent ownership.',
                         **target(FUNCTIONS[f['source_line']]))
        closures.append(entry)
    derives = [
        {'source_line': 306, 'rust_name': 'Clone, Copy', 'status': 'translated',
         'adaptation': 'TextChunk becomes a scalar CachedChunk index/byte-range record. Its text is obtained as a lifetime-bound borrow of the snapshot or static tab buffer; copies never own source strings.',
         'v_files': ['columnarselection/types.v', 'columnarselection/text.v']},
        {'source_line': 312, 'rust_name': 'Clone', 'status': 'translated',
         'adaptation': 'BoundaryCursor contains independently copyable scalar GraphemeState and chunk index. Provider payloads must not contain owning or borrowed pointers.',
         'v_files': ['columnarselection/types.v']},
        {'source_line': 331, 'rust_name': 'Clone, Copy, PartialEq, Eq', 'status': 'translated',
         'adaptation': 'BoundaryQuery is a V scalar enum with value copies and native equality.',
         'v_files': ['columnarselection/types.v']},
    ]
    write('translation_map', {'source': SOURCE, 'commit': COMMIT, 'module': 'columnarselection',
          'functions': functions, 'macros': macros, 'closures': closures, 'derives': derives,
          'async_blocks': [], 'ownership_adaptations': {
              'snapshot': "Private ColumnarSelectionRows['a] retains &'a DisplaySnapshot; private RowText/RowChunks retain &'a SnapshotRow. Public scoped functions borrow snapshots only within the call and return owned arrays.",
              'strings': 'UTF-8 chunk strings and static tab-control slices are borrowed. The transient join bridge owns at most eight UTF-8 bytes and is borrowed only for a provider call.',
              'collections': 'Endpoint/result/cache arrays are owned and moved. One-element BufferRowCursor arrays implement movable Option slots with pop(), not shared mutable aliases.',
              'cursors': 'Rust cursor clones become independent scalar state copies. External GraphemeProvider callbacks cannot retain text/context references.',
          }})
    ledger = '// SPDX-License-Identifier: GPL-3.0-or-later\nmodule columnarselection\n\n'
    ledger += '// The exact pinned production prefix (lines 1–600) contains zero Rust comments.\n'
    ledger += '// Ownership and algorithm notes are placed beside the translated implementation.\n'
    (ROOT / 'modules/editor/columnarselection/source_comments.v').write_text(ledger)
    write('comment_preservation', {'source': SOURCE, 'comments': []})
    cargo = (path.parents[1] / 'Cargo.toml').read_bytes()
    assert git_blob(cargo) == '4aeb91daea2fa983ff38c281d55885e783920ff9'
    assert b'license = "GPL-3.0-or-later"' in cargo
    write('upstream', {'rank': 93, 'repository': 'https://github.com/zed-industries/zed',
          'commit': COMMIT, 'path': SOURCE, 'url': f'https://github.com/zed-industries/zed/blob/{COMMIT}/{SOURCE}',
          'git_blob': BLOB, 'sha256': SHA, 'bytes': len(raw), 'lines': raw.count(b'\n'),
          'production_sections': inv['production_sections'], 'production_functions': 22,
          'excluded_test_helpers': 3, 'production_comments': 0, 'production_macros': len(macros),
          'production_closures': sum(c['status'] == 'translated' for c in closures),
          'excluded_instrumentation_closures': 2, 'derives': len(derives), 'separate_async_blocks': 0,
          'excluded_inline_test_modules': inv['excluded_inline_test_modules'],
          'license': 'GPL-3.0-or-later', 'license_source': 'crates/editor/Cargo.toml',
          'cargo_git_blob': git_blob(cargo), 'cargo_sha256': hashlib.sha256(cargo).hexdigest()})
    assert check('columnarselection', 'columnar_selection_translation_map.json',
                 'columnar_selection_source_inventory.json', 22)
    print('Recorded 22 production bodies, 3 excluded helpers, 0 comments, 4 macros, 18 production closures, 2 excluded instrumentation closures and 3 derives.')


if __name__ == '__main__':
    record(Path(sys.argv[1]))
