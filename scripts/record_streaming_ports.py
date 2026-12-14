#!/usr/bin/env python3
"""Record pinned production function/comment coverage for the three streaming ports."""
from repository_layout import repo_path
from pathlib import Path
import argparse, hashlib, json, re
from source_inventory import inventory

ROOT = Path(__file__).resolve().parents[1]
REVISION = '1ee5d079e0c70319134f3579db345be210b808bb'
SPECS = [
    (306, 'streamingfuzzymatcher', 'crates/agent/src/tools/edit_session/streaming_fuzzy_matcher.rs'),
    (334, 'streamingeditparser', 'crates/agent/src/tools/edit_session/streaming_parser.rs'),
    (383, 'streamingdiff', 'crates/streaming_diff/src/streaming_diff.rs'),
]

def target(module, function):
    name, owner = function['rust_name'], function['rust_owner']
    if module == 'streamingeditparser':
        return module + '/parser.v', name
    if module == 'streamingfuzzymatcher':
        if name == 'new':
            name = next(v for k, v in [('StreamingFuzzyMatcher', 'new_matcher'), ('BufferLines', 'new_buffer_lines'), ('QueryLine', 'new_query_line'), ('SearchState', 'new_search_state'), ('SearchMatrix', 'new_search_matrix')] if k in owner)
        return module + '/matcher.v', name
    if name == 'new':
        name = 'new_matrix' if owner == 'impl Matrix' else 'new_diff'
    elif name == 'fmt':
        name = 'str'
    file = 'line_diff.v' if 'LineDiff' in owner or name in ['is_line_start', 'is_line_end'] else 'diff.v'
    return module + '/' + file, name


def record(source_root):
    for rank, module, source_path in SPECS:
        source = source_root / source_path
        raw = source.read_bytes()
        actual = inventory(source, True, True, True, True)
        functions = []
        for function in actual['functions']:
            if function['test_only']:
                continue
            file, symbol = target(module, function)
            code = (repo_path(ROOT, file)).read_text()
            assert re.search(r'\bfn\s+(?:\([^)]*\)\s*)?' + re.escape(symbol) + r'(?:\[|\s*\()', code), (file, symbol)
            functions.append({'source_line': function['source_line'], 'rust': function['rust_name'], 'rust_owner': function['rust_owner'], 'file': file, 'symbols': [symbol]})
        comments = [{'source_line': entry['line'], 'text': entry['text']} for entry in actual['comments']]
        spec = {
            'rank': rank, 'module': module, 'source_path': source_path, 'source_revision': REVISION,
            'source_blob': hashlib.sha1(b'blob ' + str(len(raw)).encode() + b'\0' + raw).hexdigest(),
            'production_ranges': [[s['start_line'], s['end_line']] for s in actual['production_sections']],
            'excluded_inline_test_modules': actual['excluded_inline_test_modules'],
            'functions': functions, 'comments': comments,
        }
        (repo_path(ROOT, Path("docs") / (f'{module}_translation.json'))).write_text(json.dumps(spec, indent=2) + '\n')
        ledger = '// SPDX-License-Identifier: GPL-3.0-or-later\nmodule ' + module + '\n\n// Indexed upstream commentary; V logic preserves these contracts.\n'
        for comment in comments:
            ledger += '\n// ' + source.name + ':' + str(comment['source_line']) + '\n'
            ledger += '\n'.join('// ' + line for line in comment['text'].splitlines()) + '\n'
        (repo_path(ROOT, module) / 'source_comments.v').write_text(ledger)
        print(f'{module}: {len(functions)} production functions, {len(comments)} comment tokens')

if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('source_root', type=Path)
    record(parser.parse_args().source_root)
