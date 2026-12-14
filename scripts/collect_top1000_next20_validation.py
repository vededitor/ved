#!/usr/bin/env python3
"""Reuse exact current module receipts, then freshly build/run all twenty ports.

No individual behavior or ownership check is inferred from a source audit. A
module must have a passed receipt whose complete module files, mapping, local
production dependencies, compiler, flags, and validator inputs still match.
Multi-module receipts are supported. Native adapters and sanitizer leak coverage
remain separate from the compile/behavior claims recorded here.
"""
from __future__ import annotations

from repository_layout import repo_path
import argparse
import json
import os
from pathlib import Path, PurePosixPath
import re
import subprocess
import time
from collections import defaultdict

from validate_top1000_next20 import (
    ROOT, SELECTION, FLAGS, audit, dependency_fingerprints, digest, local_dependencies,
)

EXAMPLE = ROOT / 'examples/top1000_next20/main.v'
OUTPUT = ROOT / 'translations/validation/top1000_next20_validation.json'
VALIDATOR = ROOT / 'scripts/validate_top1000_next20.py'
OWNERSHIP_ERROR = re.compile(
    r'use of moved value|because it is borrowed|cannot .*borrow|cannot return .*local|outlive|lifetime',
    re.I,
)
MEMORY_ERROR = re.compile(
    r'double string\.free\(\) detected|ERROR: (?:AddressSanitizer|LeakSanitizer)|runtime error:'
)


def fail(message):
    raise RuntimeError(message)


def relative_file(name):
    relative = PurePosixPath(name)
    if relative.is_absolute() or '..' in relative.parts:
        fail(f'Invalid repository-relative input path: {name}')
    return repo_path(ROOT, str(relative))


def file_hashes(directory):
    return {str(path.relative_to(ROOT)): digest(path)
            for path in sorted(directory.rglob('*')) if path.is_file()}


def compiler_identity():
    compiler = Path(os.environ.get('V_COMPILER', ROOT.parent / 'toolchain/v')).resolve()
    source = Path(os.environ.get(
        'V_COMPILER_SOURCE', (compiler.parent / 'vlib').resolve().parent)).resolve()
    version = subprocess.check_output([str(compiler), '-version'], text=True).strip()
    revision = subprocess.check_output(['git', '-C', str(source), 'rev-parse', 'HEAD'], text=True).strip()
    if revision[:7] not in version:
        fail('Compiler executable version does not match its source revision')
    subprocess.run(['git', '-C', str(source), 'diff', '--quiet'], check=True)
    subprocess.run(['git', '-C', str(source), 'diff', '--cached', '--quiet'], check=True)
    return compiler, source, dict(version=version, revision=revision,
        upstream_modified=False, executable_sha256=digest(compiler))


def expected_checks(module):
    labels = {module + '_production': False}
    tests = sorted((repo_path(ROOT, module)).glob('*_test.v'))
    if not tests:
        fail(f'{module}: missing behavior tests')
    behavior_groups = sum(len(re.findall(r'^fn test_\w+\(', test.read_text(), re.M)) for test in tests)
    for test in tests:
        base = module + '_' + test.stem
        labels[base + '_compile'] = False
        labels[base + '_run'] = False
    fixtures = sorted((repo_path(ROOT, module) / 'ownership_fixtures').glob('*.v.txt'))
    positive, negative = 0, 0
    for fixture in fixtures:
        base = module + '_' + fixture.name.removesuffix('.v.txt')
        is_positive = 'positive' in fixture.name
        labels[base + '_compile'] = not is_positive
        if is_positive:
            labels[base + '_run'] = False
            positive += 1
        else:
            negative += 1
    if not positive or not negative or not behavior_groups:
        fail(f'{module}: missing behavior/positive/rejection controls')
    return labels, behavior_groups, positive, negative


def check_receipt(path, selection, rows, audits, identity):
    report = json.loads(path.read_text())
    if report.get('kind') == 'aggregate' or report.get('status') != 'passed':
        fail('not a passed individual-module receipt')
    if report.get('source_revision') != selection['source_revision']:
        fail('source revision differs')
    if report.get('compiler') != identity:
        fail('compiler identity differs')
    if report.get('flags') != FLAGS:
        fail('validator flags differ')
    records = report.get('modules', [])
    if not records or len({record['module'] for record in records}) != len(records):
        fail('empty or duplicate module records')
    if any(record['module'] not in rows for record in records):
        fail('receipt contains a module outside this selection')

    inputs = report.get('validation_inputs', {})
    required = {'scripts/validate_top1000_next20.py', 'v.mod', 'scripts/source_inventory.py',
                'top1000.txt', 'docs/top1000_next20_selection.json'}
    required.update(rows[record['module']]['translation_map'] for record in records)
    if not required <= set(inputs):
        fail('validator input fingerprint set is incomplete')
    for name, expected in inputs.items():
        item = relative_file(name)
        if not item.is_file() or digest(item) != expected:
            fail(f'stale validator input: {name}')

    verified = []
    for record in records:
        module = record['module']
        if record.get('status') != 'passed':
            fail(f'{module}: module record is not passed')
        current_files = file_hashes(repo_path(ROOT, module))
        if not current_files or record.get('file_sha256') != current_files:
            fail(f'{module}: production/test/fixture files differ or are missing')
        current_dependencies = dependency_fingerprints(module)
        if record.get('local_dependency_sha256') != current_dependencies:
            fail(f'{module}: local production dependencies differ')
        for key, value in audits[module].items():
            if record.get(key) != value:
                fail(f'{module}: source audit differs at {key}')
        expected, groups, positives, rejections = expected_checks(module)
        if (record.get('behavior_groups'), record.get('ownership_positive_controls'),
                record.get('ownership_rejections')) != (groups, positives, rejections):
            fail(f'{module}: reported test/control totals differ from current files')
        checks = record.get('checks', [])
        indexed = {check['label']: check for check in checks}
        if len(indexed) != len(checks) or not expected.keys() <= indexed.keys():
            fail(f'{module}: missing or duplicate check records')
        for label, rejection in expected.items():
            check = indexed[label]
            if not re.fullmatch(r'[a-f0-9]{64}', check.get('log_sha256', '')):
                fail(f'{module}: missing log fingerprint for {label}')
            if rejection:
                if not isinstance(check.get('exit_code'), int) or check['exit_code'] == 0 or not OWNERSHIP_ERROR.search(
                        check.get('expected_ownership_diagnostic', '')):
                    fail(f'{module}: rejection lacks an ownership diagnostic: {label}')
            elif check.get('exit_code') != 0:
                fail(f'{module}: unsuccessful check: {label}')
        # Extra sanitizer checks must also be successful; their presence is
        # evidence for that module only, never an all-module sanitizer claim.
        for check in checks:
            if check['label'] not in expected and check.get('exit_code') != 0:
                fail(f'{module}: unsuccessful additional check')
        verified.append(record)
    return report, verified


def collect(paths, selection, rows, audits, identity):
    candidates = defaultdict(list)
    ignored = []
    for path in sorted(set(paths)):
        try:
            report, records = check_receipt(path, selection, rows, audits, identity)
        except (OSError, ValueError, KeyError, TypeError, RuntimeError) as error:
            ignored.append(dict(path=str(path.relative_to(ROOT)), reason=str(error)))
            continue
        for record in records:
            sanitizer_runs = sum(check['label'].endswith('_asan_run') for check in record['checks'])
            candidates[record['module']].append((sanitizer_runs, path.stat().st_mtime_ns,
                str(path), path, record))
    missing = sorted(set(rows) - set(candidates))
    if missing:
        reasons = '\n'.join(f"  {item['path']}: {item['reason']}" for item in ignored)
        fail('No exact passed current receipt for: ' + ', '.join(missing) + '\n' + reasons)
    chosen = []
    receipt_hashes = {}
    for module in rows:
        options = candidates[module]
        # Each candidate has independently matched the current audit and all
        # files. Duplicate receipts may add sanitizer execution, but cannot
        # disagree about function/comment/test/control totals or input bytes.
        _, _, _, path, record = max(options)
        copied = dict(record)
        copied['validation_receipt'] = str(path.relative_to(ROOT))
        copied['validation_receipt_sha256'] = digest(path)
        copied['reused_exact_inputs'] = True
        copied['matching_receipt_count'] = len(options)
        chosen.append(copied)
        receipt_hashes[str(path.relative_to(ROOT))] = digest(path)
    return chosen, receipt_hashes, ignored


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--report', type=Path, action='append', default=[])
    parser.add_argument('--source-root', type=Path, default=ROOT / 'build/upstream_top1000_next20')
    parser.add_argument('--output', type=Path, default=OUTPUT)
    parser.add_argument('--sanitizers', action='store_true')
    parser.add_argument('--check-only', action='store_true', help='Verify receipt coverage without a combined build')
    args = parser.parse_args()
    os.chdir(ROOT)
    selection = json.loads(SELECTION.read_text())
    if selection['requested_source_count'] != 20 or len(selection['modules']) != 20:
        fail('Expected exactly the twenty announced sources')
    rows = {row['module']: row for row in selection['modules']}
    if len(rows) != 20:
        fail('Duplicate selected module')
    for name, row in rows.items():
        mapping = json.loads((repo_path(ROOT, row['translation_map'])).read_text())
        if mapping.get('status') != 'completed':
            fail(f'{name}: translation map is not completed')
    audits = {name: audit(row, selection, args.source_root) for name, row in rows.items()}
    compiler, compiler_source, identity = compiler_identity()
    output = args.output.resolve()
    paths = [path.resolve() for path in args.report] if args.report else list((ROOT / "translations").rglob('top1000_next20_*validation.json'))
    paths = [path for path in paths if path.resolve() != output]
    records, receipts, ignored = collect(paths, selection, rows, audits, identity)
    totals = {key: sum(record[key] for record in records) for key in (
        'production_functions', 'production_comments', 'production_lines', 'behavior_groups',
        'ownership_positive_controls', 'ownership_rejections')}
    if args.check_only:
        print(json.dumps(dict(status='passed', modules=20, totals=totals,
                              receipts=receipts, ignored_receipts=ignored), indent=2))
        return

    imports = {name.rsplit(".", 1)[-1] for name in re.findall(r'^import ([\w.]+)', EXAMPLE.read_text(), re.M)}
    if not set(rows) <= imports:
        fail('Combined example does not import every selected module')
    dependencies = set(rows)
    for module in rows:
        dependencies.update(local_dependencies(module))
    combined_inputs = {str(path.relative_to(ROOT)): digest(path)
        for module in sorted(dependencies) for path in sorted((repo_path(ROOT, module)).glob('*.v'))
        if not path.name.endswith('_test.v')}
    combined_inputs[str(EXAMPLE.relative_to(ROOT))] = digest(EXAMPLE)
    controls = {str(path.relative_to(ROOT)): digest(path) for path in (
        Path(__file__).resolve(), VALIDATOR, ROOT / 'scripts/source_inventory.py', ROOT / 'v.mod',
        ROOT / 'translations/rankings/top1000.txt', SELECTION)}
    controls.update({row['translation_map']: digest(repo_path(ROOT, row['translation_map'])) for row in rows.values()})
    report = dict(kind='aggregate', status='in_progress', source_revision=selection['source_revision'],
        selected_ranks=[row['rank'] for row in selection['modules']], compiler=identity, flags=FLAGS,
        modules=records, totals=totals, validation_receipts=receipts, validation_inputs=controls,
        ignored_receipts=ignored, combined=None,
        scope='Exact current module receipts plus fresh combined execution; typed native adapters remain external.')
    build = ROOT / 'build/top1000_next20_validation/combined_collection'
    (build / 'tmp').mkdir(parents=True, exist_ok=True)
    env = dict(os.environ, TMPDIR=str(build / 'tmp'), V_SKIP_VVMRC='1', VJOBS='1',
               V_C_ERROR_BUG_REPORT_DISABLED='1',
               ASAN_OPTIONS='detect_leaks=0:halt_on_error=1', UBSAN_OPTIONS='halt_on_error=1')
    for key in ['VFLAGS', 'VCFLAGS', 'CFLAGS', 'CPPFLAGS', 'LDFLAGS', 'VTEST_ONLY_FN',
                'V_CHECK_INSTANCES_IN_BUILD', 'V_CHECK_SELECTED_FILES_ONLY', 'V_DIAGNOSTICS_SERVER']:
        env[key] = ''

    def save():
        output.parent.mkdir(parents=True, exist_ok=True)
        output.write_text(json.dumps(report, indent=2) + '\n')

    def run(command, label):
        started = time.monotonic()
        try:
            result = subprocess.run(command, cwd=ROOT, env=env, text=True, capture_output=True, timeout=480)
        except (OSError, subprocess.TimeoutExpired) as error:
            report['status'] = 'failed'
            report['failure'] = dict(label=label, command=command, error=str(error))
            save()
            raise
        text = result.stdout + result.stderr
        log = build / (label + '.log')
        log.write_text(text)
        item = dict(label=label, exit_code=result.returncode,
                    seconds=round(time.monotonic() - started, 3), log_sha256=digest(log))
        if result.returncode != 0 or MEMORY_ERROR.search(text):
            report['status'] = 'failed'
            report['failure'] = dict(label=label, command=command,
                                    exit_code=result.returncode, output=text[-12000:])
            save()
            fail(label + '\n' + text[-12000:])
        print(label + ': passed', flush=True)
        return item

    save()
    binary = build / 'combined'
    checks = [run([str(compiler), *FLAGS, '-o', str(binary), str(EXAMPLE)], 'combined_compile'),
              run([str(binary)], 'combined_run')]
    if args.sanitizers:
        sanitizer_binary = build / 'combined_asan'
        checks.append(run([str(compiler), *FLAGS, '-cflags', '-fsanitize=address,undefined -fno-omit-frame-pointer',
            '-ldflags', '-fsanitize=address,undefined', '-o', str(sanitizer_binary), str(EXAMPLE)], 'combined_asan_compile'))
        checks.append(run([str(sanitizer_binary)], 'combined_asan_run'))
    # Repeat only fingerprint checks, not module tests. No file or receipt may
    # change during the combined build or its normal/sanitizer execution.
    for module in records:
        name = module['module']
        if file_hashes(repo_path(ROOT, name)) != module['file_sha256']:
            fail(f'{name}: files changed during combined validation')
        if dependency_fingerprints(name) != module['local_dependency_sha256']:
            fail(f'{name}: dependencies changed during combined validation')
    for collection in [combined_inputs, controls, receipts]:
        for name, expected in collection.items():
            if digest(relative_file(name)) != expected:
                fail(f'Input changed during combined validation: {name}')
    current_production = {str(path.relative_to(ROOT)): digest(path)
        for module in sorted(dependencies) for path in sorted((repo_path(ROOT, module)).glob('*.v'))
        if not path.name.endswith('_test.v')}
    current_production[str(EXAMPLE.relative_to(ROOT))] = digest(EXAMPLE)
    if current_production != combined_inputs:
        fail('Combined production dependency closure changed during validation')
    if compiler_identity()[2] != identity:
        fail('Compiler changed during combined validation')
    report['combined'] = dict(status='passed', modules=sorted(rows),
        production_dependencies=sorted(dependencies - set(rows)), file_sha256=combined_inputs,
        checks=checks, sanitizer_leak_detection=False if args.sanitizers else None)
    report['status'] = 'passed'
    save()
    for executable in [binary, build / 'combined_asan']:
        if executable.exists():
            executable.unlink()
    print(json.dumps(dict(status='passed', modules=20, totals=totals,
                          output=str(output.relative_to(ROOT))), indent=2))


if __name__ == '__main__':
    main()
