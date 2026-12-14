#!/usr/bin/env python3
"""Verify all twenty frozen ports and run their public controls in one process."""
from __future__ import annotations

from repository_layout import repo_path
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]


def digest(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()


def files(directory):
    return {str(path.relative_to(ROOT)): digest(path)
            for path in sorted((repo_path(ROOT, directory)).rglob('*')) if path.is_file()}


def save_report(path, report):
    """Replace the report atomically so an interrupted write is never a pass."""
    path.parent.mkdir(parents=True, exist_ok=True)
    temporary = None
    try:
        with tempfile.NamedTemporaryFile(mode='w', encoding='utf-8', dir=path.parent,
                                         prefix=path.name + '.', suffix='.tmp', delete=False) as output:
            temporary = Path(output.name)
            output.write(json.dumps(report, indent=2) + '\n')
        temporary.replace(path)
    finally:
        if temporary is not None:
            temporary.unlink(missing_ok=True)


def unchanged_existing_sources(baseline):
    changed = subprocess.check_output([
        'git', 'diff', '--name-only', '--diff-filter=MDRT', baseline, '--', '*.v'], text=True).splitlines()
    assert not changed, ('Pre-existing V files were modified', changed)
    return changed


def source_bindings(source_git, revision, selected):
    checked = []
    for row in selected:
        pinned_blob = subprocess.check_output([
            'git', '-C', str(source_git), 'rev-parse', '--verify', '--end-of-options',
            revision + ':' + row['source_path']], text=True).strip()
        assert pinned_blob == row['source_blob'], (row['module'], 'Source path/blob binding differs')
        checked.append(dict(rank=row['rank'], module=row['module'], source_path=row['source_path'],
                            source_blob=pinned_blob, source_path_binding_verified=True))
    return checked


def finalize(args, report):
    if not __debug__:
        raise RuntimeError('Finalization requires Python assertions.')

    # Hash executable validation code before importing or running it. Keep the
    # transitive ranking and historical-inventory proof dependencies frozen too.
    inputs = {filename: digest(repo_path(ROOT, filename)) for filename in (
        'scripts/finalize_after600_batch2_all.py', 'scripts/generate_after600_batch2_example.py',
        'scripts/verify_after600_batch2_selection.py', 'scripts/verify_after800_batch1_selection.py',
        'scripts/audit_top400_coverage.py', 'scripts/rank_rust_sources.py',
        'scripts/audit_after600_batch2.py', 'scripts/audit_after800_batch1.py',
        'scripts/validate_after800_batch1.py', 'scripts/source_inventory.py',
        'top800.txt', 'top1000.txt', 'docs/top1000_ranking.json')}
    from audit_after600_batch2 import audit as audit_original
    from audit_after800_batch1 import audit as audit_extension
    from validate_after800_batch1 import FLAGS, NORMALIZED_EMPTY
    from verify_after600_batch2_selection import prove as prove_original
    from verify_after800_batch1_selection import prove as prove_extension
    from generate_after600_batch2_example import render

    selection_paths = ['docs/after600_batch2_selection.json', 'docs/after800_batch1_selection.json']
    inputs.update({path: digest(repo_path(ROOT, path)) for path in selection_paths})
    manifests = [json.loads((repo_path(ROOT, path)).read_text()) for path in selection_paths]
    selected = [row for manifest in manifests for row in manifest['modules']]
    assert len(selected) == len({row['module'] for row in selected}) == 20
    assert all(row['status'] == 'completed' for row in selected)
    assert all(row['rank'] > 600 for row in selected)
    assert all(manifest['completed_source_count'] == manifest['selected_source_count'] for manifest in manifests)
    source_root = args.source_root.resolve()
    source_git = ROOT / 'build/upstream-git'
    proof_a = prove_original()
    proof_b = prove_extension(source_git)
    audits = [audit_original(source_root, set()), audit_extension(source_root, set())]
    assert sum(len(audit['modules']) for audit in audits) == 20
    source_revision = manifests[0]['source_revision']
    assert all(manifest['source_revision'] == source_revision for manifest in manifests)
    bindings = source_bindings(source_git, source_revision, selected)

    compiler = ROOT / 'build/toolchain/v/v'
    revision = subprocess.check_output(['git', '-C', str(compiler.parent), 'rev-parse', 'HEAD'], text=True).strip()
    compiler_digest = digest(compiler)
    subprocess.run(['git', '-C', str(compiler.parent), 'diff', '--quiet'], check=True)
    subprocess.run(['git', '-C', str(compiler.parent), 'diff', '--cached', '--quiet'], check=True)
    identity = None
    receipt_rows = []
    snapshots = {}
    behavior_groups = negatives = positives = production_lines = 0
    for row in selected:
        name = row['module']
        path = repo_path(ROOT, row['validation_receipt'])
        receipt = json.loads(path.read_text())
        assert receipt['status'] == 'passed' and receipt['flags'] == FLAGS
        assert receipt['source_revision'] == source_revision
        compiler_info = receipt['compiler']
        assert compiler_info['revision'] == revision
        assert compiler_info['executable_sha256'] == compiler_digest
        assert compiler_info['ownership_executable_sha256'] == compiler_digest
        assert compiler_info['upstream_modified'] is False
        if identity is None:
            identity = compiler_info
        else:
            assert compiler_info == identity, 'Compiler identity differs between ports'
        data = receipt['module']
        assert data['module'] == name and data['production_compile'] == 'passed'
        assert data['tests'] and all(
            test['compile'] == test['run'] == test.get('asan_ubsan') == 'passed'
            for test in data['tests'])
        assert data['ownership_rejections'] and all(test['passed'] for test in data['ownership_rejections'])
        assert data['ownership_positive_controls'] and all(
            test['passed'] and test.get('asan_ubsan') == 'passed' for test in data['ownership_positive_controls'])
        assert receipt['fingerprints'] == files(name), (name, 'Files changed after validation')
        snapshots[name] = receipt['fingerprints']
        for dependency, expected in data['local_dependency_fingerprints'].items():
            assert files(dependency) == expected, (dependency, 'Dependency changed')
            snapshots[dependency] = expected
        for filename, expected in receipt['validation_input_fingerprints'].items():
            assert digest(repo_path(ROOT, filename)) == expected, (filename, 'Validation input changed')
            assert filename not in inputs or inputs[filename] == expected, (filename, 'Validation input changed during preflight')
            inputs[filename] = expected
        behavior_groups += data['behavior_groups']
        negatives += len(data['ownership_rejections'])
        positives += len(data['ownership_positive_controls'])
        production_lines += row['production_lines']
        receipt_rows.append(dict(rank=row['rank'], module=name, source_path=row['source_path'],
            receipt=row['validation_receipt'], receipt_sha256=digest(path),
            production_functions=row['production_function_count'],
            production_comments=row['production_comment_count'], production_lines=row['production_lines'],
            behavior_groups=data['behavior_groups'], ownership_rejections=len(data['ownership_rejections']),
            ownership_positive_controls=len(data['ownership_positive_controls'])))

    integration = 'examples/after600_batch2_all'
    example_files = files(integration)
    expected_examples, expected_entries = render()
    assert len(expected_entries) == 20
    for filename, expected in expected_examples.items():
        assert (repo_path(ROOT, filename)).read_bytes() == expected.encode(), (filename, 'Integration control transformation changed')
    expected_names = {filename for filename in expected_examples if filename.startswith(integration + '/')}
    assert set(example_files) == expected_names, 'Unexpected or missing integration source files'
    inputs['examples/after800_batch1/main.v'] = digest(ROOT / 'examples/after800_batch1/main.v')
    controls = json.loads((repo_path(ROOT, integration) / 'controls.json').read_text())
    assert controls['source_count'] == len(controls['controls']) == 20
    assert {item['module'] for item in controls['controls']} == {row['module'] for row in selected}
    for item in controls['controls']:
        assert digest(repo_path(ROOT, item['source'])) == item['source_sha256']
        assert digest(repo_path(ROOT, item['file'])) == item['sha256']
    snapshots[integration] = example_files

    baseline = manifests[0]['selection_baseline']
    # No pre-existing production V source may have been changed by this batch.
    changed_existing = unchanged_existing_sources(baseline)
    assert subprocess.check_output(['git', 'show', baseline + ':top800.txt']) == (ROOT / 'translations/rankings/top800.txt').read_bytes()

    report.update(status='in_progress', phase='integration', source_revision=source_revision, compiler=identity,
        flags=FLAGS, request_completion=dict(requested=20, completed=20,
            original_scope_sources=3, authorized_extension_sources=17,
            skipped_first_600=True, existing_production_v_files_modified=changed_existing),
        selection_proofs=[proof_a, proof_b], source_bindings=bindings, modules=receipt_rows,
        production_functions=sum(audit['production_functions'] for audit in audits),
        production_comment_tokens=sum(audit['production_comment_tokens'] for audit in audits),
        production_lines=production_lines, behavior_groups=behavior_groups,
        ownership_rejections=negatives, ownership_positive_controls=positives,
        source_audits=audits, fingerprints=snapshots, validation_input_fingerprints=inputs,
        combined=dict(file=integration + '/main.v', public_controls=20),
        sanitizers=dict(enabled=True, leak_detection=False))
    build = ROOT / 'build/after600_batch2_all'
    build.mkdir(parents=True, exist_ok=True)
    env = os.environ.copy()
    for name in NORMALIZED_EMPTY:
        env[name] = ''
    env.update(TMPDIR=str(build / 'tmp'), VTMP=str(build / 'tmp'),
        VMODULES=str(ROOT / 'build/vmodules'), VJOBS='2', V_SKIP_VVMRC='1',
        ASAN_OPTIONS='detect_leaks=0', UBSAN_OPTIONS='halt_on_error=1:print_stacktrace=1')
    Path(env['TMPDIR']).mkdir(parents=True, exist_ok=True)

    def save():
        save_report(args.output, report)

    save()

    def run(command, label):
        report['phase'] = label
        save()
        print(label, flush=True)
        try:
            result = subprocess.run(command, cwd=ROOT, env=env, text=True, errors='replace', capture_output=True, timeout=900)
        except subprocess.TimeoutExpired as error:
            # TimeoutExpired can retain byte output even when text=True.
            chunks = [chunk.decode(errors='replace') if isinstance(chunk, bytes) else chunk or ''
                      for chunk in (error.stdout, error.stderr)]
            output = ''.join(chunks)
            (build / (label + '.log')).write_text(output)
            report['failure'] = dict(label=label, timeout_seconds=error.timeout, output=output[-7000:])
            raise
        output = result.stdout + result.stderr
        (build / (label + '.log')).write_text(output)
        diagnostic = re.search(r'double string\.free\(\) detected|ERROR: (?:AddressSanitizer|LeakSanitizer)|runtime error:', output)
        if result.returncode != 0 or diagnostic:
            report['failure'] = dict(label=label, exit_code=result.returncode, output=output[-7000:])
            raise RuntimeError(label + '\n' + output[-7000:])

    for sanitized in (False, True):
        label = 'combined_sanitized' if sanitized else 'combined'
        program = build / label
        extra = ['-cflags', '-fsanitize=address,undefined -fno-omit-frame-pointer -fno-pie',
                 '-ldflags', '-fsanitize=address,undefined -no-pie'] if sanitized else []
        run([str(compiler), *FLAGS, *extra, '-o', str(program), integration + '/main.v'], label + '_compile')
        run([str(program)], label + '_run')
        report['combined']['asan_ubsan' if sanitized else 'normal'] = 'passed'
    report['phase'] = 'final_verification'
    save()
    assert digest(compiler) == compiler_digest
    assert subprocess.check_output(['git', '-C', str(compiler.parent), 'rev-parse', 'HEAD'], text=True).strip() == revision
    subprocess.run(['git', '-C', str(compiler.parent), 'diff', '--quiet'], check=True)
    subprocess.run(['git', '-C', str(compiler.parent), 'diff', '--cached', '--quiet'], check=True)
    assert all(files(name) == expected for name, expected in snapshots.items())
    assert all(digest(repo_path(ROOT, filename)) == expected for filename, expected in inputs.items())
    assert all(digest(repo_path(ROOT, row['receipt'])) == row['receipt_sha256'] for row in receipt_rows)
    unchanged_existing_sources(baseline)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('source_root', type=Path)
    parser.add_argument('--output', type=Path, default=ROOT / 'translations/validation/after600_batch2_all_validation.json')
    args = parser.parse_args()
    os.chdir(ROOT)
    args.output = args.output.resolve()
    # Invalidate an older success before imports, selection proofs, or any other
    # preflight check can fail. A killed process leaves an in-progress report.
    report = dict(status='in_progress', phase='preflight')
    save_report(args.output, report)
    try:
        finalize(args, report)
    except BaseException as error:
        report['status'] = 'failed'
        failure = report.setdefault('failure', {})
        failure.update(phase=report['phase'], error_type=type(error).__name__, message=str(error))
        save_report(args.output, report)
        raise
    report.update(status='passed', phase='completed')
    save_report(args.output, report)
    print(json.dumps({key: report[key] for key in (
        'status', 'request_completion', 'production_functions', 'production_comment_tokens',
        'production_lines', 'behavior_groups', 'ownership_rejections', 'ownership_positive_controls', 'combined')}, indent=2))


if __name__ == '__main__':
    main()
