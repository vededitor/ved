#!/usr/bin/env python3
"""Verify frozen module receipts and freshly build/run the twenty-module example.

Completed per-module tests remain distinct from this fresh integration run.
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
from audit_top800_after400_batch6 import audit
from validate_top800_after400_batch6 import FLAGS, NORMALIZED_EMPTY, selection_identity
from verify_top800_after400_batch6_selection import prove

ROOT = Path(__file__).resolve().parents[1]
EXAMPLE = 'examples/top800_after400_batch6/main.v'
SELECTION = 'docs/top800_after400_batch6_selection.json'
SELECTION_PROOF = 'docs/top800_after400_batch6_selection_proof.json'
BASE_INPUTS = ['scripts/validate_top800_after400_batch6.py',
               'scripts/audit_top800_after400_batch6.py',
               'scripts/source_inventory.py', 'top800.txt']


def digest(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()


def project_path(name):
    path = (repo_path(ROOT, name)).resolve()
    assert not Path(name).is_absolute() and path.is_relative_to(ROOT), name
    return path


def fingerprints(module):
    return {str(p.relative_to(ROOT)): digest(p)
            for p in sorted(project_path(module).rglob('*')) if p.is_file()}


def local_dependencies(module):
    pending, found = [module], set()
    while pending:
        name = pending.pop()
        if name in found:
            continue
        found.add(name)
        for source in project_path(name).glob('*.v'):
            for imported in re.findall(r'^import ([a-zA-Z_][\w.]*)', source.read_text(), re.M):
                candidate = imported.replace('.', '/')
                if (repo_path(ROOT, candidate)).is_dir():
                    pending.append(candidate)
    return sorted(found - {module})


def main():
    if not __debug__:
        raise RuntimeError('Finalization requires Python assertions; disable -O/PYTHONOPTIMIZE.')
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('source_root', type=Path)
    parser.add_argument('--output', type=Path,
                        default=ROOT / 'translations/validation/top800_after400_batch6_validation.json')
    args = parser.parse_args()
    os.chdir(ROOT)
    started = time.monotonic()
    build = ROOT / 'build/top800_after400_batch6_finalization'
    build.mkdir(parents=True, exist_ok=True)
    (build / 'tmp').mkdir(exist_ok=True)
    env = os.environ.copy()
    for name in NORMALIZED_EMPTY:
        env[name] = ''
    env.update(TMPDIR=str(build / 'tmp'), V_SKIP_VVMRC='1', ASAN_OPTIONS='detect_leaks=0',
               UBSAN_OPTIONS='halt_on_error=1:print_stacktrace=1')
    normalized = {name: env[name] for name in
                  [*NORMALIZED_EMPTY, 'V_SKIP_VVMRC', 'ASAN_OPTIONS', 'UBSAN_OPTIONS']}
    configured = env.get('V_COMPILER')
    assert configured, 'Set V_COMPILER to the unmodified upstream v_ownership executable'
    compiler = Path(configured).resolve()
    assert compiler.name == 'v_ownership' and compiler.is_file()
    compiler_hash = digest(compiler)
    revision = subprocess.check_output(['git', '-C', str(compiler.parent), 'rev-parse', 'HEAD'], text=True).strip()
    launcher_version = subprocess.check_output([str(compiler.parent / 'v'), '-version'], env=env, text=True).strip()
    for extra in [[], ['--cached']]:
        subprocess.run(['git', '-C', str(compiler.parent), 'diff', *extra, '--quiet'], check=True)
    probe = build / 'compiler_identity.v'
    probe.write_text('module main\nfn main() { println(@VCURRENTHASH)\nprintln(@VHASH) }\n')
    probe_program = build / 'compiler_identity'
    subprocess.run([str(compiler), '-ownership', '-cc', 'gcc', '-gc', 'none',
                    '-o', str(probe_program), str(probe)], env=env, check=True)
    embedded, bootstrap = subprocess.check_output([str(probe_program)], env=env, text=True).splitlines()
    assert embedded and revision.startswith(embedded) and revision[:7] in launcher_version

    selection = json.loads((repo_path(ROOT, SELECTION)).read_text())
    assert selection['status'] == 'completed'
    assert selection['completed_source_count'] == selection['requested_source_count'] == 20
    identity = selection_identity()
    selection_proof = json.loads((repo_path(ROOT, SELECTION_PROOF)).read_text())
    assert selection_proof == prove(), 'historical selection proof changed or is stale'
    source_audit = audit(args.source_root.resolve(), set())
    audits = {row['module']: row for row in source_audit['modules']}
    report = dict(status='in_progress',
                  execution_model='verified_completed_module_gates_and_fresh_combined_execution',
                  source_revision=source_audit['source_revision'], selection_identity=identity,
                  selection_eligibility=dict(status='passed', file=SELECTION_PROOF,
                      baseline=selection_proof['inspected_repository'],
                      checked_file_counts=selection_proof['checked_file_counts']),
                  source_audit=source_audit, flags=FLAGS, normalized_environment=normalized,
                  sanitizers=dict(enabled=True, leak_detection=False), modules=[],
                  module_receipts=[], fingerprints={}, validation_input_fingerprints={})
    scope_files = {}
    inputs = [*BASE_INPUTS, SELECTION, SELECTION_PROOF, EXAMPLE, 'v.mod',
              'scripts/verify_top800_after400_batch6_selection.py',
              'scripts/audit_top400_coverage.py',
              'scripts/record_top800_after400_batch6.py',
              'scripts/finalize_top800_after400_batch6.py',
              'scripts/verify_top800_after400_batch6_publication.py']

    for selected in selection['modules']:
        module = selected['module']
        assert selected['status'] == 'completed'
        receipt_path = selected['validation_receipt']
        receipt = json.loads(project_path(receipt_path).read_text())
        assert receipt['status'] == 'passed'
        assert receipt['execution_model'] == 'completed_module_gate'
        assert receipt['source_revision'] == source_audit['source_revision']
        assert receipt['source_audit'] == audits[module]
        assert receipt['flags'] == FLAGS and receipt['normalized_environment'] == normalized
        compiler_info = receipt['compiler']
        assert compiler_info['upstream_modified'] is False
        assert compiler_info['entrypoint'] == 'v_ownership'
        assert compiler_info['revision'] == revision
        assert compiler_info['launcher_version'] == launcher_version
        assert compiler_info['embedded_revision'] == embedded
        assert compiler_info['bootstrap_revision'] == bootstrap
        assert compiler_info['executable_sha256'] == compiler_info['ownership_executable_sha256'] == compiler_hash
        if 'compiler' in report:
            assert report['compiler'] == compiler_info
        else:
            report['compiler'] = compiler_info
        expected_inputs = {*BASE_INPUTS, f'docs/{module}_translation.json'}
        assert set(receipt['validation_input_fingerprints']) == expected_inputs
        for path, expected in receipt['validation_input_fingerprints'].items():
            assert digest(project_path(path)) == expected, (module, 'changed validation input', path)
        inputs.extend([receipt_path, f'docs/{module}_translation.json', f'docs/{module}_adapters.md'])
        actual = fingerprints(module)
        assert actual == receipt['fingerprints'], (module, 'changed module file set or bytes')
        scope_files[module] = actual
        row = receipt['module']
        assert row['module'] == module and row['production_compile'] == 'passed'
        assert row['test_flags'] == FLAGS
        tests = {str(p.relative_to(ROOT)) for p in (repo_path(ROOT, module)).glob('*_test.v')}
        assert {test['file'] for test in row['tests']} == tests
        for test in row['tests']:
            assert test['compile'] == test['run'] == test['asan_ubsan'] == 'passed'
            count = len(re.findall(r'^fn test_\w+\(', project_path(test['file']).read_text(), re.M))
            assert test['behavior_groups'] == count and count > 0
        assert row['behavior_groups'] == sum(t['behavior_groups'] for t in row['tests'])
        fixtures = {str(p.relative_to(ROOT)) for p in (repo_path(ROOT, module) / 'ownership_fixtures').glob('*.v.txt')}
        negatives = row['ownership_rejections']
        positives = row['ownership_positive_controls']
        assert {t['fixture'] for t in [*negatives, *positives]} == fixtures
        assert len(negatives) >= 1 and positives
        assert all(t['passed'] for t in negatives)
        assert all(t['passed'] and t['asan_ubsan'] == 'passed' for t in positives)
        dependencies = row['local_dependency_fingerprints']
        assert sorted(dependencies) == local_dependencies(module)
        for dependency, expected in dependencies.items():
            assert fingerprints(dependency) == expected, (module, 'changed dependency', dependency)
            assert dependency not in scope_files or scope_files[dependency] == expected
            scope_files[dependency] = expected
        report['modules'].append(row)
        report['module_receipts'].append(dict(module=module, file=receipt_path,
                                               sha256=digest(project_path(receipt_path))))
    for files in scope_files.values():
        report['fingerprints'].update(files)
    input_hashes = {path: digest(project_path(path)) for path in sorted(set(inputs))}
    report['validation_input_fingerprints'] = input_hashes

    def save():
        args.output.parent.mkdir(parents=True, exist_ok=True)
        args.output.write_text(json.dumps(report, indent=2) + '\n')

    def run(command, label):
        print(label, flush=True)
        result = subprocess.run(command, cwd=ROOT, env=env, capture_output=True, text=True)
        output = result.stdout + result.stderr
        (build / (label + '.log')).write_text(output)
        diagnostic = re.search(r'double string\.free\(\) detected|ERROR: (?:AddressSanitizer|LeakSanitizer)|runtime error:|(?m:^.*: fn test_[^\n]*\n\s*assert )', output)
        if result.returncode or diagnostic:
            report.update(status='failed', failure=dict(label=label, command=command,
                          exit_code=result.returncode, output=output[-6000:]))
            save()
            raise RuntimeError(label + '\n' + output[-6000:])
        return dict(command=command, exit_code=result.returncode,
                    output_sha256=hashlib.sha256(output.encode()).hexdigest())

    executable = build / 'combined'
    combined = dict(file=EXAMPLE, execution_model='fresh_execution', commands=[])
    combined['commands'].append(run([str(compiler), *FLAGS, '-o', str(executable), EXAMPLE], 'combined_compile'))
    combined['compile'] = 'passed'
    combined['commands'].append(run([str(executable)], 'combined_run'))
    combined['run'] = 'passed'
    executable.unlink()
    sanitized = build / 'combined_sanitized'
    combined['commands'].append(run([str(compiler), *FLAGS, '-cflags',
        '-fsanitize=address,undefined -fno-omit-frame-pointer', '-ldflags',
        '-fsanitize=address,undefined', '-o', str(sanitized), EXAMPLE], 'combined_sanitizers_compile'))
    combined['commands'].append(run([str(sanitized)], 'combined_sanitizers_run'))
    combined['asan_ubsan'] = 'passed'
    sanitized.unlink()
    report['combined'] = combined
    assert input_hashes == {path: digest(project_path(path)) for path in input_hashes}, 'integration inputs changed'
    assert scope_files == {name: fingerprints(name) for name in scope_files}, 'sources changed during integration'
    assert identity == selection_identity()
    assert digest(compiler) == compiler_hash, 'compiler changed during integration'
    assert revision == subprocess.check_output(['git', '-C', str(compiler.parent), 'rev-parse', 'HEAD'], text=True).strip()
    for extra in [[], ['--cached']]:
        subprocess.run(['git', '-C', str(compiler.parent), 'diff', *extra, '--quiet'], check=True)
    report.update(status='passed', behavior_groups=sum(row['behavior_groups'] for row in report['modules']),
                  ownership_rejections=sum(len(row['ownership_rejections']) for row in report['modules']),
                  ownership_positive_controls=sum(len(row['ownership_positive_controls']) for row in report['modules']),
                  production_lines=sum(row['production_lines'] for row in selection['modules']),
                  elapsed_seconds=round(time.monotonic() - started, 3))
    save()
    print(json.dumps({key: report[key] for key in ['status', 'execution_model', 'behavior_groups',
          'ownership_rejections', 'ownership_positive_controls', 'elapsed_seconds']}, indent=2))


if __name__ == '__main__':
    main()
