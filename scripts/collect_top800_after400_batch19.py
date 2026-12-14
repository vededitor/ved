#!/usr/bin/env python3
"""Verify current sanitized module gates, then freshly run the combined example.

This verifies the committed per-module receipts without claiming a fresh run
of each module test. It freshly audits source coverage and runs all modules
together through their public APIs.
Every selected module, dependency and validation input must still match its
gate, and all gates must identify the same unmodified ownership compiler.
"""
from repository_layout import in_module, repo_path
from pathlib import Path
import argparse
import copy
import hashlib
import json
import os
import re
import subprocess
import time
from audit_top800_after400_batch19 import audit
from validate_top800_after400_batch19 import FLAGS, NORMALIZED_EMPTY, selection_identity

ROOT = Path(__file__).resolve().parents[1]


def digest(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()


def fingerprints(module):
    return {str(p.relative_to(ROOT)): digest(p)
            for p in sorted((repo_path(ROOT, module)).rglob('*')) if p.is_file()}


def dependencies(module):
    pending, found = [module], set()
    while pending:
        name = pending.pop()
        if name in found:
            continue
        found.add(name)
        for source in (repo_path(ROOT, name)).glob('*.v'):
            for imported in re.findall(r'^import ([a-zA-Z_][\w.]*)', source.read_text(), re.M):
                candidate = imported.replace('.', '/')
                if (repo_path(ROOT, candidate)).is_dir():
                    pending.append(candidate)
    return found - {module}


def main():
    if not __debug__:
        raise RuntimeError('Gate collection requires Python assertions')
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('source_root', type=Path)
    parser.add_argument('--output', type=Path, required=True)
    args = parser.parse_args()
    os.chdir(ROOT)
    started = time.monotonic()
    selection = selection_identity()
    names = [row['module'] for row in selection['modules']]
    manifest = json.loads((ROOT / 'translations/reports/top800_after400_batch19_selection.json').read_text())
    assert manifest['completed_source_count'] == manifest['selected_source_count'] == len(names)
    gates = {}
    for selected in manifest['modules']:
        assert selected['status'] == 'completed'
        path = Path(selected['validation_receipt'])
        gate_bytes = (repo_path(ROOT, path)).read_bytes()
        gate = json.loads(gate_bytes)
        gate_hash = hashlib.sha256(gate_bytes).hexdigest()
        assert gate['status'] == 'passed', (str(path), 'unfinished or failed gate')
        assert gate['sanitizers'] == dict(enabled=True, leak_detection=False)
        row = gate['module']
        assert all(row[key] == selected[key] for key in ['rank', 'module', 'source_path', 'source_blob'])
        assert selected['production_function_count'] == row['production_functions']
        assert selected['production_comment_count'] == row['production_comment_tokens']
        gates[row['module']] = (row, gate, path, gate_hash)
    assert set(gates) == set(names), ('incomplete or unexpected module set', set(gates) ^ set(names))
    compiler = Path(os.environ['V_COMPILER']).resolve()
    assert compiler.name in {'v', 'v_ownership'}
    compiler_identity = gates[names[0]][1]['compiler']
    compiler_hash = digest(compiler)
    revision = subprocess.check_output(['git', '-C', str(compiler.parent), 'rev-parse', 'HEAD'], text=True).strip()
    assert compiler_identity['revision'] == revision
    assert compiler_identity['upstream_modified'] is False
    assert compiler_identity['entrypoint'] == compiler.name
    assert compiler.name != 'v' or not (compiler.parent / 'v_ownership').exists()
    assert compiler_identity['executable_sha256'] == compiler_hash
    assert compiler_identity['ownership_executable_sha256'] == compiler_hash
    for extra in [[], ['--cached']]:
        subprocess.run(['git', '-C', str(compiler.parent), 'diff', *extra, '--quiet'], check=True)
    inputs, sources, all_scopes, rows, evidence = {}, {}, {}, [], []
    for module in names:
        row, gate, path, gate_hash = gates[module]
        assert gate['compiler'] == compiler_identity, (module, 'compiler identity differs')
        assert gate['flags'] == FLAGS
        assert row['test_flags'] == FLAGS
        assert gate['execution_model'] == 'verified_completed_module_gate'
        assert gate['source_revision'] == selection['source_revision']
        assert gate['source_audit']['passed']
        required_inputs = {'scripts/validate_top800_after400_batch19.py',
            'scripts/audit_top800_after400_batch19.py', 'scripts/source_inventory.py',
            'top800.txt', f'docs/{module}_translation.json'}
        assert required_inputs <= set(gate['validation_input_fingerprints'])
        assert row['production_compile'] == 'passed'
        assert row['tests'] and all(t['compile'] == t['run'] == t['asan_ubsan'] == 'passed' for t in row['tests'])
        assert row['ownership_rejections'] and all(t['passed'] for t in row['ownership_rejections'])
        assert row['ownership_positive_controls'] and all(t['passed'] and t['asan_ubsan'] == 'passed' for t in row['ownership_positive_controls'])
        assert {t['file'] for t in row['tests']} == {str(p.relative_to(ROOT)) for p in (repo_path(ROOT, module)).glob('*_test.v')}
        for test in row['tests']:
            assert test['behavior_groups'] == len(re.findall(r'^fn test_\w+\(', (repo_path(ROOT, test['file'])).read_text(), re.M)) > 0
        fixtures = list((repo_path(ROOT, module) / 'ownership_fixtures').glob('*.v.txt'))
        assert {t['fixture'] for t in row['ownership_rejections']} == {str(p.relative_to(ROOT)) for p in fixtures if 'positive' not in p.name}
        assert {t['fixture'] for t in row['ownership_positive_controls']} == {str(p.relative_to(ROOT)) for p in fixtures if 'positive' in p.name}
        assert row['behavior_groups'] == sum(t['behavior_groups'] for t in row['tests'])
        expected = {p: h for p, h in gate['fingerprints'].items() if in_module(p, module)}
        assert expected == fingerprints(module), (module, 'module changed after validation')
        sources.update(expected)
        assert module not in all_scopes or all_scopes[module] == expected
        all_scopes[module] = expected
        assert dependencies(module) == set(row['local_dependency_fingerprints'])
        for name, hashes in row['local_dependency_fingerprints'].items():
            assert hashes == fingerprints(name), (module, name, 'dependency changed')
            assert name not in all_scopes or all_scopes[name] == hashes
            all_scopes[name] = hashes
        for name, value in gate['validation_input_fingerprints'].items():
            if name.startswith('docs/') and name != f'docs/{module}_translation.json':
                continue
            assert value == digest(repo_path(ROOT, name)), (module, name, 'validation input changed')
            assert name not in inputs or inputs[name] == value
            inputs[name] = value
        rows.append(copy.deepcopy(row))
        evidence.append(dict(module=module, gate=str(path), gate_sha256=gate_hash,
                             execution_model=gate['execution_model']))

    example = ROOT / 'examples/top800_after400_batch19/main.v'
    example_imports = {name.rsplit(".", 1)[-1] for name in re.findall(r'^import ([a-zA-Z_][\w.]*)', example.read_text(), re.M)}
    assert set(names) <= example_imports, ('combined example omits selected modules', set(names) - example_imports)
    inputs[str(example.relative_to(ROOT))] = digest(example)
    inputs[str(Path(__file__).resolve().relative_to(ROOT))] = digest(__file__)
    source_audit = audit(args.source_root.resolve(), set())
    assert source_audit['passed']
    for audited in source_audit['modules']:
        row = gates[audited['module']][0]
        assert all(row[key] == value for key, value in audited.items())
    proof_name = 'docs/top800_after400_batch19_selection_proof.json'
    proof = json.loads((repo_path(ROOT, proof_name)).read_text())
    manifest = json.loads((ROOT / 'translations/reports/top800_after400_batch19_selection.json').read_text())
    expected_proof_identity = dict(selection, selection_baseline=manifest['selection_baseline'],
        skipped_ranks=[1, 400], requested_source_count=20)
    assert proof['selection_identity'] == expected_proof_identity
    assert proof['status'] == 'passed' and not any(proof['matches'].values())
    assert proof['inspected_repository']['revision'] == manifest['selection_baseline']
    inputs[proof_name] = digest(repo_path(ROOT, proof_name))
    for name, expected in proof['proof_input_fingerprints'].items():
        assert digest(repo_path(ROOT, name)) == expected
        assert name not in inputs or inputs[name] == expected
        inputs[name] = expected
    report = dict(status='in_progress',
        execution_model='verified_module_receipts_and_fresh_combined_execution',
        source_revision=selection['source_revision'], selection_identity=selection,
        compiler=compiler_identity, flags=FLAGS, source_audit=source_audit,
        validation_input_fingerprints=inputs, fingerprints=sources,
        modules=rows, module_gate_evidence=evidence,
        sanitizers=dict(enabled=True, leak_detection=False))
    build = ROOT / 'build/top800_after400_batch19/collection'
    build.mkdir(parents=True, exist_ok=True)
    env = os.environ.copy()
    env['TMPDIR'] = str(build / 'tmp')
    Path(env['TMPDIR']).mkdir(parents=True, exist_ok=True)
    env['ASAN_OPTIONS'] = 'detect_leaks=0'
    env['UBSAN_OPTIONS'] = 'halt_on_error=1:print_stacktrace=1'
    # Split the combined C output into upstream-managed translation units,
    # while compiling only one native unit at a time on the constrained host.
    env['VJOBS'] = '1'
    env['V_SKIP_VVMRC'] = '1'
    for name in NORMALIZED_EMPTY:
        env[name] = ''
    report['normalized_environment'] = {name: env[name] for name in
        [*NORMALIZED_EMPTY, 'V_SKIP_VVMRC', 'ASAN_OPTIONS', 'UBSAN_OPTIONS']}
    assert all(gates[name][1]['normalized_environment'] == report['normalized_environment'] for name in names)
    combined_flags = [*FLAGS, '-parallel-cc']
    report['combined_flags'] = combined_flags
    report['combined_environment'] = {'VJOBS': env['VJOBS']}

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
            report['failure'] = dict(label=label, exit_code=result.returncode, output=output[-6000:])
            save()
            raise RuntimeError(label + '\n' + output[-6000:])

    for sanitized in [False, True]:
        label = 'combined_sanitizers' if sanitized else 'combined'
        executable = build / label
        flags = [*combined_flags]
        if sanitized:
            flags += ['-cflags', '-fsanitize=address,undefined -fno-omit-frame-pointer',
                      '-ldflags', '-fsanitize=address,undefined']
        run([str(compiler), *flags, '-o', str(executable), str(example)], label + '_compile')
        run([str(executable)], label + '_run')
        executable.unlink()
    assert selection == selection_identity(), 'selection changed during collection'
    assert inputs == {name: digest(repo_path(ROOT, name)) for name in inputs}, 'validation inputs changed'
    assert all_scopes == {name: fingerprints(name) for name in all_scopes}, 'sources/dependencies changed'
    assert all(dependencies(row['module']) == set(row['local_dependency_fingerprints']) for row in rows)
    assert all(hashes == fingerprints(name) for row in rows for name, hashes in row['local_dependency_fingerprints'].items())
    assert all(digest(Path(item['gate'])) == item['gate_sha256'] for item in evidence), 'input gates changed'
    assert digest(compiler) == compiler_hash, 'compiler changed during collection'
    assert revision == subprocess.check_output(['git', '-C', str(compiler.parent), 'rev-parse', 'HEAD'], text=True).strip()
    for extra in [[], ['--cached']]:
        subprocess.run(['git', '-C', str(compiler.parent), 'diff', *extra, '--quiet'], check=True)
    report['combined'] = dict(file=str(example.relative_to(ROOT)), compile='passed', run='passed', asan_ubsan='passed')
    report['production_functions'] = sum(row['production_functions'] for row in rows)
    report['production_comment_tokens'] = sum(row['production_comment_tokens'] for row in rows)
    report['selected_source_count'] = len(rows)
    report['requested_source_count'] = manifest['requested_source_count']
    report['behavior_groups'] = sum(row['behavior_groups'] for row in rows)
    report['ownership_rejections'] = sum(len(row['ownership_rejections']) for row in rows)
    report['ownership_positive_controls'] = sum(len(row['ownership_positive_controls']) for row in rows)
    report['selection_eligibility'] = dict(status='passed', file=proof_name)
    report['status'] = 'passed'
    report['elapsed_seconds'] = round(time.monotonic() - started, 3)
    save()
    print(json.dumps({name: report[name] for name in
        ['status', 'execution_model', 'selected_source_count', 'production_functions', 'production_comment_tokens', 'behavior_groups', 'ownership_rejections', 'ownership_positive_controls', 'elapsed_seconds']}, indent=2))


if __name__ == '__main__':
    main()
