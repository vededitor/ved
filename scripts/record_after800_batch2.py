#!/usr/bin/env python3
"""Record completed module gates without claiming an unfinished batch passed."""
from repository_layout import in_module, repo_path
import argparse
import hashlib
import json
from pathlib import Path
import subprocess

from validate_after800_batch2 import FLAGS, save_report, selection_identity

ROOT = Path(__file__).resolve().parents[1]


def record(report_path, modules):
    if not __debug__:
        raise RuntimeError('Recording validation requires Python assertions; disable -O/PYTHONOPTIMIZE.')
    report = json.loads(report_path.read_text())
    manifest_path = ROOT / 'translations/reports/after800_batch2_selection.json'
    manifest = json.loads(manifest_path.read_text())
    assert manifest['requested_source_count'] == manifest['selected_source_count'] == 20
    assert report['status'] == 'passed' and report['phase'] == 'completed', 'Gate did not finish successfully'
    assert report['flags'] == FLAGS and report['sanitizers']['enabled'] is True
    assert report['source_revision'] == manifest['source_revision']
    assert report['selection_identity'] == selection_identity(), 'Source selection changed after validation'
    assert modules and len(modules) == len(set(modules)), 'Select each completed module once'
    assert set(modules) <= {row['module'] for row in manifest['modules']}, 'Unknown module selection'
    compiler = ROOT / 'build/toolchain/v/v'
    compiler_info = report['compiler']
    assert compiler_info['upstream_modified'] is False
    compiler_digest = hashlib.sha256(compiler.read_bytes()).hexdigest()
    assert compiler_info['executable_sha256'] == compiler_info['ownership_executable_sha256'] == compiler_digest
    assert compiler_info['revision'] == subprocess.check_output([
        'git', '-C', str(compiler.parent), 'rev-parse', 'HEAD'], text=True).strip()
    subprocess.run(['git', '-C', str(compiler.parent), 'diff', '--quiet'], check=True)
    subprocess.run(['git', '-C', str(compiler.parent), 'diff', '--cached', '--quiet'], check=True)
    produced = []
    receipts = []
    for module in modules:
        row = next(row for row in report['modules'] if row['module'] == module)
        assert row.get('behavior_groups', 0) > 0, (module, 'gate is unfinished')
        assert row['production_compile'] == 'passed'
        assert row['tests'] and all(test['compile'] == test['run'] == test.get('asan_ubsan') == 'passed'
                                    for test in row['tests'])
        assert len(row['ownership_rejections']) >= 1
        assert all(test['passed'] for test in row['ownership_rejections'])
        assert row.get('ownership_positive_controls')
        assert all(test['passed'] and test.get('asan_ubsan') == 'passed'
                   for test in row['ownership_positive_controls'])
        recorded = {p: digest for p, digest in report['fingerprints'].items()
                    if in_module(p, module)}
        actual = {str(p.relative_to(ROOT)): hashlib.sha256(p.read_bytes()).hexdigest()
                  for p in (repo_path(ROOT, module)).rglob('*') if p.is_file()}
        assert recorded == actual, (module, 'sources changed after the gate')
        for dependency, expected in row['local_dependency_fingerprints'].items():
            actual_dependency = {str(p.relative_to(ROOT)): hashlib.sha256(p.read_bytes()).hexdigest()
                                 for p in (repo_path(ROOT, dependency)).rglob('*') if p.is_file()}
            assert expected == actual_dependency, (dependency, 'dependency changed after the gate')
        inputs = {p: digest for p, digest in report['validation_input_fingerprints'].items()
                  if not p.startswith('docs/') or p == f'docs/{module}_translation.json'}
        assert all(hashlib.sha256((repo_path(ROOT, p)).read_bytes()).hexdigest() == digest
                   for p, digest in inputs.items()), 'validation inputs changed'
        audit = next(row for row in report['source_audit']['modules'] if row['module'] == module)
        assert audit['passed'] is True
        receipt = dict(status='passed', execution_model='completed_module_gate',
                       source_revision=report['source_revision'],
                       compiler=report['compiler'], flags=report['flags'],
                       normalized_environment=report['normalized_environment'],
                       validation_input_fingerprints=inputs, source_audit=audit,
                       module=row, fingerprints=recorded)
        name = f'docs/after800_batch2_{module}_validation.json'
        receipts.append((repo_path(ROOT, name), receipt))
        selected = next(row for row in manifest['modules'] if row['module'] == module)
        selected.update(status='completed', validation_receipt=name,
                        production_function_count=audit['production_functions'],
                        production_comment_count=audit['production_comment_tokens'])
        spec = json.loads((repo_path(ROOT, selected['translation_map'])).read_text())
        assert spec['status'] == 'completed', (module, 'translation map must be completed before the final gate')
        selected['production_lines'] = sum(last - first + 1
                                            for first, last in spec['production_ranges'])
        produced.append(name)
    manifest['completed_source_count'] = sum(row['status'] == 'completed'
                                              for row in manifest['modules'])
    if manifest['completed_source_count'] == manifest['requested_source_count']:
        manifest['status'] = 'completed'
    elif manifest['completed_source_count'] == manifest['selected_source_count']:
        manifest['status'] = 'awaiting_scope'
    for path, receipt in receipts:
        save_report(path, receipt)
    save_report(manifest_path, manifest)
    return produced


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('report', type=Path)
    parser.add_argument('--module', action='append', required=True)
    args = parser.parse_args()
    print(json.dumps(record(args.report, args.module), indent=2))
