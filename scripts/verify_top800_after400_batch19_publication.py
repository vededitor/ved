#!/usr/bin/env python3
"""Verify batch-19 publication identity using only an immutable commit's blobs.

Checks existing execution receipts; never compiles or reads source working files.
Additional published artifacts are identified separately from gate-hashed inputs.
"""
from pathlib import Path, PurePosixPath
import argparse
import ast
import hashlib
import json
import re
from audit_top400_coverage import Snapshot, SOURCE_REVISION

BATCH = 'top800_after400_batch19'
RECEIPT = f'docs/{BATCH}_validation.json'
SELECTION = f'docs/{BATCH}_selection.json'
PROOF = f'docs/{BATCH}_selection_proof.json'
VALIDATOR = f'scripts/validate_{BATCH}.py'
COLLECTOR = f'scripts/collect_{BATCH}.py'
VERIFIER = f'scripts/verify_{BATCH}_publication.py'
EXAMPLE = f'examples/{BATCH}/main.v'
IDENTITY_KEYS = ('rank', 'module', 'source_path', 'source_blob')


def digest(data):
    return hashlib.sha256(data).hexdigest()


def canonical(value):
    return json.dumps(value, sort_keys=True, separators=(',', ':')).encode()


def indexed(rows):
    result = {row['module']: row for row in rows}
    assert len(result) == len(rows), 'duplicate module records'
    return result


def merge_hashes(target, incoming):
    for path, value in incoming.items():
        parsed = PurePosixPath(path)
        assert not parsed.is_absolute() and '..' not in parsed.parts and str(parsed) == path
        assert re.fullmatch(r'[0-9a-f]{64}', value), (path, 'invalid SHA-256')
        assert path not in target or target[path] == value, (path, 'conflicting receipts')
        target[path] = value


def literal(snapshot, path, name):
    for node in ast.parse(snapshot.read(path)).body:
        if isinstance(node, ast.Assign) and any(isinstance(t, ast.Name) and t.id == name for t in node.targets):
            return ast.literal_eval(node.value)
    raise RuntimeError(f'No literal {name} in committed {path}')


def dependencies(snapshot, module, directories):
    pending, found = [module], set()
    while pending:
        name = pending.pop()
        if name in found:
            continue
        found.add(name)
        for path in snapshot.entries:
            if PurePosixPath(path).parent.as_posix() != name or not path.endswith('.v'):
                continue
            for imported in re.findall(r'^import ([a-zA-Z_][\w.]*)', snapshot.read(path).decode(), re.M):
                candidate = imported.replace('.', '/')
                if candidate in directories:
                    pending.append(candidate)
    return found - {module}


def verify(revision):
    if not __debug__:
        raise RuntimeError('Publication verification requires Python assertions; disable -O/PYTHONOPTIMIZE.')
    snapshot = Snapshot(revision)
    try:
        report, selection, proof = (snapshot.json(path) for path in (RECEIPT, SELECTION, PROOF))
        assert report['status'] == proof['status'] == 'passed'
        assert report['execution_model'] == 'verified_module_receipts_and_fresh_combined_execution'
        assert report['source_revision'] == selection['source_revision'] == proof['source_revision'] == SOURCE_REVISION
        assert selection['status'] == 'selected_sources_completed'
        assert selection['requested_source_count'] == 20
        assert selection['selected_source_count'] == selection['completed_source_count'] == len(selection['modules']) == 18
        assert selection['skipped_ranks'] == [1, 400]
        excluded = {427, 429, 431, 433, 435, 436, 439, 440, 441, 444, 445, 446, 447, 448, 454, 455, 456, 457, 459, 460}
        assert set(selection['explicitly_excluded_ranks']) == excluded
        assert all(row['rank'] not in excluded for row in selection['modules'])
        assert selection['minimum_rank'] == 401 and selection['maximum_rank'] == 800
        selected = indexed(selection['modules'])
        rows, audited = indexed(report['modules']), indexed(report['source_audit']['modules'])
        assert set(rows) == set(audited) == set(selected)
        assert all(row['status'] == 'completed' and 400 < row['rank'] <= 800 for row in selected.values())
        assert all(len({row[key] for row in selected.values()}) == 18 for key in ('rank', 'source_path'))
        identity = dict(source_revision=SOURCE_REVISION, modules=[
            {key: row[key] for key in IDENTITY_KEYS} for row in selection['modules']])
        assert report['selection_identity'] == identity
        proof_identity = dict(identity, selection_baseline=selection['selection_baseline'],
                              skipped_ranks=[1, 400], requested_source_count=20)
        assert proof['selection_identity'] == proof_identity
        assert proof['selection_identity_sha256'] == digest(canonical(proof_identity))
        assert proof['selection_file'] == SELECTION
        assert proof['inspected_repository']['revision'] == selection['selection_baseline']
        assert proof['matches'] and not any(proof['matches'].values())
        assert report['selection_eligibility'] == dict(status='passed', file=PROOF)
        assert report['source_audit']['passed'] and report['source_audit']['source_revision'] == SOURCE_REVISION

        flags = literal(snapshot, VALIDATOR, 'FLAGS')
        assert report['flags'] == flags
        assert {'-ownership', '-nocache', '-W', '-no-skip-unused'} <= set(flags)
        assert flags[flags.index('-gc') + 1] == 'none'
        assert report['combined_flags'] == [*flags, '-parallel-cc']
        assert report['combined_environment'] == {'VJOBS': '1'}
        assert report['sanitizers'] == dict(enabled=True, leak_detection=False)
        environment = {name: '' for name in literal(snapshot, VALIDATOR, 'NORMALIZED_EMPTY')}
        environment.update(V_SKIP_VVMRC='1', ASAN_OPTIONS='detect_leaks=0',
                           UBSAN_OPTIONS='halt_on_error=1:print_stacktrace=1')
        assert report['normalized_environment'] == environment
        compiler = report['compiler']
        assert compiler['upstream_modified'] is False and compiler['entrypoint'] in {'v', 'v_ownership'}
        if compiler['entrypoint'] == 'v':
            assert compiler['checker_mode'] == 'integrated'
        assert re.fullmatch(r'[0-9a-f]{40}', compiler['revision'])
        assert re.fullmatch(r'[0-9a-f]{7,40}', compiler['embedded_revision'])
        assert compiler['revision'].startswith(compiler['embedded_revision'])
        assert re.fullmatch(r'[0-9a-f]{64}', compiler['executable_sha256'])
        assert compiler['executable_sha256'] == compiler['ownership_executable_sha256']
        assert report['combined'] == dict(file=EXAMPLE, compile='passed', run='passed', asan_ubsan='passed')
        evidence = indexed(report['module_gate_evidence'])
        assert set(evidence) == set(selected)
        assert all(row['execution_model'] == 'verified_completed_module_gate' and re.fullmatch(r'[0-9a-f]{64}', row['gate_sha256'])
                   for row in evidence.values())

        hashes, scopes = {}, {}
        merge_hashes(hashes, report['fingerprints'])
        inputs = report['validation_input_fingerprints']
        common_inputs = {VALIDATOR, f'scripts/audit_{BATCH}.py', 'scripts/source_inventory.py', 'top800.txt'}
        required_inputs = common_inputs | {COLLECTOR, PROOF, EXAMPLE} | set(proof['proof_input_fingerprints'])
        required_inputs.update(row['translation_map'] for row in selected.values())
        assert required_inputs <= set(inputs), ('missing validation inputs', required_inputs - set(inputs))
        merge_hashes(hashes, inputs)
        assert all(inputs[path] == value for path, value in proof['proof_input_fingerprints'].items())
        artifacts = {RECEIPT, SELECTION, 'v.mod', VERIFIER, 'README.md',
                     f'docs/{BATCH}.md', f'docs/{BATCH}_toolchain.md',
                     f'docs/{BATCH}_coverage.json'}
        directories = {str(parent) for path in snapshot.entries for parent in PurePosixPath(path).parents}
        for name, row in rows.items():
            chosen, audit_row = selected[name], audited[name]
            assert all(row[key] == audit_row[key] == chosen[key] for key in IDENTITY_KEYS)
            assert audit_row['passed'] and all(row[key] == value for key, value in audit_row.items())
            assert chosen['production_function_count'] == row['production_functions']
            assert chosen['production_comment_count'] == row['production_comment_tokens']
            assert row['production_compile'] == 'passed' and row['test_flags'] == flags
            assert row['tests'] and all(t['compile'] == t['run'] == t['asan_ubsan'] == 'passed' for t in row['tests'])
            assert row['ownership_rejections'] and all(t['passed'] for t in row['ownership_rejections'])
            assert row['ownership_positive_controls'] and all(t['passed'] and t['asan_ubsan'] == 'passed'
                                                             for t in row['ownership_positive_controls'])
            module_files = {path: value for path, value in report['fingerprints'].items() if path.startswith(name + '/')}
            assert module_files, (name, 'no module fingerprints')
            assert name not in scopes or scopes[name] == module_files, (name, 'inconsistent scope')
            scopes[name] = module_files
            assert dependencies(snapshot, name, directories) == set(row['local_dependency_fingerprints'])
            for dependency, files in row['local_dependency_fingerprints'].items():
                assert files and all(path.startswith(dependency + '/') for path in files)
                assert dependency not in scopes or scopes[dependency] == files, (dependency, 'inconsistent scope')
                scopes[dependency] = files
                merge_hashes(hashes, files)
            tests = {path for path in module_files if PurePosixPath(path).parent.as_posix() == name and path.endswith('_test.v')}
            assert len(row['tests']) == len(tests) and {test['file'] for test in row['tests']} == tests
            for test in row['tests']:
                assert test['behavior_groups'] == len(re.findall(rb'^fn test_\w+\(', snapshot.read(test['file']), re.M)) > 0
            for key, positive in [('ownership_rejections', False), ('ownership_positive_controls', True)]:
                fixtures = {path for path in module_files if PurePosixPath(path).parent.as_posix() == name + '/ownership_fixtures'
                            and path.endswith('.v.txt') and ('positive' in PurePosixPath(path).name) == positive}
                assert len(row[key]) == len(fixtures) and {test['fixture'] for test in row[key]} == fixtures
            assert row['behavior_groups'] == sum(test['behavior_groups'] for test in row['tests'])

            map_path = chosen['translation_map']
            mapping = snapshot.json(map_path)
            assert all(mapping[key] == chosen[key] for key in IDENTITY_KEYS)
            assert mapping['source_revision'] == SOURCE_REVISION
            assert sum(last - first + 1 for first, last in mapping['production_ranges']) > 0
            receipt_path = chosen['validation_receipt']
            assert receipt_path == f'docs/{BATCH}_{name}_validation.json'
            module_receipt = snapshot.json(receipt_path)
            assert module_receipt['status'] == 'passed'
            assert module_receipt['execution_model'] == 'verified_completed_module_gate'
            for key in ('source_revision', 'compiler', 'flags', 'normalized_environment', 'sanitizers'):
                assert module_receipt[key] == report[key], (receipt_path, key)
            assert module_receipt['module'] == row and module_receipt['source_audit'] == audit_row
            assert module_receipt['fingerprints'] == module_files
            receipt_inputs = module_receipt['validation_input_fingerprints']
            assert common_inputs | {map_path} <= set(receipt_inputs)
            assert all(inputs.get(path) == value for path, value in receipt_inputs.items())
            assert evidence[name]['gate'] == receipt_path
            assert evidence[name]['gate_sha256'] == digest(snapshot.read(receipt_path))
            artifacts.add(receipt_path)
            adapter_path = f'docs/{name}_adapters.md'
            if adapter_path in snapshot.entries:
                artifacts.add(adapter_path)

        assert set(report['fingerprints']) == {path for name in selected for path in scopes[name]}
        for name, files in scopes.items():
            actual = {path for path in snapshot.entries if path.startswith(name + '/')}
            assert actual == set(files), (name, 'published file set differs', actual ^ set(files))
        # Snapshot deliberately exposes blobs only; reject hidden gitlinks in covered directories too.
        for item in snapshot.git('ls-tree', '-r', '-z', '--full-tree', snapshot.revision).split(b'\0'):
            if item:
                metadata, path = item.split(b'\t', 1)
                if any(path.decode().startswith(name + '/') for name in scopes):
                    assert metadata.split()[1] == b'blob', (path.decode(), 'non-blob module entry')
        for key in ('production_functions', 'production_comment_tokens'):
            assert report[key] == report['source_audit'][key] == sum(row[key] for row in audited.values())
        assert report['selected_source_count'] == len(rows) == selection['selected_source_count']
        assert report['requested_source_count'] == selection['requested_source_count']
        assert report['behavior_groups'] == sum(row['behavior_groups'] for row in rows.values())
        for key in ('ownership_rejections', 'ownership_positive_controls'):
            assert report[key] == sum(len(row[key]) for row in rows.values())
        for path, expected in hashes.items():
            assert snapshot.entries[path]['mode'] in ('100644', '100755'), (path, 'nonregular validated file')
            assert digest(snapshot.read(path)) == expected, (path, 'published blob differs from validated bytes')
        provenance = {path: snapshot.provenance(path) for path in sorted(artifacts)}
        assert all(snapshot.entries[path]['mode'] in ('100644', '100755') for path in artifacts)
        all_hashes = dict(hashes)
        merge_hashes(all_hashes, {path: item['sha256'] for path, item in provenance.items()})
        return dict(status='passed', execution_model='read_only_committed_publication_identity',
                    published_source_commit=snapshot.revision, published_source_tree=snapshot.tree,
                    validated_file_count=len(hashes), validated_scope_count=len(scopes),
                    published_file_count=len(all_hashes), module_receipt_count=len(rows), file_sets_match=True,
                    validation_receipt=RECEIPT, validation_receipt_sha256=provenance[RECEIPT]['sha256'],
                    selection_identity=identity, compiler=compiler,
                    file_hash_map_sha256=digest(canonical(all_hashes)),
                    validated_files=dict(sorted(hashes.items())), publication_artifacts=provenance,
                    publication_identity_only_files=sorted(artifacts - set(hashes)),
                    verified_files=dict(sorted(all_hashes.items())),
                    basis='Complete module/dependency file sets and every source/map/validation-input SHA-256 match the aggregate receipt. Committed module receipts match its module rows and shared execution identity. Adapters, final selection, v.mod and verifier are separately identified committed artifacts; their hashes do not claim additional execution coverage. This checks publication identity, not fresh execution or native integration.')
    finally:
        snapshot.close()


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--revision', default='HEAD', help='Published commit or revision to resolve once')
    parser.add_argument('--output', type=Path, required=True, help='Path for the publication identity JSON report')
    args = parser.parse_args()
    result = verify(args.revision)
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(json.dumps(result, indent=2) + '\n')
    print(json.dumps({key: result[key] for key in ('status', 'published_source_commit', 'published_source_tree',
                                                 'validated_file_count', 'validated_scope_count')}, indent=2))
