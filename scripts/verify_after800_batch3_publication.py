#!/usr/bin/env python3
"""Verify batch-3 publication identity using only an immutable commit's blobs.

Checks existing execution receipts; never compiles, contacts a remote, or reads
source working files. The caller supplies a commit already confirmed published.
Additional committed artifacts are identified separately from gate-hashed inputs.
The only write is the explicitly requested JSON output, after every check passes.
"""
from pathlib import Path, PurePosixPath
import argparse
import ast
import hashlib
import json
import re
import sys

# Importing the shared Git-blob reader must not create cache files during a
# read-only verification. The verifier and reader identities are checked below.
sys.dont_write_bytecode = True
import audit_top400_coverage as snapshot_reader
from audit_top400_coverage import Snapshot, SOURCE_REVISION

BATCH = 'after800_batch3'
RECEIPT = f'docs/{BATCH}_validation.json'
SELECTION = f'docs/{BATCH}_selection.json'
PROOF = f'docs/{BATCH}_selection_proof.json'
VALIDATOR = f'scripts/validate_{BATCH}.py'
COLLECTOR = f'scripts/collect_{BATCH}.py'
RECORDER = f'scripts/record_{BATCH}.py'
VERIFIER = f'scripts/verify_{BATCH}_publication.py'
SELECTION_VERIFIER = f'scripts/verify_{BATCH}_selection.py'
TOOLCHAIN_NOTE = f'docs/{BATCH}_toolchain.md'
PUBLICATION = f'docs/{BATCH}_publication.json'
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


def complete_scope(snapshot, name, files):
    """Compare a recursive committed directory with a gate's complete file set."""
    assert files and all(path.startswith(name + '/') for path in files), (name, 'invalid scope')
    actual = {path for path in snapshot.entries if path.startswith(name + '/')}
    assert actual == set(files), (name, 'published file set differs', actual ^ set(files))


def check_fixtures(snapshot, name, row, module_files):
    """Every committed fixture must have the corresponding recorded outcome."""
    for key, positive in [('ownership_rejections', False), ('ownership_positive_controls', True)]:
        fixtures = {path for path in module_files
                    if PurePosixPath(path).parent.as_posix() == name + '/ownership_fixtures'
                    and path.endswith('.v.txt') and ('positive' in PurePosixPath(path).name) == positive}
        assert len(row[key]) == len(fixtures) and {test['fixture'] for test in row[key]} == fixtures
        for result in row[key]:
            if positive:
                continue
            code = snapshot.read(result['fixture']).decode()
            marked = [(number, line.split('expected:', 1)[1].strip())
                      for number, line in enumerate(code.splitlines(), 1) if 'expected:' in line]
            assert len(marked) == 1, (result['fixture'], 'ambiguous diagnostic marker')
            number, diagnostic = marked[0]
            assert diagnostic and result['line'] == number
            assert re.search(rf':{number}:\d+: error: [^\n]*' + re.escape(diagnostic)
                             + r'[^\n]*$', result['diagnostic']), (result['fixture'], 'diagnostic mismatch')
    assert any(re.search(r'^import ' + re.escape(name) + r'\b',
                         snapshot.read(result['fixture']).decode(), re.M)
               for result in row['ownership_positive_controls']), (name, 'missing imported positive control')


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
    assert re.fullmatch(r'(?:[0-9a-f]{40}|[0-9a-f]{64})', revision), 'Supply an explicit full published commit SHA'
    snapshot = Snapshot(revision)
    try:
        # A newer working verifier must not claim the provenance of an older
        # committed implementation. Only these runner files are read locally;
        # every project/receipt input comes from the named commit's Git blobs.
        for local, committed in ((Path(__file__), VERIFIER),
                                 (Path(snapshot_reader.__file__), 'scripts/audit_top400_coverage.py')):
            assert local.read_bytes() == snapshot.read(committed), (committed, 'running verifier differs from commit')
        report, selection, proof = (snapshot.json(path) for path in (RECEIPT, SELECTION, PROOF))
        assert report['status'] == proof['status'] == 'passed'
        assert report['execution_model'] == 'verified_module_gates_and_fresh_combined_execution'
        assert report['source_revision'] == selection['source_revision'] == proof['source_revision'] == SOURCE_REVISION
        assert selection['status'] == 'completed'
        assert selection['requested_source_count'] == selection['completed_source_count'] == len(selection['modules']) == 20
        assert selection['skipped_ranks'] == [1, 400]
        assert selection['minimum_rank'] == 401 and selection['maximum_rank'] == 1000
        assert selection['ranking_file'] == 'top1000.txt'
        selected = indexed(selection['modules'])
        rows, audited = indexed(report['modules']), indexed(report['source_audit']['modules'])
        assert set(rows) == set(audited) == set(selected)
        assert all(row['status'] == 'completed' and 400 < row['rank'] <= 1000 for row in selected.values())
        assert all(re.fullmatch(r'[a-zA-Z_][a-zA-Z_0-9]*', name) for name in selected)
        assert all(row['existing_primary_map'] is False for row in selected.values())
        assert all(len({row[key] for row in selected.values()}) == 20 for key in ('rank', 'source_path'))
        identity = dict(source_revision=SOURCE_REVISION, modules=[
            {key: row[key] for key in IDENTITY_KEYS} for row in selection['modules']])
        assert report['selection_identity'] == identity
        proof_identity = dict(identity, selection_baseline=selection['selection_baseline'],
                              skipped_ranks=[1, 400], requested_source_count=20)
        assert proof['selection_identity'] == proof_identity
        assert proof['selection_identity_sha256'] == digest(canonical(proof_identity))
        assert proof['selection_file'] == SELECTION
        assert proof['execution_model'] == 'read_only_immutable_git_selection_proof'
        assert proof['inspected_repository']['revision'] == selection['selection_baseline']
        assert re.fullmatch(r'[0-9a-f]{40}', selection['selection_baseline'])
        assert re.fullmatch(r'[0-9a-f]{40}', proof['inspected_repository']['tree'])
        assert set(proof['matches']) == {'primary_maps', 'manifest_claims', 'reservations', 'completed_translations'}
        assert not any(proof['matches'].values())
        proved = indexed(proof['modules'])
        assert set(proved) == set(selected)
        for name, row in proved.items():
            assert all(row[key] == selected[name][key] for key in IDENTITY_KEYS)
            assert all(row[key] is True for key in ('primary_map_identity_absent', 'manifest_claim_absent',
                                                   'reservation_absent', 'module_directory_absent'))
            assert row['existing_module_file_count'] == 0
        proof_inputs = {SELECTION_VERIFIER, 'scripts/audit_top400_coverage.py',
                        'scripts/verify_after800_batch2_selection.py', 'scripts/source_inventory.py',
                        'top800.txt', 'top1000.txt', 'docs/top1000_ranking.json'}
        assert set(proof['proof_input_fingerprints']) == proof_inputs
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
        assert compiler['upstream_modified'] is False
        assert compiler['entrypoint'] in {'v', 'v_ownership'}
        assert compiler['checker_mode'] == ('integrated' if compiler['entrypoint'] == 'v' else 'dedicated')
        assert re.fullmatch(r'[0-9a-f]{40}', compiler['revision'])
        assert re.fullmatch(r'[0-9a-f]{7,40}', compiler['embedded_revision'])
        assert compiler['revision'].startswith(compiler['embedded_revision'])
        assert re.fullmatch(r'[0-9a-f]{7,40}', compiler['bootstrap_revision'])
        assert compiler['embedded_revision'][:7] in compiler['version']
        if compiler['launcher_version'] is not None:
            assert compiler['revision'][:7] in compiler['launcher_version']
        assert re.fullmatch(r'[0-9a-f]{64}', compiler['executable_sha256'])
        assert compiler['executable_sha256'] == compiler['ownership_executable_sha256']
        compiler_inputs = report['compiler_source_input_verification']
        assert compiler_inputs['checked_directories'] == ['cmd/v', 'vlib']
        assert compiler_inputs['untracked_file_count'] == 0
        assert compiler_inputs['tracked_sources_unchanged'] is True
        assert compiler_inputs['stage'] == 'before_and_after_combined_execution'
        assert set(compiler_inputs['tracked_source_trees']) == {'cmd/v', 'vlib'}
        assert all(re.fullmatch(r'[0-9a-f]{40}', tree)
                   for tree in compiler_inputs['tracked_source_trees'].values())
        assert report['combined'] == dict(file=EXAMPLE, compile='passed', run='passed', asan_ubsan='passed')
        evidence = indexed(report['module_gate_evidence'])
        assert set(evidence) == set(selected)
        assert all(row['execution_model'] == 'fresh_execution' and re.fullmatch(r'[0-9a-f]{64}', row['gate_sha256'])
                   for row in evidence.values())

        hashes, scopes = {}, {}
        merge_hashes(hashes, report['fingerprints'])
        inputs = report['validation_input_fingerprints']
        common_inputs = {VALIDATOR, f'scripts/audit_{BATCH}.py', 'scripts/source_inventory.py', 'top1000.txt'}
        required_inputs = common_inputs | {COLLECTOR, PROOF, EXAMPLE} | set(proof['proof_input_fingerprints'])
        required_inputs.update(row['translation_map'] for row in selected.values())
        assert required_inputs == set(inputs), ('validation input file set differs', required_inputs ^ set(inputs))
        merge_hashes(hashes, inputs)
        assert all(inputs[path] == value for path, value in proof['proof_input_fingerprints'].items())
        artifacts = {RECEIPT, SELECTION, 'v.mod', VERIFIER, RECORDER, TOOLCHAIN_NOTE}
        # Include batch-specific prose and supporting scripts without claiming
        # they were execution inputs. Exclude the publication report itself:
        # it is created after the source/report commit and cannot hash itself.
        artifacts.update(path for path in snapshot.entries
                         if path.startswith(('docs/', 'scripts/', 'examples/'))
                         and BATCH in path and path != PUBLICATION)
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
            check_fixtures(snapshot, name, row, module_files)
            assert row['behavior_groups'] == sum(test['behavior_groups'] for test in row['tests'])

            map_path = chosen['translation_map']
            assert map_path == f'docs/{name}_translation.json'
            mapping = snapshot.json(map_path)
            assert all(mapping[key] == chosen[key] for key in IDENTITY_KEYS)
            assert mapping['source_revision'] == SOURCE_REVISION
            assert chosen['production_lines'] == sum(last - first + 1 for first, last in mapping['production_ranges'])
            receipt_path = chosen['validation_receipt']
            assert receipt_path == f'docs/{BATCH}_{name}_validation.json'
            module_receipt = snapshot.json(receipt_path)
            assert module_receipt['status'] == 'passed' and module_receipt['validation_scope'] == 'module'
            assert module_receipt['execution_model'] == 'completed_module_gate'
            for key in ('source_revision', 'compiler', 'flags', 'normalized_environment', 'sanitizers'):
                assert module_receipt[key] == report[key], (receipt_path, key)
            assert module_receipt['module'] == row and module_receipt['source_audit'] == audit_row
            assert module_receipt['fingerprints'] == module_files
            receipt_inputs = module_receipt['validation_input_fingerprints']
            assert common_inputs | {map_path} <= set(receipt_inputs)
            # A module extracted from an all-module gate can additionally carry
            # the combined example input. No other unaccounted input is valid.
            assert set(receipt_inputs) <= common_inputs | {map_path, EXAMPLE}
            assert all(inputs.get(path) == value for path, value in receipt_inputs.items())
            artifacts.update((receipt_path, f'docs/{name}_adapters.md'))

        assert set(report['fingerprints']) == {path for name in selected for path in scopes[name]}
        example_imports = set(re.findall(r'^import ([a-zA-Z_][\w.]*)', snapshot.read(EXAMPLE).decode(), re.M))
        assert set(selected) <= example_imports, ('combined example omits selected modules', set(selected) - example_imports)
        combined_dependencies = dependencies(snapshot, 'examples/after800_batch3', directories)
        assert combined_dependencies <= set(scopes), ('unrecorded combined example dependencies',
            combined_dependencies - set(scopes))
        assert report['combined_local_dependency_scopes'] == sorted(combined_dependencies)
        for name, files in scopes.items():
            complete_scope(snapshot, name, files)
        # Snapshot deliberately exposes blobs only; reject hidden gitlinks in covered directories too.
        for item in snapshot.git('ls-tree', '-r', '-z', '--full-tree', snapshot.revision).split(b'\0'):
            if item:
                metadata, path = item.split(b'\t', 1)
                if any(path.decode().startswith(name + '/') for name in scopes):
                    assert metadata.split()[1] == b'blob', (path.decode(), 'non-blob module entry')
        for key in ('production_functions', 'production_comment_tokens'):
            assert report['source_audit'][key] == sum(row[key] for row in audited.values())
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
                    compiler_source_input_verification=compiler_inputs,
                    combined_local_dependency_scopes=sorted(combined_dependencies),
                    file_hash_map_sha256=digest(canonical(all_hashes)),
                    validation_input_file_count=len(inputs),
                    dependency_scopes=sorted(set(scopes) - set(selected)),
                    validated_files=dict(sorted(hashes.items())), publication_artifacts=provenance,
                    publication_identity_only_files=sorted(artifacts - set(hashes)),
                    verified_files=dict(sorted(all_hashes.items())),
                    basis='Complete module/dependency file sets and every source/map/validation-input SHA-256 match the aggregate receipt. All twenty committed module receipts match its module rows and shared execution identity. Selection-proof identity, inputs and per-module absence claims match the selected sources. Adapters, final selection, v.mod, recorder, verifier, toolchain note and other batch-specific artifacts are separately identified; their hashes do not claim additional execution coverage. This reads the explicitly supplied commit only: the caller must first confirm that commit was published. It does not contact a remote, rerun execution or native integration, or regenerate the historical selection proof.')
    finally:
        snapshot.close()


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--revision', required=True, help='Full commit SHA already confirmed published')
    parser.add_argument('--output', type=Path, required=True, help='Path for the publication identity JSON report')
    args = parser.parse_args()
    result = verify(args.revision)
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(json.dumps(result, indent=2) + '\n')
    print(json.dumps({key: result[key] for key in ('status', 'published_source_commit', 'published_source_tree',
                                                 'validated_file_count', 'validated_scope_count')}, indent=2))
