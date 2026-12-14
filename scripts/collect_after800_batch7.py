#!/usr/bin/env python3
"""Compose exact-current module receipts and execute the combined ownership gate.

Every module was already compiled and executed separately; selected resource
modules also ran with sanitizers. This gate rechecks all source/dependency/input
fingerprints before reusing those results, then freshly compiles and runs all
twenty imports together. It never
turns an outdated or partial receipt into a successful result.
"""
from repository_layout import repo_path
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import time

from validate_after800_batch7 import FLAGS, ROOT, audit, dependency_fingerprints, digest
from source_inventory import inventory


def main():
    selection_path = ROOT / 'translations/reports/after800_batch7_selection.json'
    selection = json.loads(selection_path.read_text())
    assert len(selection['modules']) == 20
    assert all(r['status'] == 'completed' for r in selection['modules'])
    source_root = ROOT / 'build/upstream_after800_batch7'
    compiler = Path(os.environ.get('V_COMPILER', ROOT / 'build/toolchain/v/v')).resolve()
    version = subprocess.check_output([str(compiler), '-version'], text=True).strip()
    revision = subprocess.check_output(['git', '-C', str(compiler.parent), 'rev-parse', 'HEAD'], text=True).strip()
    assert revision[:7] in version
    subprocess.run(['git', '-C', str(compiler.parent), 'diff', '--quiet'], check=True)
    subprocess.run(['git', '-C', str(compiler.parent), 'diff', '--cached', '--quiet'], check=True)
    compiler_record = dict(version=version, revision=revision, upstream_modified=False,
                           executable_sha256=digest(compiler))
    module_records = []
    inputs = {}
    receipts = {}
    for row in selection['modules']:
        receipt_path = repo_path(ROOT, row['validation'])
        receipt = json.loads(receipt_path.read_text())
        assert receipt['status'] == 'passed', receipt_path
        assert receipt['compiler'] == compiler_record, (receipt_path, 'different compiler')
        assert receipt['flags'] == FLAGS and receipt['sanitizer_leak_detection'] in (False, None)
        matching = [m for m in receipt['modules'] if m['module'] == row['module']]
        assert len(matching) == 1
        record = matching[0]
        assert record['status'] == 'passed'
        assert record['behavior_groups'] > 0
        assert record['ownership_positive_controls'] > 0 and record['ownership_rejections'] > 0
        for check in record['checks']:
            if 'expected_ownership_diagnostic' in check:
                assert check['exit_code'] != 0 and check['expected_ownership_diagnostic']
            else:
                assert check['exit_code'] == 0
        mapping = json.loads((repo_path(ROOT, row['translation_map'])).read_text())
        assert mapping['production_ranges'] == row['production_ranges'], row['module']
        source_inventory = inventory(source_root / row['source_path'], **selection['source_inventory_options'])
        actual_ranges = [[part['start_line'], part['end_line']]
                         for part in source_inventory['production_sections']]
        assert row['production_ranges'] == actual_ranges, (row['module'], 'production ranges differ from source')
        current_audit = audit(row, selection, source_root)
        assert all(record[key] == value for key, value in current_audit.items())
        current_files = {str(p.relative_to(ROOT)): digest(p)
                         for p in sorted((repo_path(ROOT, row['module'])).rglob('*')) if p.is_file()}
        assert record['file_sha256'] == current_files, (row['module'], 'module changed after tests')
        assert record['local_dependency_sha256'] == dependency_fingerprints(row['module']), (row['module'], 'dependency changed after tests')
        for path, expected in receipt['validation_inputs'].items():
            assert digest(repo_path(ROOT, path)) == expected, (path, 'validation input changed')
            if path in inputs:
                assert inputs[path] == expected
            inputs[path] = expected
        receipts[row['validation']] = digest(receipt_path)
        module_records.append(record)
    for path in [Path(__file__).resolve(), selection_path,
                 ROOT / 'scripts/assemble_after800_batch7_example.py',
                 ROOT / 'scripts/verify_after800_batch7_publication.py',
                 ROOT / 'translations/validation/after800_batch7_selection_proof.json']:
        inputs[str(path.relative_to(ROOT))] = digest(path)
    for path, expected in receipts.items():
        inputs[path] = expected
    example = ROOT / 'examples/after800_batch7/main.v'
    example_hash = digest(example)
    build = ROOT / 'build/after800_batch7_combined'
    (build / 'tmp').mkdir(parents=True, exist_ok=True)
    env = dict(os.environ, TMPDIR=str(build / 'tmp'), V_SKIP_VVMRC='1',
               ASAN_OPTIONS='detect_leaks=0:halt_on_error=1', UBSAN_OPTIONS='halt_on_error=1')
    for key in ['VFLAGS', 'VCFLAGS', 'CFLAGS', 'CPPFLAGS', 'LDFLAGS', 'VTEST_ONLY_FN',
                'V_CHECK_INSTANCES_IN_BUILD', 'V_CHECK_SELECTED_FILES_ONLY', 'V_DIAGNOSTICS_SERVER']:
        env[key] = ''
    output = ROOT / 'translations/validation/after800_batch7_validation.json'
    report = dict(status='in_progress', source_revision=selection['source_revision'],
        compiler=compiler_record, flags=FLAGS, sanitizer_leak_detection=False,
        module_validation_mode='Exact-current independently executed module receipts; complete hashes rechecked before and after the fresh combined build/run.',
        module_receipts=receipts, modules=module_records, combined=None, validation_inputs=inputs,
        sanitizer_behavior_modules=[r['module'] for r in module_records
            if any(c['label'].endswith('_asan_run') for c in r['checks'])])

    def save():
        output.write_text(json.dumps(report, indent=2) + '\n')

    def run(command, label):
        started = time.monotonic()
        result = subprocess.run(command, cwd=ROOT, env=env, text=True, capture_output=True)
        log = result.stdout + result.stderr
        (build / (label + '.log')).write_text(log)
        bad_memory = re.search(r'double string\.free\(\) detected|ERROR: (?:AddressSanitizer|LeakSanitizer)|runtime error:', log)
        if result.returncode != 0 or bad_memory:
            report['status'] = 'failed'
            report['failure'] = dict(label=label, command=command, exit_code=result.returncode, output=log[-8000:])
            save()
            raise RuntimeError(label + '\n' + log[-8000:])
        print(label + ': passed', flush=True)
        return dict(label=label, exit_code=result.returncode, seconds=round(time.monotonic() - started, 3),
                    log_sha256=hashlib.sha256(log.encode()).hexdigest())

    save()
    binary = build / 'combined'
    checks = [run([str(compiler), *FLAGS, '-o', str(binary), str(example)], 'combined_compile'),
              run([str(binary)], 'combined_run')]
    checks.append(run([str(compiler), *FLAGS, '-cflags', '-fsanitize=address,undefined -fno-omit-frame-pointer',
        '-ldflags', '-fsanitize=address,undefined', '-o', str(binary) + '_asan', str(example)], 'combined_asan_compile'))
    checks.append(run([str(binary) + '_asan'], 'combined_asan_run'))
    assert digest(example) == example_hash
    assert digest(compiler) == compiler_record['executable_sha256']
    for record in module_records:
        module = record['module']
        current = {str(p.relative_to(ROOT)): digest(p) for p in sorted((repo_path(ROOT, module)).rglob('*')) if p.is_file()}
        assert record['file_sha256'] == current, (module, 'module changed during combined validation')
        assert record['local_dependency_sha256'] == dependency_fingerprints(module), (module, 'dependency changed during combined validation')
    assert inputs == {path: digest(repo_path(ROOT, path)) for path in inputs}, 'inputs changed during combined validation'
    report['combined'] = dict(status='passed', source_sha256=example_hash, checks=checks)
    report['status'] = 'passed'
    save()
    print(json.dumps(dict(status='passed', modules=20,
        behavior_groups=sum(r['behavior_groups'] for r in module_records),
        positive_controls=sum(r['ownership_positive_controls'] for r in module_records),
        expected_rejections=sum(r['ownership_rejections'] for r in module_records)), indent=2))


if __name__ == '__main__':
    main()
