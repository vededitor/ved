#!/usr/bin/env python3
"""Audit exact sources, production function mappings and translated comments."""
from repository_layout import repo_path
import argparse
import hashlib
import json
from pathlib import Path
import re

from source_inventory import inventory

ROOT = Path(__file__).resolve().parents[1]


def effective_inventory(source, spec):
    """Exclude explicitly recorded standalone Rust test-harness functions."""
    actual = inventory(source, True, True, True, True)
    lines = source.read_text().splitlines()
    for excluded in spec.get('excluded_standalone_test_functions', []):
        functions = [f for f in actual['functions']
                     if f['source_line'] == excluded['source_line']
                     and f['rust_name'] == excluded['rust_name']]
        assert len(functions) == 1 and functions[0]['end_line'] == excluded['end_line']
        assert '#[test]' in '\n'.join(lines[excluded['start_line'] - 1:excluded['source_line'] - 1])
        functions[0]['test_only'] = True
        retained = []
        for section in actual['production_sections']:
            start, end = section['start_line'], section['end_line']
            if end < excluded['start_line'] or start > excluded['end_line']:
                candidates = [(start, end)]
            else:
                candidates = [(start, excluded['start_line'] - 1),
                              (excluded['end_line'] + 1, end)]
            for a, b in candidates:
                if a <= b and any(line.strip() for line in lines[a - 1:b]):
                    retained.append({'start_line': a, 'end_line': b})
        actual['production_sections'] = retained
        actual['comments'] = [c for c in actual['comments']
                              if not excluded['start_line'] <= c['line'] <= excluded['end_line']]
    return actual


def normalized_comment(text):
    text = re.sub(r'(?m)^\s*//[/!]?', '', text)
    text = text.replace('::', '.').replace('`', '').replace('"', '')
    text = text.replace('[', '').replace(']', '')
    return ' '.join(text.split())


def audit(source_root, selected):
    manifest = json.loads((ROOT / 'translations/reports/top200_batch_115_149/source_manifest.json').read_text())
    ranking = (ROOT / 'translations/rankings/top200.txt').read_text()
    results = []
    for spec in manifest['modules']:
        module = spec['module']
        if selected and module not in selected:
            continue
        source = source_root / spec['path']
        raw = source.read_bytes()
        blob = hashlib.sha1(b'blob ' + str(len(raw)).encode() + b'\0' + raw).hexdigest()
        assert blob == spec['git_blob'], (module, 'source identity mismatch')
        row = re.search(r'^\s*' + str(spec['rank']) + r'\s+(\d+)\s+(\d+)\s+' + re.escape(spec['path']) + r'$', ranking, re.M)
        assert row and (int(row[1]), int(row[2])) == (len(raw), raw.count(b'\n'))
        actual = effective_inventory(source, spec)
        functions = [f for f in actual['functions'] if not f['test_only']]
        assert len(functions) == spec['production_functions']
        assert len(actual['comments']) == spec['production_comments']
        assert actual['production_sections'] == spec['production_sections']
        assert actual['excluded_inline_test_modules'] == spec['excluded_inline_test_modules']
        mapping = json.loads((repo_path(ROOT, spec['translation_map'])).read_text())
        entries = [entry for entry in mapping['functions'] if not entry.get('test_only') and entry.get('status') != 'excluded_test']
        assert {(e['source_line'], e['rust_name']) for e in entries} == {(f['source_line'], f['rust_name']) for f in functions}, (module, 'incomplete function mapping')
        for entry in entries:
            files = entry.get('v_files', [entry.get('v_file')])
            symbols = entry.get('v_symbols', [entry.get('v_symbol')])
            assert files and all(name and not name.endswith('_test.v') for name in files), entry
            code = '\n'.join((repo_path(ROOT, name)).read_text() for name in files)
            for symbol in symbols:
                assert symbol, entry
                name = symbol.rsplit('.', 1)[-1]
                assert re.search(r'\bfn\s+(?:\([^)]*\)\s*)?(?:\w+\.)?' + re.escape(name) + r'(?:\[|\s*\()', code), (module, symbol)
        production = '\n'.join(p.read_text() for p in sorted((repo_path(ROOT, module)).glob('*.v')) if not p.name.endswith('_test.v'))
        corpus = normalized_comment(production)
        for comment in actual['comments']:
            adapted = spec.get('comment_adaptations', {}).get(str(comment['line']), comment['text'])
            wanted = normalized_comment(adapted)
            assert not wanted or wanted in corpus, (module, 'missing translated comment', comment['line'], adapted)
        results.append({'rank': spec['rank'], 'module': module, 'source_blob': blob,
                        'production_functions': len(functions), 'production_comments': len(actual['comments']),
                        'passed': True})
    assert results, 'No modules selected'
    report = {'source_revision': manifest['source_revision'], 'modules': results,
              'production_functions': sum(r['production_functions'] for r in results),
              'production_comments': sum(r['production_comments'] for r in results), 'passed': True}
    destination = ROOT / 'build/top200_batch_115_149'
    destination.mkdir(parents=True, exist_ok=True)
    (destination / 'source_audit.json').write_text(json.dumps(report, indent=2) + '\n')
    print(json.dumps(report, indent=2))


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('source_root', type=Path)
    parser.add_argument('--module', action='append')
    args = parser.parse_args()
    audit(args.source_root, args.module)
