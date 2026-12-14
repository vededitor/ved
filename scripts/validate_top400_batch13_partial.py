#!/usr/bin/env python3
"""Validate the explicitly incomplete safe subset of rank128.

Passing this gate never marks the source map, source file or primary coverage
complete. The full-source batch validator is separate and remains unchanged.
"""
from __future__ import annotations
from repository_layout import repo_path
import argparse
import hashlib
import json
import os
from pathlib import Path
import re

from source_inventory import inventory, mask_rust
from audit_top400_after300_batch9 import declared_symbols
from validate_top400_batch13 import (
    ROOT, OUT, SANITIZER_FLAGS, compiler_identity, expected_error,
    local_dependencies, run, sha256,
)

MODULE = 'sandboxendtoend'
MAP = ROOT / 'translations/mappings/sandbox/sandboxendtoend_translation.json'
SUPPORT_FILES = ['scripts/validate_top400_batch13_partial.py',
                 'scripts/validate_top400_batch13.py', 'scripts/source_inventory.py',
                 'scripts/audit_top400_after300_batch9.py', 'top400.txt', 'v.mod']


def files_in(directory: Path) -> dict[str, str]:
    return {str(p.relative_to(ROOT)): sha256(p) for p in sorted(directory.rglob('*'))
            if p.is_file() and p.name != '.DS_Store' and '__pycache__' not in p.parts}


def validation_inputs() -> dict:
    dependencies = local_dependencies(MODULE)
    return {'local_dependencies': dependencies,
            'local_dependency_files_sha256': {p: d for name in dependencies
                                              for p, d in files_in(repo_path(ROOT, name)).items()},
            'validation_support_sha256': {p: sha256(repo_path(ROOT, p)) for p in SUPPORT_FILES}}


def v_literal(value: str) -> str:
    return "'" + value.replace('\\', '\\\\').replace("'", "\\'").replace('\n', '\\n').replace(
        '\r', '\\r').replace('\t', '\\t').replace('$', '\\$') + "'"


def source_cases(source: str, code: str) -> list[tuple[int, int, str]]:
    cases = []
    for match in re.finditer(r'\bt\.push\s*\(', code):
        depth, end = 1, match.end()
        while depth:
            character = code[end]
            depth += 1 if character == '(' else -1 if character == ')' else 0
            end += 1
        name = re.search(r'"(?:\\.|[^"\\])*"', source[match.end():end])
        assert name
        cases.append((source.count('\n', 0, match.start()) + 1,
                      source.count('\n', 0, end) + 1, json.loads(name[0])))
    return cases


def audit(row: dict, revision: str) -> dict:
    if not __debug__:
        raise RuntimeError('Partial source auditing requires assertions.')
    spec = json.loads(MAP.read_text())
    assert spec['status'] == 'incomplete' and spec['full_source_coverage'] is False
    assert row['module'] == MODULE and row['rank'] == 128
    for key in ['rank', 'module', 'source_path', 'source_blob', 'source_bytes', 'source_lines']:
        assert spec[key] == row[key], key
    assert spec['source_revision'] == revision
    source_path = OUT / 'source' / row['source_path']
    raw = source_path.read_bytes()
    assert len(raw) == row['source_bytes']
    blob = hashlib.sha1(b'blob ' + str(len(raw)).encode() + b'\0' + raw).hexdigest()
    assert blob == row['source_blob']
    source = raw.decode()
    code, _ = mask_rust(source)
    masked_lines = code.splitlines()
    actual = inventory(source_path, True, True, True, True, True)
    assert spec['production_ranges'] == [[s['start_line'], s['end_line']]
                                        for s in actual['production_sections']]
    signature = re.compile(r'^\s*(?:pub(?:\([^)]*\))?\s+)?(?:(?:async|unsafe|safe|extern|const)\s+)*fn\s+(\w+)')
    expected = set()
    for function in actual['functions']:
        assert not function['test_only']
        for number in range(function['source_line'], function['end_line'] + 1):
            match = signature.match(masked_lines[number - 1])
            if match and match[1] == function['rust_name']:
                expected.add((number, function['rust_name']))
                break
        else:
            raise AssertionError(('missing signature', function))
    translated = spec['functions']
    omitted = spec['excluded_functions']
    records = [(f['source_line'], f['rust']) for f in translated + omitted]
    assert len(records) == len(set(records)) == len(expected) == 32
    assert set(records) == expected
    for entry in translated:
        assert entry['status'] in ['translated', 'partial']
        if entry['status'] == 'partial':
            assert entry.get('note')
        path = repo_path(ROOT, entry['file'])
        assert path.parent == repo_path(ROOT, MODULE) and path.suffix == '.v'
        assert not path.name.endswith('_test.v')
        assert entry['symbols'] and set(entry['symbols']) <= declared_symbols(path.read_text())
    assert all(entry.get('reason') for entry in omitted)
    source_comments = {c['line']: c['text'] for c in actual['comments']}
    included = spec['comments']
    excluded = spec['excluded_comments']
    comment_lines = [c['source_line'] for c in included + excluded]
    assert len(comment_lines) == len(set(comment_lines)) == len(source_comments) == 152
    assert set(comment_lines) == set(source_comments)
    corpus = '\n'.join(p.read_text() for p in (repo_path(ROOT, MODULE)).glob('*.v') if not p.name.endswith('_test.v'))
    for comment in included:
        assert comment['text'] == source_comments[comment['source_line']]
        assert all(line.strip() in corpus for line in comment['text'].splitlines())
    for comment in excluded:
        text = source_comments[comment['source_line']]
        assert comment['reason'] and comment['sha256'] == hashlib.sha256(text.encode()).hexdigest()
    cases = source_cases(source, code)
    recorded_cases = spec['scenarios']
    expected_cases = {(start, end, name) for start, end, name in cases}
    mapped_cases = {(r['source_line'], r['end_line'], r['name']) for r in recorded_cases}
    assert len(recorded_cases) == len(mapped_cases) == len(expected_cases) == 66
    assert mapped_cases == expected_cases
    table = (repo_path(ROOT, MODULE) / 'scenarios.v').read_text()
    included_cases = [r for r in recorded_cases if r['status'] == 'translated']
    excluded_cases = [r for r in recorded_cases if r['status'] == 'excluded']
    assert len(included_cases) + len(excluded_cases) == 66 and excluded_cases
    assert {int(n) for n in re.findall(r'// Source scenario at line (\d+)\.', table)} == {
        row['source_line'] for row in included_cases}
    for case in included_cases:
        assert case['target'] == 'sandboxendtoend/scenarios.v' and case['symbol'] == 'table'
        assert v_literal(case['name']) in table
    assert all(case.get('reason') for case in excluded_cases)
    return {'functions': len(translated), 'fully_translated_functions': sum(f['status'] == 'translated' for f in translated),
            'partial_functions': sum(f['status'] == 'partial' for f in translated),
            'excluded_functions': len(omitted), 'source_functions': 32,
            'comments': len(included), 'excluded_comments': len(excluded), 'source_comments': 152,
            'translated_scenarios': len(included_cases), 'excluded_scenarios': len(excluded_cases),
            'source_scenarios': 66, 'source_blob': blob, 'full_source_coverage': False}


def validate(row: dict, revision: str, compiler: Path, sanitizers: bool) -> dict:
    out = OUT / MODULE
    (out / 'tmp').mkdir(parents=True, exist_ok=True)
    environment = dict(os.environ, TMPDIR=str(out / 'tmp'),
                       VTOOLS_CACHE_DIR=str(ROOT / 'build/toolchain/tools_cache'))
    sanitized_environment = dict(environment, ASAN_OPTIONS='detect_leaks=0:halt_on_error=1',
                                 UBSAN_OPTIONS='halt_on_error=1:print_stacktrace=1')
    flags = [compiler, '-ownership', '-no-skip-unused', '-enable-globals', '-no-parallel',
             '-cc', 'gcc', '-gc', 'none', '-nocache', '-path', f'{ROOT}|@vlib|@vmodules']
    result = {'module': MODULE, 'rank': 128, 'source_status': 'incomplete',
              'source_map_completed': False, 'full_source_coverage': False,
              'source_revision': revision, 'passed': False, 'checks': [],
              'sanitizers': {'enabled': sanitizers, 'leak_detection': False},
              'runtime_ownership_guards': 0, 'sanitized_runtime_ownership_guards': 0}
    try:
        identity = compiler_identity(compiler)
        assert identity['compiler_source_unmodified'], 'compiler must remain unmodified'
        result.update(identity)
        before_files = files_in(repo_path(ROOT, MODULE))
        before_map = sha256(MAP)
        before_inputs = validation_inputs()
        result.update(before_inputs)
        result['files_sha256'] = before_files
        result['source_map_sha256'] = before_map
        result['audit'] = audit(row, revision)
        print(json.dumps({'partial_audit': result['audit']}, indent=2), flush=True)
        code, _ = run(flags + ['-shared', '-o', out / f'lib{MODULE}.so', MODULE], out / 'build.log', environment)
        result['checks'].append({'name': 'all_partial_production_declarations', 'passed': code == 0})
        if code:
            return result
        tests = sorted((repo_path(ROOT, MODULE)).glob('*_test.v'))
        assert tests, 'missing behavior tests'
        result['behavior_groups'] = sum(len(re.findall(r'(?m)^fn test_\w+\(', p.read_text())) for p in tests)
        assert result['behavior_groups'] > 0
        spec = json.loads(MAP.read_text())
        native = spec['native_lifetime_tests']
        symbols = set().union(*(declared_symbols(p.read_text()) for p in tests))
        assert native and len(native) == len(set(native))
        assert all(name.startswith('test_') and name in symbols for name in native)
        result['native_lifetime_tests'] = native
        result['sanitized_behavior_groups'] = 0
        for test in tests:
            for sanitized in ([False, True] if sanitizers else [False]):
                suffix = '_sanitized' if sanitized else ''
                executable = out / (test.stem + suffix)
                env = sanitized_environment if sanitized else environment
                command = flags + (SANITIZER_FLAGS if sanitized else [])
                code, _ = run(command + ['-o', executable, test], out / (test.stem + suffix + '_compile.log'), env)
                if code == 0:
                    code, _ = run([executable], out / (test.stem + suffix + '_run.log'), env)
                result['checks'].append({'name': test.name + (':asan_ubsan' if sanitized else ''), 'passed': code == 0})
                if sanitized and code == 0:
                    result['sanitized_behavior_groups'] += len(re.findall(r'(?m)^fn test_\w+\(', test.read_text()))
        fixtures = sorted((repo_path(ROOT, MODULE) / 'ownership_fixtures').glob('*.v.txt'))
        result['positive_ownership_fixtures'] = sum(p.name.endswith('_positive.v.txt') for p in fixtures)
        result['negative_ownership_fixtures'] = len(fixtures) - result['positive_ownership_fixtures']
        result['sanitized_positive_ownership_fixtures'] = 0
        assert result['positive_ownership_fixtures'] and result['negative_ownership_fixtures']
        for fixture in fixtures:
            source = out / fixture.name.removesuffix('.txt')
            source.write_text(fixture.read_text())
            executable = source.with_suffix('')
            code, output = run(flags + ['-o', executable, source], out / (source.stem + '.log'), environment)
            positive = fixture.name.endswith('_positive.v.txt')
            if positive:
                passed = code == 0
                if passed:
                    code, _ = run([executable], out / (source.stem + '_run.log'), environment)
                    passed = code == 0
            else:
                expected = re.search(r'(?m)^// expect-error: (.+)$', fixture.read_text())
                assert expected, ('missing expected diagnostic', fixture.name)
                passed = code != 0 and expected_error(output, expected[1])
            result['checks'].append({'name': fixture.name, 'passed': bool(passed)})
            # Intentionally invalid fixtures are never executed.
            if positive and passed and sanitizers:
                executable = source.with_name(source.stem + '_sanitized')
                code, _ = run(flags + SANITIZER_FLAGS + ['-o', executable, source],
                              out / (source.stem + '_sanitized_compile.log'), sanitized_environment)
                if code == 0:
                    code, _ = run([executable], out / (source.stem + '_sanitized_run.log'), sanitized_environment)
                result['checks'].append({'name': fixture.name + ':asan_ubsan', 'passed': code == 0})
                if code == 0:
                    result['sanitized_positive_ownership_fixtures'] += 1
        frozen = {
            'unchanged_module_files_and_file_set': files_in(repo_path(ROOT, MODULE)) == before_files,
            'unchanged_source_map': sha256(MAP) == before_map,
            'unchanged_validation_inputs': validation_inputs() == before_inputs,
            'unchanged_unmodified_compiler': compiler_identity(compiler) == identity,
            'unchanged_partial_source_audit': audit(row, revision) == result['audit'],
        }
        result['checks'].extend({'name': name, 'passed': passed} for name, passed in frozen.items())
        result['passed'] = all(check['passed'] for check in result['checks'])
    except Exception as error:
        result['error'] = repr(error)
        print(repr(error), flush=True)
    return result


def main() -> None:
    if not __debug__:
        raise RuntimeError('Validation requires Python assertions.')
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--sanitizers', action='store_true')
    args = parser.parse_args()
    os.chdir(ROOT)
    manifest = json.loads((ROOT / 'translations/reports/top400_batch13_selection.json').read_text())
    selected = [row for row in manifest['partial_sources'] if row['module'] == MODULE]
    assert len(selected) == 1 and selected[0]['status'] == 'incomplete'
    row = selected[0]
    ranking = (ROOT / 'translations/rankings/top400.txt').read_text()
    assert f"Source commit: {manifest['source_revision']}" in ranking
    ranks = {int(rank): (int(size), int(lines), path) for rank, size, lines, path in re.findall(
        r'(?m)^\s*(\d+)\s+(\d+)\s+(\d+)\s+(\S+)\s*$', ranking)}
    assert ranks[128] == (row['source_bytes'], row['source_lines'], row['source_path'])
    compiler = Path(os.environ.get('V_COMPILER', str(ROOT / 'build/toolchain/v/v'))).resolve()
    result = validate(row, manifest['source_revision'], compiler, args.sanitizers)
    target = OUT / MODULE / 'validation.json'
    target.write_text(json.dumps(result, indent=2) + '\n')
    print(json.dumps({'passed': result['passed'], 'source_status': result['source_status'],
                      'full_source_coverage': False, 'report': str(target.relative_to(ROOT))}, indent=2))
    raise SystemExit(0 if result['passed'] else 1)


if __name__ == '__main__':
    main()
