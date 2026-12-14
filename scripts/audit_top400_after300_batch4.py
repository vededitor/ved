#!/usr/bin/env python3
"""Check the fourth ten after-300 ports against the pinned production source inventory."""
from __future__ import annotations
from repository_layout import repo_path
import argparse
import hashlib
import json
from pathlib import Path
import re
from source_inventory import inventory

ROOT = Path(__file__).resolve().parents[1]
REVISION = '1ee5d079e0c70319134f3579db345be210b808bb'


def standalone_test(lines, source_line):
    index = source_line - 2
    while index >= 0 and not lines[index].strip():
        index -= 1
    while index >= 0 and lines[index].strip().startswith('#['):
        if lines[index].strip() == '#[test]':
            return True
        index -= 1
    return False


def audit(source_root, selected):
    if not __debug__:
        raise RuntimeError('Source auditing requires Python assertions; disable -O/PYTHONOPTIMIZE.')
    manifest = json.loads((ROOT / 'translations/reports/top400_after300_batch4_selection.json').read_text())
    ranked = {int(n): p for n, p in re.findall(
        r'^\s*(\d+)\s+\d+\s+\d+\s+(\S+)$', (ROOT / 'translations/rankings/top400.txt').read_text(), re.M)}
    rows = []
    assert len(manifest['modules']) == 10
    for row in manifest['modules']:
        module, rank = row['module'], row['rank']
        if selected and module not in selected:
            continue
        assert 300 < rank <= 400
        spec = json.loads((repo_path(ROOT, Path("docs") / (f'{module}_translation.json'))).read_text())
        assert spec['rank'] == rank and spec['module'] == module
        assert spec['source_path'] == ranked[rank] == row['source_path']
        assert spec['source_revision'] == REVISION
        source = source_root / spec['source_path']
        raw = source.read_bytes()
        blob = hashlib.sha1(b'blob ' + str(len(raw)).encode() + b'\0' + raw).hexdigest()
        assert blob == spec['source_blob'] == row['source_blob'], (module, 'source identity')
        actual = inventory(source, True, True, True, True)
        lines = raw.decode().splitlines()
        expected = {(f['source_line'], f['rust_name']) for f in actual['functions']
                    if not f['test_only'] and not standalone_test(lines, f['source_line'])}
        mapped = {(f['source_line'], f['rust']) for f in spec['functions']}
        assert len(mapped) == len(spec['functions']), (module, 'duplicate source functions')
        assert expected == mapped, (module, 'functions', expected - mapped, mapped - expected)
        coverage = {line for first, last in spec['production_ranges']
                    for line in range(first, last + 1)}
        for entry in spec['functions']:
            assert entry['source_line'] in coverage
            for target in [entry, *entry.get('additional_targets', [])]:
                path = repo_path(ROOT, target['file'])
                assert path.is_file() and not path.name.endswith('_test.v')
                text = path.read_text()
                for symbol in target['symbols']:
                    name = symbol.rsplit('.', 1)[-1]
                    pattern = r'\bfn\s+(?:\([^)]*\)\s*)?' + re.escape(name) + r'(?:\[|\s*\()'
                    assert re.search(pattern, text), (module, 'missing function', symbol)
        comments = {(c['line'], c['text']) for c in actual['comments'] if c['line'] in coverage}
        recorded = {(c['source_line'], c['text']) for c in spec['comments']}
        assert comments == recorded, (module, 'comment inventory', comments - recorded, recorded - comments)
        corpus = '\n'.join(p.read_text() for p in sorted((repo_path(ROOT, module)).glob('*.v'))
                           if not p.name.endswith('_test.v'))
        for line, comment in comments:
            for part in comment.splitlines():
                assert part.strip() in corpus, (module, 'missing comment', line, part)
        rows.append(dict(rank=rank, module=module, source_path=spec['source_path'],
                         source_blob=blob, production_functions=len(mapped),
                         production_comment_tokens=len(comments), passed=True))
    assert rows, 'No selected modules'
    return dict(source_revision=REVISION, modules=rows,
                production_functions=sum(r['production_functions'] for r in rows),
                production_comment_tokens=sum(r['production_comment_tokens'] for r in rows), passed=True)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('source_root', type=Path)
    parser.add_argument('--module', action='append', default=[])
    args = parser.parse_args()
    print(json.dumps(audit(args.source_root, set(args.module)), indent=2))
