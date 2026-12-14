#!/usr/bin/env python3
"""Verify a committed batch13 source tree and write coverage/publication proofs."""
from repository_layout import repo_path
import argparse
import hashlib
import json
from pathlib import Path
from audit_top400_coverage import Snapshot, inventory

ROOT = Path(__file__).resolve().parents[1]


def sha(data):
    return hashlib.sha256(data).hexdigest()


def save(path, value):
    (repo_path(ROOT, path)).write_text(json.dumps(value, indent=2) + '\n')


def main():
    if not __debug__:
        raise RuntimeError('Publication verification requires assertions.')
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('revision', help='immutable source publication commit')
    args = parser.parse_args()
    snapshot = Snapshot(args.revision)
    baseline = None
    try:
        manifest = snapshot.json('docs/top400_batch13_selection.json')
        validation = snapshot.json('docs/top400_batch13_validation.json')
        assert manifest['status'] == 'completed' and manifest['completed_source_count'] == 4
        assert validation['passed'] and validation['totals']['modules'] == 4
        assert not validation['full_remaining_scope_completed']
        assert len(validation['partial_modules']) == 1
        assert validation['partial_modules'][0]['source_status'] == 'incomplete'
        assert not validation['partial_modules'][0]['full_source_coverage']
        expected = dict(validation['combined']['files_sha256'])
        for row in [*manifest['modules'], *manifest['partial_sources']]:
            path = f"docs/{row['module']}_adapters.md"
            if path in snapshot.entries:
                assert snapshot.read(path) == (repo_path(ROOT, path)).read_bytes(), (path, 'changed adapter documentation')
                expected[path] = sha(snapshot.read(path))
        for path in ['docs/top400_batch13_validation.json', 'docs/top400_batch13_toolchain_validation.json',
                     'scripts/audit_top400_coverage.py', 'scripts/report_top400_batch13.py']:
            assert snapshot.read(path) == (repo_path(ROOT, path)).read_bytes(), (path, 'changed report input')
            expected[path] = sha(snapshot.read(path))
        verified = {}
        for path, digest in sorted(expected.items()):
            assert sha(snapshot.read(path)) == digest, (path, 'published bytes differ from validation')
            verified[path] = snapshot.provenance(path)
        example_prefix = 'examples/top400_batch13/'
        assert {p for p in snapshot.entries if p.startswith(example_prefix)} == \
            {p for p in expected if p.startswith(example_prefix)}, 'changed combined example file set'
        for result in [*validation['modules'], *validation['partial_modules']]:
            name = result['module']
            assert {p for p in snapshot.entries if p.startswith(name + '/')} == set(result['files_sha256']), name
            for dependency in result['local_dependencies']:
                actual = {p for p in snapshot.entries if p.startswith(dependency + '/')}
                recorded = {p for p in result['local_dependency_files_sha256'] if p.startswith(dependency + '/')}
                assert actual == recorded, (dependency, 'changed dependency file set')
        coverage = inventory(snapshot, 'docs/top400_batch13_selection.json', 400)
        top800 = inventory(snapshot, 'docs/top400_batch13_selection.json', 800)
        baseline = Snapshot(manifest['selection_baseline'])
        before = inventory(baseline, 'docs/top400_batch12_selection.json', 400)
        selected = {row['source_path'] for row in manifest['modules']}
        assert len(selected) == 4
        assert not selected & {row['source_path'] for row in before['covered_sources']}
        assert selected <= {row['source_path'] for row in coverage['covered_sources']}
        before_sources = {row['source_path'] for row in before['covered_sources']}
        after_sources = {row['source_path'] for row in coverage['covered_sources']}
        assert before_sources <= after_sources, 'Previously accepted source coverage was lost'
        partial_sources = {row['source_path'] for row in manifest['partial_sources']}
        assert len(partial_sources) == 1 and not partial_sources & after_sources
        for row in manifest['partial_sources']:
            spec = snapshot.json(f"docs/{row['module']}_translation.json")
            assert spec['status'] == 'incomplete', 'Partial harness was incorrectly marked complete'
        count_before = before['coverage']['top400']['completed_source_count']
        count_after = coverage['coverage']['top400']['completed_source_count']
        assert count_after - count_before == 4
        proof = {'status': 'passed', 'source_publication_commit': snapshot.revision,
                 'source_publication_tree': snapshot.tree, 'source_revision': manifest['source_revision'],
                 'compiler_revision': validation['compiler_revision'],
                 'aggregate_validation_sha256': sha(snapshot.read('docs/top400_batch13_validation.json')),
                 'verified_file_count': len(verified), 'full_module_and_dependency_file_sets_verified': True,
                 'newly_completed_audit_entries': 4,
                 'work_kind': 'Audit, repair and validate four existing ports',
                 'partial_source_count': 1, 'full_remaining_scope_completed': False,
                 'top400_before': count_before, 'top400_after': count_after, 'files': verified}
        save('docs/top400_batch13_coverage.json', coverage)
        save('docs/top400_batch13_top800_coverage.json', top800)
        save('docs/top400_batch13_publication.json', proof)
        print(json.dumps({'source_commit': snapshot.revision, 'verified_files': len(verified),
                          'top400_before': count_before, 'top400_after': count_after}, indent=2))
    finally:
        if baseline is not None:
            baseline.close()
        snapshot.close()


if __name__ == '__main__':
    main()
