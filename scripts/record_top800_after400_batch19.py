#!/usr/bin/env python3
"""Record only completed, unchanged module checks in the current selection."""
from repository_layout import in_module, repo_path
import argparse
import hashlib
import json
from pathlib import Path

from validate_top800_after400_batch19 import FLAGS, selection_identity

ROOT = Path(__file__).resolve().parents[1]


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def record(report_path):
    report = json.loads(report_path.read_text())
    assert report['status'] == 'passed'
    assert report['execution_model'] == 'fresh_execution'
    assert report['selection_identity'] == selection_identity()
    assert report['flags'] == FLAGS
    assert report['sanitizers'] == dict(enabled=True, leak_detection=False)
    assert report['source_audit']['passed']
    manifest_path = ROOT / 'translations/reports/top800_after400_batch19_selection.json'
    manifest = json.loads(manifest_path.read_text())
    written = []
    for row in report['modules']:
        name = row['module']
        assert row['production_compile'] == 'passed'
        assert row['test_flags'] == FLAGS
        assert row['behavior_groups'] > 0
        assert row['tests'] and all(t['compile'] == t['run'] == t['asan_ubsan'] == 'passed' for t in row['tests'])
        assert row['ownership_rejections'] and all(t['passed'] for t in row['ownership_rejections'])
        assert row['ownership_positive_controls'] and all(t['passed'] and t['asan_ubsan'] == 'passed' for t in row['ownership_positive_controls'])
        sources = {p: h for p, h in report['fingerprints'].items() if in_module(p, name)}
        actual = {str(p.relative_to(ROOT)): digest(p) for p in (repo_path(ROOT, name)).rglob('*') if p.is_file()}
        assert actual == sources, (name, 'source changed after execution')
        for dependency, files in row['local_dependency_fingerprints'].items():
            assert files == {str(p.relative_to(ROOT)): digest(p) for p in (repo_path(ROOT, dependency)).rglob('*') if p.is_file()}
        inputs = {p: h for p, h in report['validation_input_fingerprints'].items()
                  if not p.startswith('docs/') or p == f'docs/{name}_translation.json'}
        assert all(digest(repo_path(ROOT, p)) == h for p, h in inputs.items())
        audit = next(item for item in report['source_audit']['modules'] if item['module'] == name)
        receipt = {key: report[key] for key in ['source_revision', 'compiler', 'flags', 'normalized_environment', 'sanitizers']}
        receipt.update(status='passed', execution_model='verified_completed_module_gate',
                       module=row, source_audit=audit, fingerprints=sources,
                       validation_input_fingerprints=inputs)
        receipt_path = f'docs/top800_after400_batch19_{name}_validation.json'
        (repo_path(ROOT, receipt_path)).write_text(json.dumps(receipt, indent=2) + '\n')
        selected = next(item for item in manifest['modules'] if item['module'] == name)
        selected.update(status='completed', validation_receipt=receipt_path,
                        production_function_count=audit['production_functions'],
                        production_comment_count=audit['production_comment_tokens'])
        written.append(receipt_path)
    manifest['completed_source_count'] = sum(row['status'] == 'completed' for row in manifest['modules'])
    if manifest['completed_source_count'] == manifest['selected_source_count']:
        manifest['status'] = 'selected_sources_completed'
    manifest_path.write_text(json.dumps(manifest, indent=2) + '\n')
    return written


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('report', type=Path)
    args = parser.parse_args()
    print(json.dumps(record(args.report), indent=2))
