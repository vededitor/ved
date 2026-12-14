#!/usr/bin/env python3
"""Audit and execute the twenty ranked Rust-to-V ownership translations.

Each gate compiles every production declaration, executes behavior tests, and
checks both accepted and rejected imported ownership programs. No compiler
source is modified. Native adapters are described separately from these gates.
"""
from __future__ import annotations
from repository_layout import repo_path
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import time

from source_inventory import inventory

ROOT = Path(__file__).resolve().parents[1]
SELECTION = ROOT / 'translations/reports/top1000_gaps20_selection.json'
FLAGS = ['-ownership', '-nocache', '-cc', 'gcc', '-cflags', '-pipe', '-gc', 'none',
         '-no-parallel', '-no-skip-unused', '-W']


def digest(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()


def local_dependencies(module):
    pending = [module]
    seen = set()
    while pending:
        name = pending.pop()
        if name in seen:
            continue
        seen.add(name)
        for path in (repo_path(ROOT, name)).glob('*.v'):
            if path.name.endswith('_test.v'):
                continue
            for imported in re.findall(r'^import ([\w.]+)', path.read_text(), re.M):
                candidate = imported.replace('.', '/')
                if (repo_path(ROOT, candidate)).is_dir():
                    pending.append(candidate)
    return sorted(seen - {module})


def dependency_fingerprints(module):
    return {str(path.relative_to(ROOT)): digest(path)
            for name in local_dependencies(module)
            for path in sorted((repo_path(ROOT, name)).glob('*.v'))
            if not path.name.endswith('_test.v')}


def audit(row, selection, source_root):
    source = source_root / row['source_path']
    raw = source.read_bytes()
    blob = hashlib.sha1(b'blob ' + str(len(raw)).encode() + b'\0' + raw).hexdigest()
    assert blob == row['source_blob'], (row['module'], 'source blob changed')
    assert len(raw) == row['source_bytes'] and len(raw.splitlines()) == row['source_lines']
    actual = inventory(source, **selection['source_inventory_options'])
    functions = [f for f in actual['functions'] if not f['test_only']]
    mapping = json.loads((repo_path(ROOT, row['translation_map'])).read_text())
    assert mapping['source_path'] == row['source_path']
    assert mapping['source_revision'] == selection['source_revision']
    expected = {(f['rust_owner'], f['rust_name'], f['source_line']) for f in functions}
    mapped = {(f['rust_owner'], f['rust'], f['source_line']) for f in mapping['functions']}
    assert mapped == expected, (row['module'], 'function map differs', expected - mapped, mapped - expected)
    assert len(mapping['functions']) == len(functions)
    targets = mapping['functions']
    if row['module'] == 'dbquery':
        # query.rs generates methods entirely via query!, including a final
        # "fn async" pattern. Check both dispatch paths against the pinned arms.
        lines = raw.decode().splitlines()
        macro = mapping['macro_translation']
        assert macro['source_macro'] == 'query!'
        assert lines[macro['source_line'] - 1] == 'macro_rules! query {'
        arms = {'direct': [], 'queued': []}
        for number, line in enumerate(lines, 1):
            if line.strip().startswith('($vis:vis '):
                arms['queued' if 'async' in line.split() else 'direct'].append(number)
        assert sum(map(len, arms.values())) == macro['arms']
        targets = mapping['targets']
        assert len(targets) == len(arms)
        assert {t['file'] for t in targets} == set(macro['targets'])
        assert {t['dispatch']: t['arm_lines'] for t in targets} == arms
    for function in targets:
        target = repo_path(ROOT, function['file'])
        assert target.is_file() and target.suffix == '.v'
        text = target.read_text()
        assert function['symbols'], function
        for symbol in function['symbols']:
            if row['module'] == 'dbquery' and '.' in symbol:
                owner, method = symbol.split('.')
                pattern = r'\bfn\s+\(\w+ &?' + re.escape(owner) + r'\) ' + re.escape(method) + r'\('
                assert re.search(pattern, text), symbol
                continue
            name = symbol.rsplit('.', 1)[-1]
            assert re.search(r'\bfn\s+(?:\([^\n]*?\)\s+)?' + re.escape(name) + r'\s*(?:\[|\()', text), (row['module'], symbol)
    comments = {(c['line'], c['text']) for c in actual['comments']}
    mapped_comments = {(c.get('source_line', c.get('line')), c['text']) for c in mapping['comments']}
    assert comments == mapped_comments, (row['module'], 'comment map differs')
    production = '\n'.join(p.read_text() for p in sorted((repo_path(ROOT, row['module'])).glob('*.v')) if not p.name.endswith('_test.v'))
    normalized = ' '.join(production.split())
    for _, comment in comments:
        assert ' '.join(comment.split()) in normalized, (row['module'], 'missing original comment', comment)
    assert len(functions) == row['production_function_count']
    assert len(comments) == row['production_comment_count']
    return dict(rank=row['rank'], module=row['module'], source_path=row['source_path'],
                source_blob=blob, production_functions=len(functions),
                production_comments=len(comments), production_lines=actual['production_lines'])


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--module', action='append', default=[])
    parser.add_argument('--source-root', type=Path, default=ROOT / 'build/upstream')
    parser.add_argument('--audit-only', action='store_true')
    parser.add_argument('--sanitizers', action='store_true')
    parser.add_argument('--output', type=Path)
    args = parser.parse_args()
    os.chdir(ROOT)
    selection = json.loads(SELECTION.read_text())
    chosen = set(args.module) or {r['module'] for r in selection['modules']}
    assert chosen <= {r['module'] for r in selection['modules']}
    rows = [r for r in selection['modules'] if r['module'] in chosen]
    audits = [audit(r, selection, args.source_root) for r in rows]
    if args.audit_only:
        print(json.dumps(dict(status='passed', modules=audits), indent=2))
        return
    compiler = Path(os.environ.get('V_COMPILER', ROOT / 'build/toolchain/v/v')).resolve()
    version = subprocess.check_output([str(compiler), '-version'], text=True).strip()
    revision = subprocess.check_output(['git', '-C', str(compiler.parent), 'rev-parse', 'HEAD'], text=True).strip()
    assert revision[:7] in version
    subprocess.run(['git', '-C', str(compiler.parent), 'diff', '--quiet'], check=True)
    subprocess.run(['git', '-C', str(compiler.parent), 'diff', '--cached', '--quiet'], check=True)
    build = ROOT / 'build/top1000_gaps20_validation' / ('_'.join(sorted(chosen)) if args.module else 'all')
    (build / 'tmp').mkdir(parents=True, exist_ok=True)
    env = dict(os.environ, TMPDIR=str(build / 'tmp'), V_SKIP_VVMRC='1',
               ASAN_OPTIONS='detect_leaks=0:halt_on_error=1', UBSAN_OPTIONS='halt_on_error=1')
    for key in ['VFLAGS', 'VCFLAGS', 'CFLAGS', 'CPPFLAGS', 'LDFLAGS', 'VTEST_ONLY_FN',
                'V_CHECK_INSTANCES_IN_BUILD', 'V_CHECK_SELECTED_FILES_ONLY', 'V_DIAGNOSTICS_SERVER']:
        env[key] = ''
    output = args.output or build / 'validation.json'
    report = dict(status='in_progress', source_revision=selection['source_revision'],
                  compiler=dict(version=version, revision=revision, upstream_modified=False,
                                executable_sha256=digest(compiler)), flags=FLAGS,
                  sanitizer_leak_detection=False if args.sanitizers else None,
                  modules=[], combined=None)
    report['validation_inputs'] = {
        str(path.relative_to(ROOT)): digest(path)
        for path in [Path(__file__).resolve(), ROOT / 'v.mod', ROOT / 'scripts/source_inventory.py',
                     ROOT / 'translations/rankings/top1000.txt', ROOT / 'translations/reports/top1000_gaps20_selection.json',
                     *[repo_path(ROOT, row['translation_map']) for row in rows]]}

    def save():
        output.parent.mkdir(parents=True, exist_ok=True)
        output.write_text(json.dumps(report, indent=2) + '\n')

    def run(command, label, reject=False):
        started = time.monotonic()
        result = subprocess.run(command, cwd=ROOT, env=env, text=True, capture_output=True)
        text = result.stdout + result.stderr
        (build / (label + '.log')).write_text(text)
        bad_memory = re.search(r'double string\.free\(\) detected|ERROR: (?:AddressSanitizer|LeakSanitizer)|runtime error:', text)
        if reject:
            errors = '\n'.join(line for line in text.splitlines() if ': error:' in line)
            assert result.returncode != 0 and re.search(r'use of moved value|because it is borrowed|cannot .*borrow|cannot return .*local|outlive|lifetime', errors, re.I), (label, text)
        elif result.returncode != 0 or bad_memory:
            report['status'] = 'failed'
            report['failure'] = dict(label=label, command=command, exit_code=result.returncode, output=text[-8000:])
            save()
            raise RuntimeError(label + '\n' + text[-8000:])
        print(label + ': passed', flush=True)
        item = dict(label=label, exit_code=result.returncode, seconds=round(time.monotonic() - started, 3),
                    log_sha256=hashlib.sha256(text.encode()).hexdigest())
        if reject:
            item['expected_ownership_diagnostic'] = errors
        return item

    for row, source_audit in zip(rows, audits):
        module = row['module']
        files = sorted(p for p in (repo_path(ROOT, module)).rglob('*') if p.is_file())
        fingerprints = {str(p.relative_to(ROOT)): digest(p) for p in files}
        record = dict(source_audit, file_sha256=fingerprints, checks=[], behavior_groups=0,
                      local_dependency_sha256=dependency_fingerprints(module),
                      ownership_positive_controls=0, ownership_rejections=0)
        report['modules'].append(record)
        record['checks'].append(run([str(compiler), *FLAGS, '-shared', '-o', str(build / (module + '.so')), repo_path(ROOT, module).as_posix()], module + '_production'))
        tests = sorted((repo_path(ROOT, module)).glob('*_test.v'))
        assert tests, (module, 'missing behavior tests')
        for test in tests:
            record['behavior_groups'] += len(re.findall(r'^fn test_\w+\(', test.read_text(), re.M))
            binary = build / (module + '_' + test.stem)
            test_flags = FLAGS + (['-enable-globals'] if '__global' in test.read_text() else [])
            record['checks'].append(run([str(compiler), *test_flags, '-o', str(binary), str(test)], binary.name + '_compile'))
            record['checks'].append(run([str(binary)], binary.name + '_run'))
            if args.sanitizers:
                record['checks'].append(run([str(compiler), *test_flags, '-cflags', '-fsanitize=address,undefined -fno-omit-frame-pointer', '-ldflags', '-fsanitize=address,undefined', '-o', str(binary) + '_asan', str(test)], binary.name + '_asan_compile'))
                record['checks'].append(run([str(binary) + '_asan'], binary.name + '_asan_run'))
        fixtures = sorted((repo_path(ROOT, module) / 'ownership_fixtures').glob('*.v.txt'))
        for fixture in fixtures:
            target = build / (module + '_' + fixture.name.removesuffix('.txt'))
            target.write_bytes(fixture.read_bytes())
            binary = target.with_suffix('')
            positive = 'positive' in fixture.name
            record['checks'].append(run([str(compiler), *FLAGS, '-o', str(binary), str(target)], binary.name + '_compile', reject=not positive))
            if positive:
                record['ownership_positive_controls'] += 1
                record['checks'].append(run([str(binary)], binary.name + '_run'))
            else:
                record['ownership_rejections'] += 1
        if fixtures:
            assert record['ownership_positive_controls'] > 0 and record['ownership_rejections'] > 0
        assert fingerprints == {str(p.relative_to(ROOT)): digest(p) for p in sorted((repo_path(ROOT, module)).rglob('*')) if p.is_file()}, (module, 'sources changed during validation')
        assert record['local_dependency_sha256'] == dependency_fingerprints(module), (module, 'dependencies changed during validation')
        for executable in build.glob(module + '*'):
            if executable.is_file() and executable.suffix not in ['.log', '.json', '.v']:
                executable.unlink()
        record['status'] = 'passed'
        save()
    if not args.module:
        example = ROOT / 'examples/top1000_gaps20/main.v'
        binary = build / 'combined'
        checks = [run([str(compiler), *FLAGS, '-o', str(binary), str(example)], 'combined_compile'), run([str(binary)], 'combined_run')]
        if args.sanitizers:
            checks.append(run([str(compiler), *FLAGS, '-cflags', '-fsanitize=address,undefined -fno-omit-frame-pointer',
                               '-ldflags', '-fsanitize=address,undefined', '-o', str(binary) + '_asan', str(example)], 'combined_asan_compile'))
            checks.append(run([str(binary) + '_asan'], 'combined_asan_run'))
        report['combined'] = dict(status='passed', source_sha256=digest(example), checks=checks)
    for record in report['modules']:
        module = record['module']
        assert record['file_sha256'] == {str(p.relative_to(ROOT)): digest(p) for p in sorted((repo_path(ROOT, module)).rglob('*')) if p.is_file()}, (module, 'sources changed before aggregate completion')
        assert record['local_dependency_sha256'] == dependency_fingerprints(module), (module, 'dependencies changed before aggregate completion')
    assert report['validation_inputs'] == {path: digest(repo_path(ROOT, path)) for path in report['validation_inputs']}, 'validation inputs changed during execution'
    report['status'] = 'passed'
    save()
    print(json.dumps(dict(status=report['status'], modules=len(rows), report=str(output.resolve().relative_to(ROOT))), indent=2))


if __name__ == '__main__':
    main()
