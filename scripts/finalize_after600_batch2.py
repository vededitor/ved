#!/usr/bin/env python3
"""Verify frozen module receipts and run the three-port integration example.

This reports completed available scope separately from the requested twenty
sources. It never converts an unavailable or reserved source into completion.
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

from audit_after600_batch2 import audit
from validate_after600_batch2 import FLAGS, NORMALIZED_EMPTY
from verify_after600_batch2_selection import prove

ROOT = Path(__file__).resolve().parents[1]


def digest(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()


def module_files(name):
    return {str(path.relative_to(ROOT)): digest(path)
            for path in sorted((repo_path(ROOT, name)).rglob('*')) if path.is_file()}


def main():
    if not __debug__:
        raise RuntimeError('Finalization requires Python assertions.')
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('source_root', type=Path)
    parser.add_argument('--output', type=Path, default=ROOT / 'translations/validation/after600_batch2_validation.json')
    args = parser.parse_args()
    os.chdir(ROOT)
    manifest_path = ROOT / 'translations/reports/after600_batch2_selection.json'
    manifest = json.loads(manifest_path.read_text())
    proof = prove()
    assert manifest['completed_source_count'] == manifest['selected_source_count']
    assert manifest['selected_source_count'] == proof['eligible_source_count']
    assert all(row['status'] == 'completed' for row in manifest['modules'])
    source_audit = audit(args.source_root.resolve(), set())

    compiler = ROOT / 'build/toolchain/v/v'
    revision = subprocess.check_output(['git', '-C', str(compiler.parent), 'rev-parse', 'HEAD'], text=True).strip()
    executable_hash = digest(compiler)
    subprocess.run(['git', '-C', str(compiler.parent), 'diff', '--quiet'], check=True)
    subprocess.run(['git', '-C', str(compiler.parent), 'diff', '--cached', '--quiet'], check=True)
    receipts, source_fingerprints, input_fingerprints = [], {}, {}
    compiler_identity = None
    behavior_groups = ownership_rejections = positive_controls = 0

    for selected in manifest['modules']:
        path = repo_path(ROOT, selected['validation_receipt'])
        receipt = json.loads(path.read_text())
        assert receipt['status'] == 'passed', selected['module']
        assert receipt['flags'] == FLAGS
        assert receipt['source_revision'] == manifest['source_revision']
        identity = receipt['compiler']
        assert identity['revision'] == revision
        assert identity['executable_sha256'] == executable_hash
        assert identity['ownership_executable_sha256'] == executable_hash
        assert identity['upstream_modified'] is False
        if compiler_identity is None:
            compiler_identity = identity
        else:
            assert compiler_identity == identity, 'Module receipts use different compilers.'
        row = receipt['module']
        assert row['module'] == selected['module']
        assert row['production_compile'] == 'passed'
        assert all(test['compile'] == test['run'] == test.get('asan_ubsan') == 'passed'
                   for test in row['tests'])
        assert row['ownership_rejections'] and all(test['passed'] for test in row['ownership_rejections'])
        assert row['ownership_positive_controls'] and all(
            test['passed'] and test.get('asan_ubsan') == 'passed' for test in row['ownership_positive_controls'])
        current = module_files(row['module'])
        assert receipt['fingerprints'] == current, (row['module'], 'Source files changed after validation.')
        source_fingerprints.update(current)
        for name, expected in row['local_dependency_fingerprints'].items():
            assert expected == module_files(name), (name, 'Dependency changed after validation.')
            source_fingerprints.update(expected)
        for name, expected in receipt['validation_input_fingerprints'].items():
            assert digest(repo_path(ROOT, name)) == expected, (name, 'Validation input changed.')
            input_fingerprints[name] = expected
        behavior_groups += row['behavior_groups']
        ownership_rejections += len(row['ownership_rejections'])
        positive_controls += len(row['ownership_positive_controls'])
        receipts.append(dict(module=row['module'], file=selected['validation_receipt'],
                             sha256=digest(path), behavior_groups=row['behavior_groups']))

    build = ROOT / 'build/after600_batch2/integration'
    build.mkdir(parents=True, exist_ok=True)
    env = os.environ.copy()
    for name in NORMALIZED_EMPTY:
        env[name] = ''
    env.update(TMPDIR=str(build / 'tmp'), VTMP=str(build / 'tmp'),
               VMODULES=str(ROOT / 'build/vmodules'), VJOBS='2', V_SKIP_VVMRC='1',
               ASAN_OPTIONS='detect_leaks=0', UBSAN_OPTIONS='halt_on_error=1:print_stacktrace=1')
    Path(env['TMPDIR']).mkdir(parents=True, exist_ok=True)
    example = ROOT / 'examples/after600_batch2/main.v'
    example_hash = digest(example)
    manifest_hash = digest(manifest_path)
    report = dict(status='in_progress', source_revision=manifest['source_revision'],
                  selection_baseline=manifest['selection_baseline'], compiler=compiler_identity,
                  flags=FLAGS, source_audit=source_audit, module_receipts=receipts,
                  behavior_groups=behavior_groups, ownership_rejections=ownership_rejections,
                  ownership_positive_controls=positive_controls,
                  request_completion=dict(requested=20, completed=len(receipts),
                      additional_sources_needed=20-len(receipts),
                      reason='Three unclaimed sources completed in ranks601–800; the authorized seventeen-source continuation is tracked separately.', continuation_manifest=manifest.get('continuation_manifest')),
                  combined=dict(file=str(example.relative_to(ROOT)), sha256=example_hash),
                  sanitizers=dict(enabled=True, leak_detection=False),
                  fingerprints=source_fingerprints, validation_input_fingerprints=input_fingerprints)

    def save():
        args.output.parent.mkdir(parents=True, exist_ok=True)
        args.output.write_text(json.dumps(report, indent=2) + '\n')

    def run(command, label):
        print(label, flush=True)
        result = subprocess.run(command, cwd=ROOT, env=env, text=True, capture_output=True)
        output = result.stdout + result.stderr
        (build / (label + '.log')).write_text(output)
        diagnostic = re.search(r'double string\.free\(\) detected|ERROR: (?:AddressSanitizer|LeakSanitizer)|runtime error:', output)
        if result.returncode != 0 or diagnostic:
            report['status'] = 'failed'
            report['failure'] = dict(label=label, command=command, exit_code=result.returncode,
                                     output=output[-6000:])
            save()
            raise RuntimeError(label + '\n' + output[-6000:])

    for sanitized in (False, True):
        label = 'combined_sanitized' if sanitized else 'combined'
        executable = build / label
        extra = ['-cflags', '-fsanitize=address,undefined -fno-omit-frame-pointer -fno-pie',
                 '-ldflags', '-fsanitize=address,undefined -no-pie'] if sanitized else []
        run([str(compiler), *FLAGS, *extra, '-o', str(executable), str(example)], label + '_compile')
        run([str(executable)], label + '_run')
        report['combined']['asan_ubsan' if sanitized else 'normal'] = 'passed'
    assert digest(example) == example_hash
    assert digest(manifest_path) == manifest_hash
    assert digest(compiler) == executable_hash
    assert all(digest(repo_path(ROOT, path)) == expected for path, expected in source_fingerprints.items())
    assert all(digest(repo_path(ROOT, path)) == expected for path, expected in input_fingerprints.items())
    assert all(digest(repo_path(ROOT, row['file'])) == row['sha256'] for row in receipts)
    report['status'] = 'passed'
    report['selection_manifest_sha256'] = manifest_hash
    report['finalizer_sha256'] = digest(__file__)
    save()
    print(json.dumps({key: report[key] for key in (
        'status', 'request_completion', 'behavior_groups', 'ownership_rejections', 'ownership_positive_controls', 'combined')}, indent=2))


if __name__ == '__main__':
    main()
