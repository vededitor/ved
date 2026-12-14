#!/usr/bin/env python3
"""Record rank 96 production bodies, all comments, closures, derives and macros."""
from repository_layout import repo_path
from pathlib import Path
import hashlib
import json
import re
import sys
from source_inventory import inventory, mask_rust
from check_translation import declarations, check

ROOT = Path(__file__).resolve().parents[1]
SOURCE = 'crates/terminal/src/alacritty/hyperlinks.rs'
COMMIT = '1ee5d079e0c70319134f3579db345be210b808bb'
SHA = 'c46c0313be271885894dc09ea8f6dfb8cf5895d374c4a95d7c5540569103891d'
FUNCTIONS = {
    41: ['from_parts'],
    51: ['default_searches'],
    57: ['new_searches'],
    68: ['compile_path_hyperlink_regexes'],
    91: ['find_from_grid_point', 'same_link'],
    153: ['normalize_found_word'],
    166: ['normalize_hyperlink_match'],
    219: ['try_osc8_url_to_path', 'percent_decode', 'hex_value'],
    235: ['sanitize_url_punctuation'],
    286: ['first_unbalanced_open_paren'],
    313: ['path_match', 'read_grid_line', 'match_one_regex', 'found_from_range', 'advance_point_by_str', 'parse_capture_u32', 'validate_range'],
}
CLOSURES = [
    (73, '|regex|', ['compile_path_hyperlink_regexes']),
    (75, '|error|', ['compile_path_hyperlink_regexes']),
    (126, '|url_regex|', ['find_from_grid_point']),
    (128, '|rm|', ['find_from_grid_point', 'Range.contains']),
    (129, '|url_match|', ['find_from_grid_point', 'sanitize_url_punctuation']),
    (146, '|(path, path_match)|', ['find_from_grid_point']),
    (150, '|found_word|', ['find_from_grid_point', 'normalize_found_word']),
    (230, '|segment|', ['try_osc8_url_to_path', 'percent_decode']),
    (247, '|(opens, closes), c|', ['sanitize_url_punctuation']),
    (310, '|_|', ['first_unbalanced_open_paren']),
    (328, '||', ['path_match', 'clock_now']),
    (373, '|path_range: StdRange<usize>,\n                            link_range: StdRange<usize>,\n                            position: Option<(u32, Option<u32>)>|', ['found_from_range']),
    (376, '|mut point: AlacPoint, s: &str|', ['advance_point_by_str']),
    (405, '|(line, column)|', ['found_from_range']),
    (407, '|column|', ['found_from_range']),
    (420, '|captures|', ['match_one_regex']),
    (425, '|name: &str|', ['parse_capture_u32']),
    (428, '|capture|', ['parse_capture_u32']),
    (433, '|line|', ['match_one_regex', 'parse_capture_u32']),
    (440, '||', ['match_one_regex']),
    (440, '|link|', ['match_one_regex']),
]


def write(stem, value):
    (repo_path(ROOT, Path("docs") / ('hyperlinks_' + stem + '.json'))).write_text(json.dumps(value, indent=2, ensure_ascii=False) + '\n')


def record(path):
    raw = path.read_bytes()
    assert hashlib.sha256(raw).hexdigest() == SHA, 'source differs from pinned Zed blob'
    inv = inventory(path, include_production_suffix=True, include_const_fns=True,
                    classify_nested_test_cfg=True, include_qualified_fns=True)
    inv['file'] = SOURCE
    assert len(inv['functions']) == 11 and len(inv['comments']) == 28
    assert inv['production_sections'] == [{'start_line': 1, 'end_line': 481}]
    assert not any(function['test_only'] for function in inv['functions'])
    write('source_inventory', inv)
    found = declarations('hyperlinks')

    def target(symbols):
        assert all(symbol in found for symbol in symbols), symbols
        return {'v_symbols': symbols, 'v_files': sorted({found[symbol] for symbol in symbols})}

    functions = []
    for function in inv['functions']:
        entry = {key: function[key] for key in ['rust_owner', 'rust_name', 'source_line', 'end_line']}
        entry.update(status='translated', **target(FUNCTIONS[function['source_line']]))
        functions.append(entry)
    comments = []
    ledger = 'hyperlinks/source_comments.v'
    ledger_lines = ['// SPDX-License-Identifier: GPL-3.0-or-later',
                    '// Copyright Zed Industries, Inc. Original production comments retained verbatim.',
                    'module hyperlinks', '']
    for index, comment in enumerate(inv['comments'], 1):
        marker = f"hyperlinks.rs:L{comment['line']}:C{index:03d}"
        ledger_lines += ['// ' + marker] + ['// ' + line for line in comment['text'].splitlines()] + ['']
        symbol = ('normalize_hyperlink_match' if comment['line'] < 219 else
                  'try_osc8_url_to_path' if comment['line'] < 235 else
                  'sanitize_url_punctuation' if comment['line'] < 286 else
                  'first_unbalanced_open_paren' if comment['line'] < 313 else
                  'advance_point_by_str' if comment['line'] in (383, 384) else
                  'read_grid_line' if comment['line'] in (334, 335, 336, 337) else 'match_one_regex')
        implementation = repo_path(ROOT, found[symbol])
        assert comment['text'] in implementation.read_text(), (marker, 'comment must also be adjacent to translated logic')
        comments.append({'source_line': comment['line'], 'text': comment['text'], 'marker': marker,
                         'v_file': ledger, 'v_files': [ledger, found[symbol]], 'implementation_symbol': symbol})
    (repo_path(ROOT, ledger)).write_text('\n'.join(ledger_lines))
    write('comment_preservation', {'source': SOURCE, 'comments': comments})
    production = ''.join(raw.decode().splitlines(keepends=True)[:481])
    masked, _ = mask_rust(production)
    macros = []
    for match in re.finditer(r'(?<!\w)((?:\w+::)*\w+)!\s*(?:\w+\s*)?[(\[{]', masked):
        line = masked[:match.start()].count('\n') + 1
        symbols = ['compile_path_hyperlink_regexes'] if line < 100 else ['found_from_range'] if line in (406, 407) else ['read_grid_line'] if line == 364 else ['path_match']
        macros.append({'source_line': line, 'rust_name': match[1] + '!', 'status': 'translated', **target(symbols)})
    assert len(macros) == 9
    closures = []
    for line, signature, symbols in CLOSURES:
        assert signature in '\n'.join(raw.decode().splitlines()[line - 1:line + 3]), (line, signature)
        closures.append({'source_line': line, 'source_parameters': signature, 'status': 'translated',
                         'ownership': 'Synchronous scoped borrowing closure; translated to a local loop/branch or a named helper. Owned strings, matches and byte arrays move to their result; no borrow escapes.',
                         **target(symbols)})
    derives = []
    for name, symbol in [('Clone', 'HyperlinkMatch.clone'), ('Debug', 'HyperlinkMatch.debug'),
                         ('Eq', 'HyperlinkMatch.equal'), ('PartialEq', 'HyperlinkMatch.equal')]:
        derives.append({'source_line': 33, 'rust_type': 'HyperlinkMatch', 'rust_name': name,
                        'status': 'translated', **target([symbol])})
    write('translation_map', {
        'source': SOURCE, 'commit': COMMIT, 'module': 'hyperlinks', 'functions': functions,
        'macros': macros, 'closures': closures, 'derives': derives, 'async_blocks': [],
        'constants': [{'source_line': 22, 'rust_name': 'URL_REGEX', 'v_file': 'hyperlinks/regex.v', 'v_name': 'url_regex'},
                      {'source_line': 23, 'rust_name': 'WIDE_CHAR_SPACERS', 'v_file': 'hyperlinks/types.v', 'v_name': 'wide_char_spacers'}],
        'native_ownership': target(['new_host', 'Host.clone', 'Host.drop', 'HostCore.drop', 'Handle.drop', 'release_handle',
                                    'new_term', 'compile_regex', 'new_missing_host', 'missing_request',
                                    'iterate_after', 'next_cell', 'url_matches', 'next_match', 'regex_captures', 'next_capture']),
        'ownership_adaptations': {
            'mode': 'Requires unchanged V -ownership; Owned aggregates and strings, reference/mut borrows, IClone snapshots and Arc-backed native host leases. No unsafe code or ownership suppression.',
            'regexes': 'RegexSearches is unique, owns its optional URL regex (zero-or-one array), ordered path regex handles, duration and host lease. Each native handle releases exactly once before dropping its host lease.',
            'terminal': 'Term transfers one external Term handle into V; find/path/sanitize borrow it. Native operations must address the same stable terminal contents throughout one synchronous call.',
            'iterators': 'Grid, URL-regex and capture iterators are private unique Handle owners. next() leaves advance once; early matches return immediately and Drop releases the native cursor before its borrowed terminal/regex scope ends. Grid and capture helpers end their cursor scopes before regex selection or timeout checks.',
            'matches': 'Owning result strings and parsed URL segments cannot alias freed native buffers; output snapshots clone owned borrowed data. Positions, flags and ranges remain Copy scalars.',
            'errors': 'Native runtime failures propagate through !FindResult. Regex compilation and URL parse/file-conversion failures follow the source-specific filtering/fallback branches.',
            'debug': 'HyperlinkMatch.debug uses V structural formatting; field identity/equality and cloned contents are preserved, not Rust Debug presentation punctuation.',
        },
    })
    write('upstream', {
        'rank': 96, 'repository': 'https://github.com/zed-industries/zed', 'commit': COMMIT,
        'path': SOURCE, 'url': f'https://github.com/zed-industries/zed/blob/{COMMIT}/{SOURCE}',
        'git_blob': 'a790f2a3266628ea616669e8ce611dd4841c918e', 'sha256': SHA,
        'bytes': len(raw), 'lines': raw.count(b'\n'), 'production_bytes': inv['production_bytes'],
        'production_sections': inv['production_sections'], 'production_functions': 11, 'production_comments': 28,
        'production_macros': 9, 'closures': 21, 'derives': 4, 'separate_async_blocks': 0,
        'excluded_inline_test_modules': inv['excluded_inline_test_modules'],
        'license': 'GPL-3.0-or-later', 'license_source': 'crates/terminal/Cargo.toml',
        'cargo_git_blob': 'a46453696aceb65149bbe463427626700f0802fb',
        'alacritty_source': 'https://github.com/zed-industries/alacritty/tree/4c129667ce56611becdc82de6e28218c80e2e88f',
        'dependency_contracts': 'docs/hyperlinks_dependency_contracts.json',
    })
    assert check('hyperlinks', 'hyperlinks_translation_map.json', 'hyperlinks_source_inventory.json', 11)
    print('Recorded rank 96: 11 production bodies, 28 comments, 9 macros, 21 closures and 4 derives.')


if __name__ == '__main__':
    record(Path(sys.argv[1]))
