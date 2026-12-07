#!/usr/bin/env python3
"""Verify the collective ownership receipt against an immutable published tree."""
from pathlib import Path
import argparse
import hashlib
import json
from audit_top400_coverage import Snapshot

RECEIPT = 'docs/after700_batch2_validation.json'
SELECTION = 'docs/after700_batch2_selection.json'


def verify(revision):
    if not __debug__:
        raise RuntimeError('Publication verification requires Python assertions')
    snapshot = Snapshot(revision)
    try:
        report = snapshot.json(RECEIPT)
        selection = snapshot.json(SELECTION)
        assert report['status'] == 'passed'
        assert report['sanitizers'] == dict(enabled=True, leak_detection=False)
        assert report['compiler']['upstream_modified'] is False
        assert report['compiler']['entrypoint'] == 'v3_ownership'
        for flag in ['-ownership', '-gc', 'none', '-W', '-no-skip-unused']:
            assert flag in report['flags']
        assert selection['completed_source_count'] == len(selection['modules']) == selection['selected_source_count']
        assert report['scope']['requested_sources'] == selection['requested_source_count']
        assert report['scope']['completed_sources'] == selection['completed_source_count']
        assert report['scope']['pending_sources'] == selection['requested_source_count'] - selection['completed_source_count']
        assert report['scope']['status'] == selection['status']
        assert selection['skipped_ranks'] == [1, 700]
        assert selection['minimum_rank'] == 701 and selection['maximum_rank'] == 800
        assert all(701 <= row['rank'] <= 800 for row in selection['modules'])
        assert all(row['status'] == 'completed' for row in selection['modules'])
        assert report['source_audit']['passed']
        assert report['selection_eligibility']['status'] == 'passed'
        selection_proof = snapshot.json(report['selection_eligibility']['file'])
        assert selection_proof['status'] == 'passed'
        assert selection_proof['inspected_repository']['revision'] == selection['selection_baseline']
        assert all(not matches for matches in selection_proof['matches'].values())
        identity = dict(source_revision=selection['source_revision'], modules=[
            {key: row[key] for key in ['rank', 'module', 'source_path', 'source_blob']}
            for row in selection['modules']])
        assert selection_proof['selection_identity']['source_revision'] == identity['source_revision']
        assert selection_proof['selection_identity']['modules'] == identity['modules']
        assert selection_proof['selection_identity']['skipped_ranks'] == [1, 700]
        assert report['selection_identity'] == identity
        assert {row['module'] for row in report['modules']} == {row['module'] for row in selection['modules']}
        scopes = {row['module']: {} for row in report['modules']}
        hashes = dict(report['fingerprints'])
        for row in report['modules']:
            assert row['production_compile'] == 'passed'
            assert row['tests'] and all(test['run'] == test['compile'] == test['asan_ubsan'] == 'passed' for test in row['tests'])
            assert len(row['ownership_rejections']) >= 1 and all(item['passed'] for item in row['ownership_rejections'])
            assert row['ownership_positive_controls'] and all(item['passed'] and item['asan_ubsan'] == 'passed' for item in row['ownership_positive_controls'])
            for name, files in row['local_dependency_fingerprints'].items():
                scopes[name] = files
                for path, digest in files.items():
                    assert path not in hashes or hashes[path] == digest
                    hashes[path] = digest
        for name in scopes:
            actual = {path for path in snapshot.entries if path.startswith(name + '/')}
            expected = {path for path in hashes if path.startswith(name + '/')}
            assert actual == expected, (name, 'published file set differs', actual ^ expected)
        assert report['combined']['compile'] == report['combined']['run'] == report['combined']['asan_ubsan'] == 'passed'
        for path, digest in report['validation_input_fingerprints'].items():
            assert path not in hashes or hashes[path] == digest
            hashes[path] = digest
        expected_heap_modules = {row['module'] for row in report['modules']
                                 if row['module'] + '/cleanup_test.v' in hashes}
        assert {row['module'] for row in report['focused_allocation_checks']} == expected_heap_modules
        for row in report['focused_allocation_checks']:
            assert hashes[row['file']] == row['sha256']
            heap = snapshot.json(row['file'])
            assert heap['status'] == 'passed' and heap['module'] == row['module']
            assert heap['compiler_revision'] == report['compiler']['revision']
            assert heap['compiler_executable_sha256'] == report['compiler']['executable_sha256']
            assert heap['compiler_unmodified'] is True
            assert heap['validation_script_sha256'] == hashes['scripts/validate_after700_batch2_cleanup.py']
            assert all(hashes[path] == value for path, value in heap['source_fingerprints'].items())
        for path, expected in hashes.items():
            actual = hashlib.sha256(snapshot.read(path)).hexdigest()
            assert actual == expected, (path, 'published blob differs from validated bytes')
        return dict(status='passed', published_source_commit=snapshot.revision,
                    published_source_tree=snapshot.tree, validated_file_count=len(hashes),
                    validated_scope_count=len(scopes), file_sets_match=True,
                    basis='Complete module/dependency file sets and every source/validation-input SHA-256 match the collective receipt and committed Git blobs. This verifies publication identity; it does not rerun native integration.',
                    validation_receipt=RECEIPT,
                    validation_receipt_sha256=hashlib.sha256(snapshot.read(RECEIPT)).hexdigest(),
                    file_hash_map_sha256=hashlib.sha256(json.dumps(hashes, sort_keys=True).encode()).hexdigest(),
                    selection_identity=identity,
                    verified_files=dict(sorted(hashes.items())))
    finally:
        snapshot.close()


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--revision', default='HEAD')
    parser.add_argument('--output', type=Path, required=True)
    args = parser.parse_args()
    result = verify(args.revision)
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(json.dumps(result, indent=2) + '\n')
    print(json.dumps({key: result[key] for key in ['status', 'published_source_commit', 'validated_file_count', 'validated_scope_count']}, indent=2))
