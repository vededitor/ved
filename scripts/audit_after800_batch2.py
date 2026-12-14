#!/usr/bin/env python3
"""Check twenty selected ports after rank 800 against the pinned source inventory."""
from __future__ import annotations
from repository_layout import repo_path
import argparse
import hashlib
import json
from pathlib import Path
import re
from source_inventory import inventory, mask_rust

ROOT = Path(__file__).resolve().parents[1]
REVISION = '1ee5d079e0c70319134f3579db345be210b808bb'


def declared_symbols(text):
    """Read V declaration names without matching text in comments or strings."""
    out, index = [], 0
    while index < len(text):
        if text.startswith('//', index):
            end = text.find('\n', index)
            index = len(text) if end < 0 else end
        elif text.startswith('/*', index):
            depth = 1
            index += 2
            while index < len(text) and depth:
                if text.startswith('/*', index):
                    depth += 1
                    index += 2
                elif text.startswith('*/', index):
                    depth -= 1
                    index += 2
                else:
                    if text[index] == '\n':
                        out.append('\n')
                    index += 1
        elif text[index] in "\"'`":
            quote = text[index]
            previous = text[:index].rstrip()[-1:]
            lifetime = re.match(r"'[A-Za-z_]\w*(?=\s)", text[index:]) if previous == '&' else (
                re.match(r"'[A-Za-z_]\w*(?=\s*[,\]])", text[index:]) if previous in ['[', ','] else None)
            if quote == "'" and lifetime:
                out.append(lifetime.group(0))
                index += len(lifetime.group(0))
                continue
            index += 1
            while index < len(text):
                if text[index] == '\\':
                    index += 2
                elif text[index] == quote:
                    index += 1
                    break
                else:
                    if text[index] == '\n':
                        out.append('\n')
                    index += 1
            out.append(' ')
        else:
            out.append(text[index])
            index += 1
    code = ''.join(out)
    symbols = set()
    for match in re.finditer(r'^\s*(?:pub\s+)?fn\s+(?:\(([^)]*)\)\s*)?([A-Za-z_]\w*)(?=\[|\s*\()', code, re.M):
        receiver, name = match.groups()
        if receiver:
            owner = re.search(r"(?:&(?:'\w+\s+)?)?([A-Za-z_]\w*)(?:\[[^]]*\])?\s*$", receiver)
            assert owner, ('unrecognized receiver', receiver)
            symbols.add(owner.group(1) + '.' + name)
        else:
            symbols.add(name)
    return symbols


def standalone_test(lines, source_line):
    index = source_line - 2
    while index >= 0 and not lines[index].strip():
        index -= 1
    while index >= 0 and lines[index].strip().startswith('#['):
        if lines[index].strip() == '#[test]':
            return True
        index -= 1
    return False


def query_macro_arms(text):
    """Inventory the generated query methods whose name is the `$id` token."""
    code, _ = mask_rust(text)
    stack, pairs = [], {}
    for index, token in enumerate(code):
        if token == '{':
            stack.append(index)
        elif token == '}':
            pairs[stack.pop()] = index
    assert not stack
    arms = []
    for match in re.finditer(r'(?m)^[ \t]*\(\$vis:vis\s+(?:async\s+fn|fn(?:\s+async)?)\s+\$id:ident', code):
        start = code.index('(', match.start(), match.end())
        arrow = code.index('=>', match.end())
        opening = code.index('{', arrow + 2)
        closing = pairs[opening]
        arms.append(dict(source_line=text.count('\n', 0, start) + 1,
                         end_line=text.count('\n', 0, closing) + 1,
                         pattern=text[start:arrow].strip()))
    assert len(arms) == 19, ('Pinned query macro arm inventory changed', len(arms))
    return arms


def audit(source_root, selected):
    if not __debug__:
        raise RuntimeError('Source auditing requires Python assertions; disable -O/PYTHONOPTIMIZE.')
    manifest = json.loads((ROOT / 'translations/reports/after800_batch2_selection.json').read_text())
    assert manifest['source_revision'] == REVISION
    assert manifest['requested_source_count'] == manifest['selected_source_count'] == 20
    ranking_paths = {row.get('ranking_file', manifest.get('ranking_file', 'top1000.txt'))
                     for row in manifest['modules']}
    ranked = {}
    for ranking_path in sorted(ranking_paths):
        for n, p in re.findall(r'^\s*(\d+)\s+\d+\s+\d+\s+(\S+)$', (repo_path(ROOT, ranking_path)).read_text(), re.M):
            number = int(n)
            assert number not in ranked or ranked[number] == p, 'ranking prefix changed'
            ranked[number] = p
    rows = []
    assert len(manifest['modules']) == manifest['selected_source_count']
    for key in ['rank', 'module', 'source_path']:
        assert len({row[key] for row in manifest['modules']}) == manifest['selected_source_count'], ('duplicate selection', key)
    assert selected <= {row['module'] for row in manifest['modules']}, 'Unknown module selection'
    for row in manifest['modules']:
        module, rank = row['module'], row['rank']
        if selected and module not in selected:
            continue
        assert 600 < manifest['minimum_rank'] <= rank <= manifest['maximum_rank'] <= max(ranked)
        spec = json.loads((repo_path(ROOT, Path("docs") / (f'{module}_translation.json'))).read_text())
        assert spec['rank'] == rank and spec['module'] == module
        assert spec['source_path'] == ranked[rank] == row['source_path']
        assert spec['source_revision'] == REVISION
        source = source_root / spec['source_path']
        raw = source.read_bytes()
        blob = hashlib.sha1(b'blob ' + str(len(raw)).encode() + b'\0' + raw).hexdigest()
        assert blob == spec['source_blob'] == row['source_blob'], (module, 'source identity')
        assert len(raw) == row['source_bytes'] and len(raw.splitlines()) == row['source_lines'], (module, 'source size')
        actual = inventory(source, True, True, True, True, True, True)
        required_ranges = [[section['start_line'], section['end_line']]
                           for section in actual['production_sections']]
        assert spec['production_ranges'] == required_ranges, (module, 'incomplete production ranges')
        lines = raw.decode().splitlines()
        coverage = {line for first, last in required_ranges
                    for line in range(first, last + 1)}
        expected = {(f['source_line'], f['rust_name']) for f in actual['functions']
                    if f['source_line'] in coverage and not f['test_only']
                    and not standalone_test(lines, f['source_line'])}
        mapped = {(f['source_line'], f['rust']) for f in spec['functions']}
        assert len(mapped) == len(spec['functions']), (module, 'duplicate source functions')
        assert expected == mapped, (module, 'functions', expected - mapped, mapped - expected)
        for entry in spec['functions']:
            assert entry['source_line'] in coverage
            for target in [entry, *entry.get('additional_targets', [])]:
                path = repo_path(ROOT, target['file'])
                assert path.is_file() and not path.name.endswith('_test.v')
                assert path.suffix == '.v' and path.parent == repo_path(ROOT, module), (module, 'target outside production module', path)
                assert target['symbols'], (module, 'empty target symbol mapping')
                symbols = declared_symbols(path.read_text())
                for symbol in target['symbols']:
                    present = symbol in symbols or ('.' not in symbol and
                              any(found.rsplit('.', 1)[-1] == symbol for found in symbols))
                    assert present, (module, 'missing declaration or receiver', symbol)
        macro_arms = []
        if spec['source_path'] == 'crates/db/src/query.rs':
            macro_arms = query_macro_arms(raw.decode())
            recorded_arms = spec.get('macro_arms', [])
            assert len(recorded_arms) == len(macro_arms), (module, 'all query macro arms must be mapped')
            expected_arms = {(arm['source_line'], arm['end_line'], arm['pattern']) for arm in macro_arms}
            mapped_arms = {(arm['source_line'], arm['end_line'], arm['pattern']) for arm in recorded_arms}
            assert expected_arms == mapped_arms, (module, 'query macro arm coverage differs')
            assert len(mapped_arms) == len(recorded_arms), (module, 'duplicate macro arm')
            for arm in recorded_arms:
                path = repo_path(ROOT, arm['file'])
                assert path.suffix == '.v' and path.parent == repo_path(ROOT, module) and not path.name.endswith('_test.v')
                symbols = declared_symbols(path.read_text())
                assert arm['symbols'] and all(symbol in symbols for symbol in arm['symbols']), (module, 'missing macro implementation', arm)
        comments = {(c['line'], c['text']) for c in actual['comments'] if c['line'] in coverage}
        recorded = {(c['source_line'], c['text']) for c in spec['comments']}
        assert len(recorded) == len(spec['comments']), (module, 'duplicate source comments')
        assert comments == recorded, (module, 'comment inventory', comments - recorded, recorded - comments)
        corpus = '\n'.join(p.read_text() for p in sorted((repo_path(ROOT, module)).glob('*.v'))
                           if not p.name.endswith('_test.v'))
        for line, comment in comments:
            for part in comment.splitlines():
                assert part.strip() in corpus, (module, 'missing comment', line, part)
        rows.append(dict(rank=rank, module=module, source_path=spec['source_path'],
                         source_blob=blob, production_functions=len(mapped),
                         production_comment_tokens=len(comments), production_macro_arms=len(macro_arms), passed=True))
    assert rows, 'No selected modules'
    return dict(source_revision=REVISION, modules=rows,
                production_functions=sum(r['production_functions'] for r in rows),
                production_macro_arms=sum(r['production_macro_arms'] for r in rows),
                production_comment_tokens=sum(r['production_comment_tokens'] for r in rows), passed=True)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('source_root', type=Path)
    parser.add_argument('--module', action='append', default=[])
    args = parser.parse_args()
    print(json.dumps(audit(args.source_root, set(args.module)), indent=2))
