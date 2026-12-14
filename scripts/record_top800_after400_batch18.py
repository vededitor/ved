#!/usr/bin/env python3
"""Record completed module gates without claiming an unfinished batch passed."""
from repository_layout import in_module, repo_path
import argparse
import hashlib
import json
from pathlib import Path
from collect_top800_after400_batch18 import dependencies, fingerprints
from validate_top800_after400_batch18 import FLAGS, selection_identity

ROOT = Path(__file__).resolve().parents[1]


def record(report_path, modules):
    if not __debug__:
        raise RuntimeError('Recording completed gates requires Python assertions')
    report = json.loads(report_path.read_text())
    manifest_path = ROOT / 'translations/reports/top800_after400_batch18_selection.json'
    manifest = json.loads(manifest_path.read_text())
    assert report['status'] == 'passed', 'unfinished or failed gate'
    assert report['execution_model'] == 'fresh_execution'
    assert report['sanitizers'] == dict(enabled=True, leak_detection=False)
    assert report['selection_identity'] == selection_identity()
    assert report['source_revision'] == manifest['source_revision']
    assert report['flags'] == FLAGS
    assert report['source_audit']['passed']
    produced = []
    for module in modules:
        row = next(row for row in report['modules'] if row['module'] == module)
        assert row.get('behavior_groups', 0) > 0, (module, 'gate is unfinished')
        assert row['production_compile'] == 'passed'
        assert row['test_flags'] == FLAGS
        assert row['tests'] and all(test['compile'] == test['run'] == test['asan_ubsan'] == 'passed'
                                   for test in row['tests'])
        assert len(row['ownership_rejections']) >= 1
        assert all(test['passed'] for test in row['ownership_rejections'])
        assert row.get('ownership_positive_controls')
        assert all(test['passed'] and test['asan_ubsan'] == 'passed'
                   for test in row['ownership_positive_controls'])
        recorded = {p: digest for p, digest in report['fingerprints'].items()
                    if in_module(p, module)}
        actual = {str(p.relative_to(ROOT)): hashlib.sha256(p.read_bytes()).hexdigest()
                  for p in (repo_path(ROOT, module)).rglob('*') if p.is_file()}
        assert recorded == actual, (module, 'sources changed after the gate')
        assert dependencies(module) == set(row['local_dependency_fingerprints'])
        assert all(hashes == fingerprints(name)
                   for name, hashes in row['local_dependency_fingerprints'].items()), \
            (module, 'dependencies changed after the gate')
        inputs = {p: digest for p, digest in report['validation_input_fingerprints'].items()
                  if not p.startswith('docs/') or p == f'docs/{module}_translation.json'}
        assert all(hashlib.sha256((repo_path(ROOT, p)).read_bytes()).hexdigest() == digest
                   for p, digest in inputs.items()), 'validation inputs changed'
        audit = next(row for row in report['source_audit']['modules'] if row['module'] == module)
        receipt = dict(status='passed', execution_model='completed_module_gate',
                       validation_scope='module', sanitizers=report['sanitizers'],
                       source_revision=report['source_revision'],
                       compiler=report['compiler'], flags=report['flags'],
                       normalized_environment=report['normalized_environment'],
                       validation_input_fingerprints=inputs, source_audit=audit,
                       module=row, fingerprints=recorded)
        name = f'docs/top800_after400_batch18_{module}_validation.json'
        (repo_path(ROOT, name)).write_text(json.dumps(receipt, indent=2) + '\n')
        selected = next(row for row in manifest['modules'] if row['module'] == module)
        selected.update(status='completed', validation_receipt=name,
                        production_function_count=audit['production_functions'],
                        production_comment_count=audit['production_comment_tokens'])
        spec = json.loads((repo_path(ROOT, selected['translation_map'])).read_text())
        selected['production_lines'] = sum(last - first + 1
                                            for first, last in spec['production_ranges'])
        produced.append(name)
    manifest['completed_source_count'] = sum(row['status'] == 'completed'
                                              for row in manifest['modules'])
    if manifest['completed_source_count'] == manifest['requested_source_count']:
        manifest['status'] = 'completed'
    manifest_path.write_text(json.dumps(manifest, indent=2) + '\n')
    return produced


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('report', type=Path)
    parser.add_argument('--module', action='append', required=True)
    args = parser.parse_args()
    print(json.dumps(record(args.report, args.module), indent=2))
