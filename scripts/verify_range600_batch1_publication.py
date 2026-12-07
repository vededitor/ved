#!/usr/bin/env python3
"""Verify the collective ownership receipt against an immutable published tree."""
from pathlib import Path
import argparse
import hashlib
import json
import re
from audit_top400_coverage import Snapshot
from verify_after700_batch2_publication import verify as verify_previous_publication

RECEIPT = 'docs/range600_batch1_validation.json'
SELECTION = 'docs/range600_batch1_selection.json'
EXAMPLE = 'examples/range600_batch1/main.v'
SQLITE_RECEIPT = 'docs/range600_batch1_terminalpersistence_sqlite_validation.json'
FLAGS = ['-ownership', '-nocache', '-b', 'c', '-cc', 'gcc', '-gc', 'none', '-no-parallel', '-W', '-no-skip-unused']


def local_dependencies(snapshot, module):
    """Recompute the same repository-local import closure as the module gate."""
    directories = {str(parent) for path in snapshot.entries for parent in Path(path).parents
                   if str(parent) != '.'}
    pending, found = [module], set()
    while pending:
        name = pending.pop()
        if name in found:
            continue
        found.add(name)
        for path in snapshot.entries:
            if path.endswith('.v') and path.rsplit('/', 1)[0] == name:
                for imported in re.findall(r'^import ([a-zA-Z_][\w.]*)', snapshot.read(path).decode(), re.M):
                    candidate = imported.replace('.', '/')
                    if candidate in directories:
                        pending.append(candidate)
    return sorted(found - {module})


def verify(revision):
    if not __debug__:
        raise RuntimeError('Publication verification requires Python assertions')
    snapshot = Snapshot(revision)
    try:
        report = snapshot.json(RECEIPT)
        selection = snapshot.json(SELECTION)
        assert report['status'] == 'passed'
        assert report['execution_model'] == 'verified_completed_module_gates_and_fresh_combined_execution'
        assert report['sanitizers'] == dict(enabled=True, leak_detection=False)
        assert report['compiler']['upstream_modified'] is False
        assert report['compiler']['entrypoint'] == 'v3_ownership'
        assert report['compiler']['ownership_entrypoint'] == 'v3_ownership'
        assert report['compiler']['executable_sha256'] == report['compiler']['ownership_executable_sha256']
        assert report['flags'] == FLAGS
        assert selection['completed_source_count'] == len(selection['modules']) == selection['selected_source_count']
        assert selection['status'] == 'completed' and selection['selected_source_count'] == 13
        assert selection['requested_source_count'] == 13 and selection['request_total_source_count'] == 20
        for key in ['rank', 'module', 'source_path']:
            assert len({row[key] for row in selection['modules']}) == 13, ('duplicate selection', key)
        assert report['request_completion'] == dict(status='completed', requested_sources=20,
            previous_completed_sources=7, newly_completed_sources=13,
            completed_sources=20, pending_sources=0)
        assert report['scope']['requested_sources'] == selection['requested_source_count']
        assert report['scope']['completed_sources'] == selection['completed_source_count']
        assert report['scope']['pending_sources'] == selection['requested_source_count'] - selection['completed_source_count']
        assert report['scope']['status'] == selection['status']
        assert report['scope']['note'] == selection['selection_note']
        assert selection['skipped_ranks'] == [1, 599]
        assert selection['minimum_rank'] == 600 and selection['maximum_rank'] == 700
        assert all(600 <= row['rank'] <= 700 for row in selection['modules'])
        assert all(row['status'] == 'completed' for row in selection['modules'])
        assert report['source_audit']['passed']
        assert report['source_revision'] == report['source_audit']['source_revision'] == selection['source_revision']
        assert report['selection_eligibility']['status'] == 'passed'
        assert report['selection_eligibility']['file'] == 'docs/range600_batch1_selection_proof.json'
        selection_proof = snapshot.json(report['selection_eligibility']['file'])
        assert selection_proof['status'] == 'passed'
        assert report['selection_eligibility']['baseline'] == selection_proof['inspected_repository']
        assert report['selection_eligibility']['checked_file_counts'] == selection_proof['checked_file_counts']
        assert selection_proof['inspected_repository']['revision'] == selection['selection_baseline']
        assert all(not matches for matches in selection_proof['matches'].values())
        identity = dict(source_revision=selection['source_revision'], modules=[
            {key: row[key] for key in ['rank', 'module', 'source_path', 'source_blob']}
            for row in selection['modules']])
        assert selection_proof['selection_identity']['source_revision'] == identity['source_revision']
        assert selection_proof['selection_identity']['modules'] == identity['modules']
        assert selection_proof['selection_identity']['skipped_ranks'] == [1, 599]
        assert report['selection_identity'] == identity
        selected = {row['module']: row for row in selection['modules']}
        assert len(report['modules']) == len(selected)
        assert {row['module'] for row in report['modules']} == set(selected)
        audits = {row['module']: row for row in report['source_audit']['modules']}
        assert len(report['source_audit']['modules']) == len(selected) and set(audits) == set(selected)
        assert len(report['module_receipts']) == len(selected)
        receipts = {row['module']: row for row in report['module_receipts']}
        assert set(receipts) == set(selected)
        scopes = {row['module']: {} for row in report['modules']}
        hashes = dict(report['fingerprints'])
        previous = report['previous_completion']
        assert previous['status'] == 'verified_historical_gates_and_unchanged_sources'
        assert previous['publication_commit'] == selection['previous_publication_commit']
        assert previous['completed_sources'] == selection['previous_completed_source_count'] == 7
        assert previous['validation_execution'] == 'Historical module and combined runs; not rerun under the new compiler.'
        verified_previous = verify_previous_publication(previous['publication_commit'])
        assert previous['publication_tree'] == verified_previous['published_source_tree']
        assert previous['validation_receipt_sha256'] == verified_previous['validation_receipt_sha256']
        historical = Snapshot(previous['publication_commit'])
        try:
            prior = historical.json(selection['previous_completion_manifest'])
            old_receipt = historical.json(previous['validation_receipt'])
            old_sha = hashlib.sha256(historical.read(previous['validation_receipt'])).hexdigest()
            assert old_sha == previous['validation_receipt_sha256']
            assert old_sha == report['validation_input_fingerprints'][previous['validation_receipt']]
            assert prior['modules'] == previous['modules'] and len(prior['modules']) == 7
            assert prior['source_revision'] == old_receipt['source_revision'] == selection['source_revision']
            assert all(row['status'] == 'completed' for row in prior['modules'])
            for key in ['rank', 'module', 'source_path']:
                assert len({row[key] for row in prior['modules']}) == 7, ('duplicate historical selection', key)
            assert {row['module'] for row in prior['modules']}.isdisjoint(selected)
            assert previous['compiler'] == old_receipt['compiler']
            assert previous['publication_tree'] == historical.tree
            assert {r['source_path'] for r in prior['modules']}.isdisjoint(
                r['source_path'] for r in selection['modules'])
            previous_inputs = [selection['previous_completion_manifest'], previous['validation_receipt'],
                               'docs/after700_batch2_publication.json', 'scripts/verify_after700_batch2_publication.py']
            for row in prior['modules']:
                module = row['module']
                expected = {p: h for p, h in old_receipt['fingerprints'].items()
                            if p.startswith(module + '/')}
                assert expected == previous['source_fingerprints'][module]
                assert all(hashes[p] == h for p, h in expected.items())
                scopes[module] = expected
                previous_inputs.extend([f'docs/{module}.md', f'docs/{module}_translation.json'])
            assert set(previous['source_fingerprints']) == {r['module'] for r in prior['modules']}
            for path in previous_inputs:
                assert snapshot.read(path) == historical.read(path), ('historical input changed', path)
                assert report['validation_input_fingerprints'][path] == hashlib.sha256(historical.read(path)).hexdigest()
        finally:
            historical.close()
        for row in report['modules']:
            module = row['module']
            entry = selected[module]
            record = receipts[module]
            assert record['file'] == entry['validation_receipt'] == f'docs/range600_batch1_{module}_validation.json'
            assert record['sha256'] == report['validation_input_fingerprints'][record['file']]
            receipt = snapshot.json(record['file'])
            assert receipt['status'] == 'passed' and receipt['execution_model'] == 'completed_module_gate'
            assert receipt['module'] == row
            assert receipt['source_revision'] == report['source_revision']
            assert receipt['source_audit'] == audits[module]
            assert {key: row[key] for key in audits[module]} == audits[module]
            assert {key: row[key] for key in ['rank', 'source_path', 'source_blob']} == \
                {key: entry[key] for key in ['rank', 'source_path', 'source_blob']}
            assert receipt['compiler'] == report['compiler']
            assert receipt['flags'] == row['test_flags'] == FLAGS
            assert receipt['normalized_environment'] == report['normalized_environment']
            assert entry['translation_map'] == f'docs/{module}_translation.json'
            assert entry['production_function_count'] == row['production_functions']
            assert entry['production_comment_count'] == row['production_comment_tokens']
            spec = snapshot.json(entry['translation_map'])
            assert entry['production_lines'] == sum(last - first + 1 for first, last in spec['production_ranges'])
            expected_inputs = {'scripts/validate_range600_batch1.py', 'scripts/audit_range600_batch1.py',
                               'scripts/source_inventory.py', 'top800.txt', entry['translation_map']}
            assert set(receipt['validation_input_fingerprints']) == expected_inputs
            assert all(report['validation_input_fingerprints'][path] == value
                       for path, value in receipt['validation_input_fingerprints'].items())
            sources = {path: value for path, value in hashes.items() if path.startswith(module + '/')}
            assert receipt['fingerprints'] == sources and sources
            scopes[module] = sources
            assert row['production_compile'] == 'passed'
            assert row['tests'] and all(test['run'] == test['compile'] == test['asan_ubsan'] == 'passed' for test in row['tests'])
            assert len(row['ownership_rejections']) >= 1 and all(item['passed'] for item in row['ownership_rejections'])
            assert row['ownership_positive_controls'] and all(item['passed'] and item['asan_ubsan'] == 'passed' for item in row['ownership_positive_controls'])
            tests = {path for path in snapshot.entries if path.endswith('_test.v') and path.rsplit('/', 1)[0] == module}
            assert len(row['tests']) == len(tests) and {test['file'] for test in row['tests']} == tests
            for test in row['tests']:
                assert test['behavior_groups'] == len(re.findall(r'^fn test_\w+\(', snapshot.read(test['file']).decode(), re.M)) > 0
            assert row['behavior_groups'] == sum(test['behavior_groups'] for test in row['tests'])
            fixtures = {path for path in snapshot.entries if path.startswith(module + '/ownership_fixtures/') and path.endswith('.v.txt')}
            negatives, positives = row['ownership_rejections'], row['ownership_positive_controls']
            assert len(negatives) + len(positives) == len(fixtures)
            assert {item['fixture'] for item in negatives} == {path for path in fixtures if 'positive' not in Path(path).name}
            assert {item['fixture'] for item in positives} == {path for path in fixtures if 'positive' in Path(path).name}
            assert sorted(row['local_dependency_fingerprints']) == local_dependencies(snapshot, module)
            for name, files in row['local_dependency_fingerprints'].items():
                assert name not in scopes or not scopes[name] or scopes[name] == files
                scopes[name] = files
                for path, digest in files.items():
                    assert hashes[path] == digest
        expected_sources = {path: value for files in scopes.values() for path, value in files.items()}
        assert report['fingerprints'] == expected_sources
        for name in scopes:
            actual = {path for path in snapshot.entries if path.startswith(name + '/')}
            expected = {path for path in hashes if path.startswith(name + '/')}
            assert actual == expected, (name, 'published file set differs', actual ^ expected)
        assert report['combined']['compile'] == report['combined']['run'] == report['combined']['asan_ubsan'] == 'passed'
        combined = report['combined']
        assert combined['file'] == EXAMPLE and combined['execution_model'] == 'fresh_execution'
        imports = re.findall(r'^import ([a-zA-Z_][\w.]*)', snapshot.read(EXAMPLE).decode(), re.M)
        assert len(imports) == len(selected) and set(imports) == set(selected)
        assert combined['modules'] == sorted(imports)
        assert len(combined['commands']) == 4 and all(command['exit_code'] == 0 for command in combined['commands'])
        for index in [0, 2]:
            command = combined['commands'][index]['command']
            assert Path(command[0]).name == report['compiler']['entrypoint']
            assert command[1:1 + len(FLAGS)] == FLAGS and command[-1] == EXAMPLE
            assert combined['commands'][index + 1]['command'] == [command[command.index('-o') + 1]]
        sanitized_command = combined['commands'][2]['command']
        assert sanitized_command[sanitized_command.index('-cflags') + 1] == '-fsanitize=address,undefined -fno-omit-frame-pointer -fno-pie'
        assert sanitized_command[sanitized_command.index('-ldflags') + 1] == '-fsanitize=address,undefined -no-pie'
        for path, digest in report['validation_input_fingerprints'].items():
            assert path not in hashes or hashes[path] == digest
            hashes[path] = digest
        expected_heap_modules = {row['module'] for row in report['modules']
                                 if row['module'] + '/cleanup_test.v' in hashes}
        assert {row['module'] for row in report['focused_allocation_checks']} == expected_heap_modules
        assert len(report['focused_allocation_checks']) == len(expected_heap_modules)
        for row in report['focused_allocation_checks']:
            assert hashes[row['file']] == row['sha256']
            heap = snapshot.json(row['file'])
            assert heap['status'] == 'passed' and heap['module'] == row['module']
            assert heap['compiler_revision'] == report['compiler']['revision']
            assert heap['compiler_executable_sha256'] == report['compiler']['executable_sha256']
            assert heap['compiler_unmodified'] is True
            assert heap['execution_model'] == 'fresh_execution'
            assert heap['sanitizers'] == 'ASan/UBSan passed; LSAN disabled, explicit per-scope release tracking enabled'
            assert heap['flags'] == [*FLAGS, '-keepc', '-d', 'track_heap']
            assert heap['validation_script_sha256'] == hashes['scripts/validate_after700_batch2_cleanup.py']
            expected = dict(scopes[row['module']])
            expected.update({path: hashes[path] for path in [f"docs/{row['module']}.md", f"docs/{row['module']}_translation.json"]})
            assert heap['source_fingerprints'] == expected
            assert [test['label'] for test in heap['tests']] == ['normal_compile', 'normal_run', 'sanitized_compile', 'sanitized_run']
            assert all(test['status'] == 'passed' and test['exit_code'] == 0 for test in heap['tests'])
            assert row['result'] == heap['heap_release_checks']
        sql = report['sqlite_checks']
        assert sql['status'] == 'passed' and sql['migrations'] == 4 and sql['queries'] == 5
        assert sql['file'] == SQLITE_RECEIPT and sql['execution_model'] == 'verified_completed_real_sqlite_checks'
        assert len(sql['cases']) == len(set(sql['cases'])) == 9
        assert hashes[sql['file']] == sql['sha256']
        assert snapshot.json(sql['file']) == {k: v for k, v in sql.items()
            if k not in ['file', 'sha256', 'execution_model']}
        assert hashes['terminalpersistence/database.v'] == sql['production_sha256']
        assert hashes['terminalpersistence/sqlite_test.py'] == sql['test_sha256']
        assert report['behavior_groups'] == sum(row['behavior_groups'] for row in report['modules'])
        assert report['ownership_rejections'] == sum(len(row['ownership_rejections']) for row in report['modules'])
        assert report['ownership_positive_controls'] == sum(len(row['ownership_positive_controls']) for row in report['modules'])
        assert report['production_lines'] == sum(row['production_lines'] for row in selection['modules'])
        assert report['source_audit']['production_functions'] == sum(row['production_functions'] for row in audits.values())
        assert report['source_audit']['production_comment_tokens'] == sum(row['production_comment_tokens'] for row in audits.values())
        required_inputs = {
            'scripts/validate_range600_batch1.py', 'scripts/audit_range600_batch1.py',
            'scripts/source_inventory.py', 'top800.txt', SELECTION,
            'docs/range600_batch1_selection_proof.json', EXAMPLE, 'docs/range600_batch1.md', 'v.mod',
            'scripts/validate_after700_batch2_cleanup.py', 'scripts/verify_range600_batch1_selection.py',
            'scripts/audit_top400_coverage.py', 'scripts/record_range600_batch1.py',
            'scripts/finalize_range600_batch1.py', 'scripts/verify_range600_batch1_publication.py',
            SQLITE_RECEIPT, *previous_inputs}
        for module, entry in selected.items():
            required_inputs.update([entry['validation_receipt'], f'docs/{module}_translation.json', f'docs/{module}.md'])
        required_inputs.update(row['file'] for row in report['focused_allocation_checks'])
        assert set(report['validation_input_fingerprints']) == required_inputs
        assert all(hashes[path] == value for path, value in selection_proof['proof_input_fingerprints'].items())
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
